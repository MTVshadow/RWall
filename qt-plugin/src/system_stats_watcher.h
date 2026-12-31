#pragma once

#include <QElapsedTimer>
#include <QObject>
#include <QString>
#include <QTimer>
#include <QVariantList>
#include <QtQml/qqmlregistration.h>
#include <cstdint>

class RWallSystemStats : public QObject {
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(bool active READ active WRITE setActive NOTIFY activeChanged)
    Q_PROPERTY(bool paused READ paused WRITE setPaused NOTIFY pausedChanged)
    Q_PROPERTY(int intervalMs READ intervalMs WRITE setIntervalMs NOTIFY intervalMsChanged)
    Q_PROPERTY(QString diskPaths READ diskPaths WRITE setDiskPaths NOTIFY diskPathsChanged)
    Q_PROPERTY(int cpuPercent READ cpuPercent NOTIFY statsChanged)
    Q_PROPERTY(double ramUsedGb READ ramUsedGb NOTIFY statsChanged)
    Q_PROPERTY(double ramTotalGb READ ramTotalGb NOTIFY statsChanged)
    Q_PROPERTY(int ramPercent READ ramPercent NOTIFY statsChanged)
    Q_PROPERTY(bool hasGpu READ hasGpu NOTIFY statsChanged)
    Q_PROPERTY(int gpuPercent READ gpuPercent NOTIFY statsChanged)
    Q_PROPERTY(double vramUsedGb READ vramUsedGb NOTIFY statsChanged)
    Q_PROPERTY(double vramTotalGb READ vramTotalGb NOTIFY statsChanged)
    Q_PROPERTY(int cpuTempC READ cpuTempC NOTIFY statsChanged)
    Q_PROPERTY(int gpuTempC READ gpuTempC NOTIFY statsChanged)
    Q_PROPERTY(QVariantList disks READ disks NOTIFY statsChanged)

public:
    explicit RWallSystemStats(QObject *parent = nullptr);

    bool active() const { return m_active; }
    void setActive(bool a);

    bool paused() const { return m_paused; }
    void setPaused(bool p);

    int intervalMs() const { return m_intervalMs; }
    void setIntervalMs(int ms);

    QString diskPaths() const { return m_diskPaths; }
    void setDiskPaths(const QString &paths);

    int cpuPercent() const { return m_cpuPercent; }
    double ramUsedGb() const { return m_ramUsedGb; }
    double ramTotalGb() const { return m_ramTotalGb; }
    int ramPercent() const { return m_ramPercent; }
    bool hasGpu() const { return m_hasGpu; }
    int gpuPercent() const { return m_gpuPercent; }
    double vramUsedGb() const { return m_vramUsedGb; }
    double vramTotalGb() const { return m_vramTotalGb; }
    int cpuTempC() const { return m_cpuTempC; }
    int gpuTempC() const { return m_gpuTempC; }
    QVariantList disks() const { return m_disks; }

    Q_INVOKABLE void sampleNow();

Q_SIGNALS:
    void activeChanged();
    void pausedChanged();
    void intervalMsChanged();
    void diskPathsChanged();
    void statsChanged();

private:
    void updateTimerState();
    void discoverSysfsPaths();
    void readCpu();
    void readMem();
    void readGpuAndTemps();
    void readDisks(bool force);

    QTimer m_timer;
    bool m_active = false;
    bool m_paused = false;
    int m_intervalMs = 2000;
    bool m_sysfsDiscovered = false;

    uint64_t m_prevCpuTotal = 0;
    uint64_t m_prevCpuIdle = 0;

    QString m_gpuBusyPath;
    QString m_vramUsedPath;
    QString m_vramTotalPath;
    QString m_cpuTempPath;
    QString m_gpuTempPath;
    bool m_useNvml = false;

    int m_cpuPercent = 0;
    double m_ramUsedGb = 0.0;
    double m_ramTotalGb = 0.0;
    int m_ramPercent = 0;
    bool m_hasGpu = false;
    int m_gpuPercent = 0;
    double m_vramUsedGb = 0.0;
    double m_vramTotalGb = 0.0;
    int m_cpuTempC = 0;
    int m_gpuTempC = 0;
    QString m_diskPaths;
    QVariantList m_disks;
    QElapsedTimer m_diskTimer;
};
