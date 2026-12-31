#include "devices_watcher.h"

#include <QDBusConnection>
#include <QDBusInterface>
#include <QDBusObjectPath>
#include <QDBusReply>
#include <QVariantMap>
#include <algorithm>
#include <cmath>

namespace {
QString iconForUPowerType(uint32_t type) {
    // UPower Device Type enum (org.freedesktop.UPower.Device)
    switch (type) {
        case 2: return QStringLiteral("🔋");   // Battery (Laptop)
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
        case 20: return QStringLiteral("🎧");  // Headset / Speakers / Headphones / Other Audio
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

void RWallDevicesStats::refreshNow() {
    QDBusConnection bus = QDBusConnection::systemBus();
    if (!bus.isConnected()) {
        return;
    }

    QDBusInterface upower(
        QStringLiteral("org.freedesktop.UPower"),
        QStringLiteral("/org/freedesktop/UPower"),
        QStringLiteral("org.freedesktop.UPower"),
        bus
    );
    if (!upower.isValid()) {
        return;
    }

    const QDBusReply<QList<QDBusObjectPath>> reply = upower.call(QStringLiteral("EnumerateDevices"));
    if (!reply.isValid()) {
        return;
    }

    QVariantList list;
    const QList<QDBusObjectPath> paths = reply.value();
    for (const QDBusObjectPath &objPath : paths) {
        const QString p = objPath.path();
        if (p.endsWith(QLatin1String("/DisplayDevice"))) {
            continue;
        }
        QDBusInterface dev(
            QStringLiteral("org.freedesktop.UPower"),
            p,
            QStringLiteral("org.freedesktop.DBus.Properties"),
            bus
        );
        if (!dev.isValid()) {
            continue;
        }
        const QDBusReply<QVariantMap> propsReply = dev.call(
            QStringLiteral("GetAll"),
            QStringLiteral("org.freedesktop.UPower.Device")
        );
        if (!propsReply.isValid()) {
            continue;
        }
        const QVariantMap props = propsReply.value();
        const uint32_t type = props.value(QStringLiteral("Type")).toUInt();
        const bool isPresent = props.value(QStringLiteral("IsPresent")).toBool();
        const bool isRechargeable = props.value(QStringLiteral("IsRechargeable")).toBool();
        const double pctRaw = props.value(QStringLiteral("Percentage")).toDouble();

        // Skip AC line-power adapters (type 1) and absent devices without battery data
        if (type == 1 || (!isPresent && pctRaw <= 0.0)) {
            continue;
        }
        if (type == 0 && !isRechargeable && pctRaw <= 0.0) {
            continue;
        }

        const int pct = std::clamp(static_cast<int>(std::lround(pctRaw)), 0, 100);
        const uint32_t state = props.value(QStringLiteral("State")).toUInt();
        // UPower Device State: 1 = Charging, 4 = Fully charged, 5 = Pending charge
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
        list.append(item);
        if (list.size() >= 6) {
            break;
        }
    }

    if (m_devices != list) {
        m_devices = list;
        Q_EMIT devicesChanged();
    }
}
