#include "gamemode_watcher.h"
#include "rwall_core.h"

#include <QCoreApplication>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCall>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusVariant>

namespace {
constexpr auto kGameModeService = "com.feralinteractive.GameMode";
constexpr auto kGameModePath = "/com/feralinteractive/GameMode";
constexpr auto kGameModeInterface = "com.feralinteractive.GameMode";
constexpr auto kPropsInterface = "org.freedesktop.DBus.Properties";

constexpr auto kScreenSaverService = "org.freedesktop.ScreenSaver";
constexpr auto kScreenSaverPath = "/ScreenSaver";
constexpr auto kScreenSaverInterface = "org.freedesktop.ScreenSaver";

constexpr auto kGnomeScreenSaverService = "org.gnome.ScreenSaver";
constexpr auto kGnomeScreenSaverPath = "/org/gnome/ScreenSaver";
constexpr auto kGnomeScreenSaverInterface = "org.gnome.ScreenSaver";

constexpr auto kUPowerService = "org.freedesktop.UPower";
constexpr auto kUPowerPath = "/org/freedesktop/UPower";
constexpr auto kUPowerInterface = "org.freedesktop.UPower";
}  // namespace

GameModeWatcher *GameModeWatcher::instance() {
    static GameModeWatcher watcher;
    return &watcher;
}

GameModeWatcher::GameModeWatcher(QObject *parent)
    : QObject(parent) {
    // If RWall is running INSIDE Plasma's lock screen greeter itself, don't pause on screensaver!
    const QString appName = QCoreApplication::applicationName();
    m_isLockScreenProcess = appName.contains(QStringLiteral("kscreenlocker"), Qt::CaseInsensitive);

    QDBusConnection bus = QDBusConnection::sessionBus();
    if (!bus.isConnected()) {
        return;
    }

    bus.connect(
        QString::fromLatin1(kGameModeService),
        QString::fromLatin1(kGameModePath),
        QString::fromLatin1(kPropsInterface),
        QStringLiteral("PropertiesChanged"),
        this,
        SLOT(onPropertiesChanged(QString, QVariantMap, QStringList))
    );

    bus.connect(
        QString::fromLatin1(kGameModeService),
        QString::fromLatin1(kGameModePath),
        QString::fromLatin1(kGameModeInterface),
        QStringLiteral("GameRegistered"),
        this,
        SLOT(queryClientCount())
    );

    bus.connect(
        QString::fromLatin1(kGameModeService),
        QString::fromLatin1(kGameModePath),
        QString::fromLatin1(kGameModeInterface),
        QStringLiteral("GameUnregistered"),
        this,
        SLOT(queryClientCount())
    );

    if (!m_isLockScreenProcess) {
        bus.connect(
            QString::fromLatin1(kScreenSaverService),
            QString::fromLatin1(kScreenSaverPath),
            QString::fromLatin1(kScreenSaverInterface),
            QStringLiteral("ActiveChanged"),
            this,
            SLOT(onScreenSaverActiveChanged(bool))
        );
        bus.connect(
            QString::fromLatin1(kGnomeScreenSaverService),
            QString::fromLatin1(kGnomeScreenSaverPath),
            QString::fromLatin1(kGnomeScreenSaverInterface),
            QStringLiteral("ActiveChanged"),
            this,
            SLOT(onScreenSaverActiveChanged(bool))
        );
        queryScreenSaverActive();
    }

    queryClientCount();

    QDBusConnection sysBus = QDBusConnection::systemBus();
    if (sysBus.isConnected()) {
        sysBus.connect(
            QString::fromLatin1(kUPowerService),
            QString::fromLatin1(kUPowerPath),
            QString::fromLatin1(kPropsInterface),
            QStringLiteral("PropertiesChanged"),
            this,
            SLOT(onUPowerPropertiesChanged(QString, QVariantMap, QStringList))
        );
        queryOnBattery();
    }
}

void GameModeWatcher::setEnabled(bool enabled) {
    if (m_enabled == enabled) {
        return;
    }
    m_enabled = enabled;
    if (!m_enabled) {
        rwall_set_paused(0, "gamemode");
    } else {
        queryClientCount();
    }
}

void GameModeWatcher::setScreenSaverPauseEnabled(bool enabled) {
    if (m_screenSaverPauseEnabled == enabled) {
        return;
    }
    m_screenSaverPauseEnabled = enabled;
    if (!m_screenSaverPauseEnabled || m_isLockScreenProcess) {
        rwall_set_paused(0, "screensaver");
    } else {
        queryScreenSaverActive();
    }
}

void GameModeWatcher::setBatteryPauseEnabled(bool enabled) {
    if (m_batteryPauseEnabled == enabled) {
        return;
    }
    m_batteryPauseEnabled = enabled;
    if (!m_batteryPauseEnabled) {
        rwall_set_paused(0, "battery");
    } else {
        queryOnBattery();
    }
}

void GameModeWatcher::onUPowerPropertiesChanged(
    const QString &interfaceName,
    const QVariantMap &changedProperties,
    const QStringList &
) {
    if (interfaceName != QLatin1String(kUPowerInterface)) {
        return;
    }
    auto it = changedProperties.constFind(QStringLiteral("OnBattery"));
    if (it != changedProperties.constEnd()) {
        applyBattery(it.value().toBool());
    }
}

void GameModeWatcher::onPropertiesChanged(
    const QString &interfaceName,
    const QVariantMap &changedProperties,
    const QStringList &
) {
    if (interfaceName != QLatin1String(kGameModeInterface)) {
        return;
    }
    auto it = changedProperties.constFind(QStringLiteral("ClientCount"));
    if (it != changedProperties.constEnd()) {
        applyCount(it.value().toInt());
    }
}

void GameModeWatcher::onScreenSaverActiveChanged(bool active) {
    applyScreenSaver(active);
}

void GameModeWatcher::queryClientCount() {
    QDBusConnection bus = QDBusConnection::sessionBus();
    if (!bus.isConnected()) {
        return;
    }
    QDBusMessage call = QDBusMessage::createMethodCall(
        QString::fromLatin1(kGameModeService),
        QString::fromLatin1(kGameModePath),
        QString::fromLatin1(kPropsInterface),
        QStringLiteral("Get")
    );
    call << QString::fromLatin1(kGameModeInterface) << QStringLiteral("ClientCount");

    QDBusPendingCall pending = bus.asyncCall(call, 250);
    auto *watcher = new QDBusPendingCallWatcher(pending, this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this](QDBusPendingCallWatcher *w) {
        QDBusPendingReply<QDBusVariant> reply = *w;
        if (reply.isValid()) {
            applyCount(reply.value().variant().toInt());
        } else {
            applyCount(0);
        }
        w->deleteLater();
    });
}

void GameModeWatcher::queryScreenSaverActive() {
    if (m_isLockScreenProcess) {
        return;
    }
    QDBusConnection bus = QDBusConnection::sessionBus();
    if (!bus.isConnected()) {
        return;
    }
    QDBusMessage call = QDBusMessage::createMethodCall(
        QString::fromLatin1(kScreenSaverService),
        QString::fromLatin1(kScreenSaverPath),
        QString::fromLatin1(kScreenSaverInterface),
        QStringLiteral("GetActive")
    );
    QDBusPendingCall pending = bus.asyncCall(call, 250);
    auto *watcher = new QDBusPendingCallWatcher(pending, this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this](QDBusPendingCallWatcher *w) {
        QDBusPendingReply<bool> reply = *w;
        if (reply.isValid()) {
            applyScreenSaver(reply.value());
        }
        w->deleteLater();
    });
}

void GameModeWatcher::applyCount(int count) {
    m_lastCount = count;
    // Always report raw GameMode state to Rust; Engine filters per-monitor via pause_on_gamemode.
    rwall_set_paused(count > 0 ? 1 : 0, "gamemode");
}

void GameModeWatcher::applyScreenSaver(bool active) {
    m_lastScreenSaverActive = active;
    if (m_isLockScreenProcess) {
        return;
    }
    rwall_set_paused(active ? 1 : 0, "screensaver");
}

void GameModeWatcher::queryOnBattery() {
    QDBusConnection sysBus = QDBusConnection::systemBus();
    if (!sysBus.isConnected()) {
        return;
    }
    QDBusMessage call = QDBusMessage::createMethodCall(
        QString::fromLatin1(kUPowerService),
        QString::fromLatin1(kUPowerPath),
        QString::fromLatin1(kPropsInterface),
        QStringLiteral("Get")
    );
    call << QString::fromLatin1(kUPowerInterface) << QStringLiteral("OnBattery");

    QDBusPendingCall pending = sysBus.asyncCall(call, 250);
    auto *watcher = new QDBusPendingCallWatcher(pending, this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this](QDBusPendingCallWatcher *w) {
        QDBusPendingReply<QDBusVariant> reply = *w;
        if (reply.isValid()) {
            applyBattery(reply.value().variant().toBool());
        }
        w->deleteLater();
    });
}

void GameModeWatcher::applyBattery(bool onBattery) {
    m_lastOnBattery = onBattery;
    // Always report raw UPower battery state to Rust; Engine filters per-monitor via pause_on_battery.
    rwall_set_paused(onBattery ? 1 : 0, "battery");
}
