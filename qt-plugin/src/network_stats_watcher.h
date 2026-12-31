#pragma once

#include <QElapsedTimer>
#include <QObject>
#include <QString>
#include <QTimer>
#include <QVariantList>
#include <QtQml/qqmlregistration.h>
#include <cstdint>
#include <deque>

class RWallNetworkStats : public QObject {
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(bool active READ active WRITE setActive NOTIFY activeChanged)
    Q_PROPERTY(bool paused READ paused WRITE setPaused NOTIFY pausedChanged)
    Q_PROPERTY(int intervalMs READ intervalMs WRITE setIntervalMs NOTIFY intervalMsChanged)
    Q_PROPERTY(QString interfaceName READ interfaceName WRITE setInterfaceName NOTIFY interfaceNameChanged)

    Q_PROPERTY(double rxBytesPerSec READ rxBytesPerSec NOTIFY statsChanged)
    Q_PROPERTY(double txBytesPerSec READ txBytesPerSec NOTIFY statsChanged)
    Q_PROPERTY(QString rxFormatted READ rxFormatted NOTIFY statsChanged)
    Q_PROPERTY(QString txFormatted READ txFormatted NOTIFY statsChanged)
    Q_PROPERTY(QString activeInterface READ activeInterface NOTIFY statsChanged)
    Q_PROPERTY(double peakBytesPerSec READ peakBytesPerSec NOTIFY statsChanged)
    Q_PROPERTY(QVariantList rxHistory READ rxHistory NOTIFY statsChanged)
    Q_PROPERTY(QVariantList txHistory READ txHistory NOTIFY statsChanged)
    Q_PROPERTY(double totalRxGb READ totalRxGb NOTIFY statsChanged)
    Q_PROPERTY(double totalTxGb READ totalTxGb NOTIFY statsChanged)

public:
    explicit RWallNetworkStats(QObject *parent = nullptr);

    bool active() const { return m_active; }
    void setActive(bool a);

    bool paused() const { return m_paused; }
    void setPaused(bool p);

    int intervalMs() const { return m_intervalMs; }
    void setIntervalMs(int ms);

    QString interfaceName() const { return m_interfaceName; }
    void setInterfaceName(const QString &iface);

    double rxBytesPerSec() const { return m_rxBps; }
    double txBytesPerSec() const { return m_txBps; }
    QString rxFormatted() const { return m_rxFormatted; }
    QString txFormatted() const { return m_txFormatted; }
    QString activeInterface() const { return m_activeIface; }
    double peakBytesPerSec() const { return m_peakBps; }
    QVariantList rxHistory() const { return m_rxHistory; }
    QVariantList txHistory() const { return m_txHistory; }
    double totalRxGb() const { return m_totalRxGb; }
    double totalTxGb() const { return m_totalTxGb; }

    Q_INVOKABLE void sampleNow();

Q_SIGNALS:
    void activeChanged();
    void pausedChanged();
    void intervalMsChanged();
    void interfaceNameChanged();
    void statsChanged();

private:
    void updateTimerState();
    static QString formatSpeed(double bytesPerSec);

    QTimer m_timer;
    QElapsedTimer m_dtTimer;
    bool m_active = false;
    bool m_paused = false;
    int m_intervalMs = 1000;
    QString m_interfaceName;

    bool m_hasPrev = false;
    uint64_t m_prevRx = 0;
    uint64_t m_prevTx = 0;
    uint64_t m_sessionBaseRx = 0;
    uint64_t m_sessionBaseTx = 0;

    double m_rxBps = 0.0;
    double m_txBps = 0.0;
    double m_peakBps = 131072.0;  // 128 KB/s minimum chart scale
    QString m_rxFormatted = QStringLiteral("0 KB/s");
    QString m_txFormatted = QStringLiteral("0 KB/s");
    QString m_activeIface = QStringLiteral("Auto");
    double m_totalRxGb = 0.0;
    double m_totalTxGb = 0.0;

    std::deque<double> m_rxBuf;
    std::deque<double> m_txBuf;
    QVariantList m_rxHistory;
    QVariantList m_txHistory;
};
