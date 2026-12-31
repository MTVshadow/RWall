#pragma once

#include <QObject>
#include <QTimer>
#include <QVariantList>
#include <QtQml/qqmlregistration.h>

class RWallDevicesStats : public QObject {
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(bool active READ active WRITE setActive NOTIFY activeChanged)
    Q_PROPERTY(bool paused READ paused WRITE setPaused NOTIFY pausedChanged)
    Q_PROPERTY(QVariantList devices READ devices NOTIFY devicesChanged)
    Q_PROPERTY(int count READ count NOTIFY devicesChanged)

public:
    explicit RWallDevicesStats(QObject *parent = nullptr);

    bool active() const { return m_active; }
    void setActive(bool a);

    bool paused() const { return m_paused; }
    void setPaused(bool p);

    QVariantList devices() const { return m_devices; }
    int count() const { return static_cast<int>(m_devices.size()); }

    Q_INVOKABLE void refreshNow();

Q_SIGNALS:
    void activeChanged();
    void pausedChanged();
    void devicesChanged();

private Q_SLOTS:
    void onUPowerDeviceChanged();

private:
    void updateTimerState();
    void ensureDbusSignals();

    QTimer m_timer;
    bool m_active = false;
    bool m_paused = false;
    bool m_dbusConnected = false;
    QVariantList m_devices;
};
