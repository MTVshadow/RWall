#pragma once

#include <QObject>
#include <QVariantMap>

class GameModeWatcher : public QObject {
    Q_OBJECT

public:
    static GameModeWatcher *instance();

    void setEnabled(bool enabled);
    bool isEnabled() const { return m_enabled; }

    void setScreenSaverPauseEnabled(bool enabled);
    bool isScreenSaverPauseEnabled() const { return m_screenSaverPauseEnabled; }

    void setBatteryPauseEnabled(bool enabled);
    bool isBatteryPauseEnabled() const { return m_batteryPauseEnabled; }

private Q_SLOTS:
    void onPropertiesChanged(
        const QString &interfaceName,
        const QVariantMap &changedProperties,
        const QStringList &invalidatedProperties
    );
    void onUPowerPropertiesChanged(
        const QString &interfaceName,
        const QVariantMap &changedProperties,
        const QStringList &invalidatedProperties
    );
    void onScreenSaverActiveChanged(bool active);
    void queryClientCount();
    void queryScreenSaverActive();
    void queryOnBattery();

private:
    explicit GameModeWatcher(QObject *parent = nullptr);
    void applyCount(int count);
    void applyScreenSaver(bool active);
    void applyBattery(bool onBattery);

    bool m_enabled = true;
    bool m_screenSaverPauseEnabled = true;
    bool m_batteryPauseEnabled = false;
    bool m_isLockScreenProcess = false;
    int m_lastCount = 0;
    bool m_lastScreenSaverActive = false;
    bool m_lastOnBattery = false;
};
