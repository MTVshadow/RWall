#include "devices_watcher.h"

#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusObjectPath>
#include <QDBusPendingCall>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDir>
#include <QFile>
#include <QVariantMap>
#include <algorithm>
#include <cmath>

namespace {

QString iconForUPowerType(uint32_t type) {
    switch (type) {
        case 2: return QStringLiteral("🔋");   // Laptop Battery
        case 3: return QStringLiteral("🔌");   // UPS
        case 5: return QStringLiteral("🖱️");   // Mouse
        case 6: return QStringLiteral("⌨️");   // Keyboard
        case 7:
        case 8: return QStringLiteral("📱");   // PDA / Phone
        case 12: return QStringLiteral("🎮");  // Gaming Input
        case 13:
        case 14: return QStringLiteral("✏️");  // Pen / Tablet
        case 17:
        case 18:
        case 19:
        case 20: return QStringLiteral("🎧");  // Headset / Speakers / Headphones / Audio
        case 22: return QStringLiteral("⌚");  // Wearable
        default: return QStringLiteral("🔋");
    }
}

QString fallbackNameForUPowerType(uint32_t type) {
    switch (type) {
        case 2: return QStringLiteral("Батарея");
        case 3: return QStringLiteral("ДБЖ (UPS)");
        case 5: return QStringLiteral("Миша");
        case 6: return QStringLiteral("Клавіатура");
        case 7:
        case 8: return QStringLiteral("Смартфон");
        case 12: return QStringLiteral("Геймпад");
        case 13:
        case 14: return QStringLiteral("Стилус");
        case 17:
        case 18:
        case 19:
        case 20: return QStringLiteral("Навушники");
        case 22: return QStringLiteral("Годинник");
        default: return QStringLiteral("Пристрій");
    }
}

QString formatSecondsShort(qint64 sec) {
    if (sec < 60) return QString();
    const qint64 mins = sec / 60;
    const qint64 hrs = mins / 60;
    const qint64 remM = mins % 60;
    if (hrs > 0) {
        return QString::number(hrs) + QStringLiteral("г ") + QString::number(remM) + QStringLiteral("хв");
    }
    return QString::number(mins) + QStringLiteral(" хв");
}

QString readTrimmed(const QString &path) {
    QFile f(path);
    if (!f.open(QIODevice::ReadOnly)) return QString();
    return QString::fromUtf8(f.readAll()).trimmed();
}

}  // namespace

RWallDevicesStats::RWallDevicesStats(QObject *parent)
    : QObject(parent) {
    m_timer.setInterval(15000);
    connect(&m_timer, &QTimer::timeout, this, &RWallDevicesStats::refreshNow);
}

void RWallDevicesStats::setActive(bool a) {
    if (m_active == a) return;
    m_active = a;
    Q_EMIT activeChanged();
    updateTimerState();
}

void RWallDevicesStats::setPaused(bool p) {
    if (m_paused == p) return;
    m_paused = p;
    Q_EMIT pausedChanged();
    updateTimerState();
}

void RWallDevicesStats::ensureDbusSignals() {
    if (m_dbusConnected) return;
    QDBusConnection bus = QDBusConnection::systemBus();
    if (!bus.isConnected()) return;
    bus.connect(
        QStringLiteral("org.freedesktop.UPower"),
        QStringLiteral("/org/freedesktop/UPower"),
        QStringLiteral("org.freedesktop.UPower"),
        QStringLiteral("DeviceAdded"),
        this,
        SLOT(onUPowerDeviceChanged())
    );
    bus.connect(
        QStringLiteral("org.freedesktop.UPower"),
        QStringLiteral("/org/freedesktop/UPower"),
        QStringLiteral("org.freedesktop.UPower"),
        QStringLiteral("DeviceRemoved"),
        this,
        SLOT(onUPowerDeviceChanged())
    );
    m_dbusConnected = true;
}

void RWallDevicesStats::onUPowerDeviceChanged() {
    if (m_active && !m_paused) {
        refreshNow();
    }
}

void RWallDevicesStats::updateTimerState() {
    if (m_active && !m_paused) {
        ensureDbusSignals();
        refreshNow();
        if (!m_timer.isActive()) {
            m_timer.start();
        }
    } else if (m_timer.isActive()) {
        m_timer.stop();
    }
}

void RWallDevicesStats::commitDevices(const QVariantList &list) {
    if (m_devices != list) {
        m_devices = list;
        Q_EMIT devicesChanged();
    }
}

// Direct Linux kernel /sys/class/power_supply fallback — works on minimal tiling WMs
// (i3, bspwm, Sway, Hyprland, Niri, dwm) even when upowerd is not installed or running.
QVariantList RWallDevicesStats::readSysfsPowerSupplies() const {
    QVariantList list;
    QDir dir(QStringLiteral("/sys/class/power_supply"));
    const QStringList entries = dir.entryList(QDir::Dirs | QDir::NoDotAndDotDot);
    for (const QString &name : entries) {
        const QString base = dir.filePath(name);
        const QString typeStr = readTrimmed(base + QStringLiteral("/type")).toLower();
        if (typeStr == QLatin1String("mains") || typeStr == QLatin1String("usb")) {
            continue;
        }
        const QString capStr = readTrimmed(base + QStringLiteral("/capacity"));
        bool ok = false;
        const int pct = std::clamp(capStr.toInt(&ok), 0, 100);
        if (!ok) {
            continue;
        }
        const QString status = readTrimmed(base + QStringLiteral("/status")).toLower();
        const bool charging = (status == QLatin1String("charging"));

        QString model = readTrimmed(base + QStringLiteral("/model_name"));
        if (model.isEmpty()) {
            model = name;
        }
        if (model.size() > 22) {
            model = model.left(21) + QStringLiteral("…");
        }

        const QString lower = (name + QLatin1Char(' ') + model).toLower();
        QString icon = QStringLiteral("🔋");
        if (lower.contains(QLatin1String("mouse")) || lower.contains(QLatin1String("hidpp"))) {
            icon = QStringLiteral("🖱️");
        } else if (lower.contains(QLatin1String("keyboard")) || lower.contains(QLatin1String("kbd"))) {
            icon = QStringLiteral("⌨️");
        } else if (lower.contains(QLatin1String("ps-controller")) || lower.contains(QLatin1String("dualsense")) ||
                   lower.contains(QLatin1String("xbox")) || lower.contains(QLatin1String("gamepad"))) {
            icon = QStringLiteral("🎮");
        } else if (lower.contains(QLatin1String("head")) || lower.contains(QLatin1String("buds")) ||
                   lower.contains(QLatin1String("audio")) || lower.contains(QLatin1String("airpods"))) {
            icon = QStringLiteral("🎧");
        } else if (lower.contains(QLatin1String("wacom")) || lower.contains(QLatin1String("pen"))) {
            icon = QStringLiteral("✏️");
        }

        QVariantMap item;
        item.insert(QStringLiteral("name"), model);
        item.insert(QStringLiteral("icon"), icon);
        item.insert(QStringLiteral("percent"), pct);
        item.insert(QStringLiteral("charging"), charging);
        item.insert(QStringLiteral("low"), !charging && pct <= 20);
        item.insert(QStringLiteral("critical"), !charging && pct <= 12);
        item.insert(QStringLiteral("timeText"), QString());
        list.append(item);
        if (list.size() >= 6) {
            break;
        }
    }
    return list;
}

void RWallDevicesStats::refreshNow() {
    const uint64_t seq = ++m_requestSeq;
    QDBusConnection bus = QDBusConnection::systemBus();
    if (!bus.isConnected()) {
        commitDevices(readSysfsPowerSupplies());
        return;
    }

    QDBusMessage enumMsg = QDBusMessage::createMethodCall(
        QStringLiteral("org.freedesktop.UPower"),
        QStringLiteral("/org/freedesktop/UPower"),
        QStringLiteral("org.freedesktop.UPower"),
        QStringLiteral("EnumerateDevices")
    );
    QDBusPendingCall enumCall = bus.asyncCall(enumMsg, 350);
    auto *enumWatcher = new QDBusPendingCallWatcher(enumCall, this);
    connect(enumWatcher, &QDBusPendingCallWatcher::finished, this, [this, seq](QDBusPendingCallWatcher *w) {
        w->deleteLater();
        if (seq != m_requestSeq) {
            return;
        }
        const QDBusPendingReply<QList<QDBusObjectPath>> reply = *w;
        if (!reply.isValid()) {
            // upowerd unavailable or not installed (e.g. minimal i3/Sway/Hyprland) -> fallback to sysfs!
            commitDevices(readSysfsPowerSupplies());
            return;
        }

        QStringList targetPaths;
        for (const QDBusObjectPath &objPath : reply.value()) {
            const QString p = objPath.path();
            if (!p.endsWith(QLatin1String("/DisplayDevice"))) {
                targetPaths.append(p);
            }
        }
        if (targetPaths.isEmpty()) {
            commitDevices(readSysfsPowerSupplies());
            return;
        }

        struct BatchState {
            int remaining = 0;
            QVariantList items;
        };
        auto batch = std::make_shared<BatchState>();
        batch->remaining = static_cast<int>(targetPaths.size());

        QDBusConnection sysBus = QDBusConnection::systemBus();
        for (const QString &path : targetPaths) {
            QDBusMessage propsMsg = QDBusMessage::createMethodCall(
                QStringLiteral("org.freedesktop.UPower"),
                path,
                QStringLiteral("org.freedesktop.DBus.Properties"),
                QStringLiteral("GetAll")
            );
            propsMsg << QStringLiteral("org.freedesktop.UPower.Device");
            QDBusPendingCall propsCall = sysBus.asyncCall(propsMsg, 350);
            auto *propsWatcher = new QDBusPendingCallWatcher(propsCall, this);
            connect(propsWatcher, &QDBusPendingCallWatcher::finished, this, [this, seq, batch](QDBusPendingCallWatcher *pw) {
                pw->deleteLater();
                if (seq != m_requestSeq) {
                    return;
                }
                const QDBusPendingReply<QVariantMap> pr = *pw;
                if (pr.isValid() && batch->items.size() < 6) {
                    const QVariantMap props = pr.value();
                    const uint32_t type = props.value(QStringLiteral("Type")).toUInt();
                    const bool isPresent = props.value(QStringLiteral("IsPresent")).toBool();
                    const bool isRechargeable = props.value(QStringLiteral("IsRechargeable")).toBool();
                    const double pctRaw = props.value(QStringLiteral("Percentage")).toDouble();

                    if (type != 1 && (isPresent || pctRaw > 0.0) && (type != 0 || isRechargeable || pctRaw > 0.0)) {
                        const int pct = std::clamp(static_cast<int>(std::lround(pctRaw)), 0, 100);
                        const uint32_t state = props.value(QStringLiteral("State")).toUInt();
                        const bool charging = (state == 1 || state == 5);
                        const bool full = (state == 4);
                        const qint64 tEmpty = props.value(QStringLiteral("TimeToEmpty")).toLongLong();
                        const qint64 tFull = props.value(QStringLiteral("TimeToFull")).toLongLong();

                        QString model = props.value(QStringLiteral("Model")).toString().trimmed();
                        if (model.isEmpty()) {
                            model = fallbackNameForUPowerType(type);
                        }
                        if (model.size() > 22) {
                            model = model.left(21) + QStringLiteral("…");
                        }

                        QString timeText;
                        if (charging && tFull > 60) {
                            timeText = QStringLiteral("⚡ ") + formatSecondsShort(tFull);
                        } else if (!charging && !full && tEmpty > 60) {
                            timeText = formatSecondsShort(tEmpty);
                        } else if (full) {
                            timeText = QStringLiteral("100%");
                        }

                        QVariantMap item;
                        item.insert(QStringLiteral("name"), model);
                        item.insert(QStringLiteral("icon"), iconForUPowerType(type));
                        item.insert(QStringLiteral("percent"), pct);
                        item.insert(QStringLiteral("charging"), charging);
                        item.insert(QStringLiteral("low"), !charging && pct <= 20);
                        item.insert(QStringLiteral("critical"), !charging && pct <= 12);
                        item.insert(QStringLiteral("timeText"), timeText);
                        batch->items.append(item);
                    }
                }
                if (--batch->remaining <= 0) {
                    if (batch->items.isEmpty()) {
                        commitDevices(readSysfsPowerSupplies());
                    } else {
                        commitDevices(batch->items);
                    }
                }
            });
        }
    });
}
