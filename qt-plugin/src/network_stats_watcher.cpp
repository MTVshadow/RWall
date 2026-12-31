#include "network_stats_watcher.h"

#include <QFile>
#include <algorithm>
#include <cmath>

namespace {
constexpr size_t kHistoryLen = 36;

bool isVirtualInterface(const QString &name) {
    return name == QLatin1String("lo")
        || name.startsWith(QLatin1String("docker"))
        || name.startsWith(QLatin1String("veth"))
        || name.startsWith(QLatin1String("br-"))
        || name.startsWith(QLatin1String("virbr"))
        || name.startsWith(QLatin1String("cni"))
        || name.startsWith(QLatin1String("podman"))
        || name.startsWith(QLatin1String("flannel"));
}
}  // namespace

RWallNetworkStats::RWallNetworkStats(QObject *parent)
    : QObject(parent) {
    m_timer.setInterval(m_intervalMs);
    connect(&m_timer, &QTimer::timeout, this, &RWallNetworkStats::sampleNow);
    m_rxBuf.assign(kHistoryLen, 0.0);
    m_txBuf.assign(kHistoryLen, 0.0);
}

void RWallNetworkStats::setActive(bool a) {
    if (m_active == a) return;
    m_active = a;
    Q_EMIT activeChanged();
    updateTimerState();
}

void RWallNetworkStats::setPaused(bool p) {
    if (m_paused == p) return;
    m_paused = p;
    Q_EMIT pausedChanged();
    updateTimerState();
}

void RWallNetworkStats::setIntervalMs(int ms) {
    const int clamped = std::clamp(ms, 500, 10000);
    if (m_intervalMs == clamped) return;
    m_intervalMs = clamped;
    m_timer.setInterval(m_intervalMs);
    Q_EMIT intervalMsChanged();
}

void RWallNetworkStats::setInterfaceName(const QString &iface) {
    const QString trimmed = iface.trimmed();
    if (m_interfaceName == trimmed) return;
    m_interfaceName = trimmed;
    m_hasPrev = false;
    Q_EMIT interfaceNameChanged();
    if (m_active && !m_paused) {
        sampleNow();
    }
}

void RWallNetworkStats::updateTimerState() {
    if (m_active && !m_paused) {
        m_hasPrev = false;
        sampleNow();
        if (!m_timer.isActive()) {
            m_timer.start();
        }
    } else if (m_timer.isActive()) {
        m_timer.stop();
        m_hasPrev = false;
    }
}

QString RWallNetworkStats::formatSpeed(double bps) {
    if (bps < 1024.0) {
        return QString::number(static_cast<int>(std::lround(bps))) + QStringLiteral(" B/s");
    }
    const double kbps = bps / 1024.0;
    if (kbps < 1000.0) {
        return QString::number(kbps, 'f', kbps >= 100.0 ? 0 : 1) + QStringLiteral(" KB/s");
    }
    const double mbps = kbps / 1024.0;
    if (mbps < 1000.0) {
        return QString::number(mbps, 'f', mbps >= 100.0 ? 0 : (mbps >= 10.0 ? 1 : 2)) + QStringLiteral(" MB/s");
    }
    const double gbps = mbps / 1024.0;
    return QString::number(gbps, 'f', 2) + QStringLiteral(" GB/s");
}

void RWallNetworkStats::sampleNow() {
    QFile f(QStringLiteral("/proc/net/dev"));
    if (!f.open(QIODevice::ReadOnly)) {
        return;
    }
    const QByteArray raw = f.readAll();
    const QList<QByteArray> lines = raw.split('\n');

    uint64_t sumRx = 0;
    uint64_t sumTx = 0;
    QString busiestIface;
    uint64_t busiestBytes = 0;

    for (int i = 2; i < lines.size(); ++i) {
        const QByteArray line = lines[i].trimmed();
        const int colon = line.indexOf(':');
        if (colon <= 0) {
            continue;
        }
        const QString iface = QString::fromLatin1(line.left(colon).trimmed());
        if (!m_interfaceName.isEmpty()) {
            if (iface.compare(m_interfaceName, Qt::CaseInsensitive) != 0) {
                continue;
            }
        } else if (isVirtualInterface(iface)) {
            continue;
        }

        const QList<QByteArray> cols = line.mid(colon + 1).simplified().split(' ');
        if (cols.size() < 10) {
            continue;
        }
        const uint64_t rx = cols[0].toULongLong();
        const uint64_t tx = cols[8].toULongLong();
        sumRx += rx;
        sumTx += tx;
        if (rx + tx >= busiestBytes) {
            busiestBytes = rx + tx;
            busiestIface = iface;
        }
    }

    if (!m_interfaceName.isEmpty()) {
        m_activeIface = m_interfaceName;
    } else if (!busiestIface.isEmpty()) {
        m_activeIface = busiestIface;
    } else {
        m_activeIface = QStringLiteral("Auto");
    }

    if (!m_hasPrev) {
        m_prevRx = sumRx;
        m_prevTx = sumTx;
        if (m_sessionBaseRx == 0 && m_sessionBaseTx == 0) {
            m_sessionBaseRx = sumRx;
            m_sessionBaseTx = sumTx;
        }
        m_dtTimer.restart();
        m_hasPrev = true;
        return;
    }

    const double dtSec = std::max(0.1, static_cast<double>(m_dtTimer.restart()) / 1000.0);
    const uint64_t dRx = sumRx >= m_prevRx ? (sumRx - m_prevRx) : 0;
    const uint64_t dTx = sumTx >= m_prevTx ? (sumTx - m_prevTx) : 0;
    m_prevRx = sumRx;
    m_prevTx = sumTx;

    m_rxBps = static_cast<double>(dRx) / dtSec;
    m_txBps = static_cast<double>(dTx) / dtSec;
    m_rxFormatted = formatSpeed(m_rxBps);
    m_txFormatted = formatSpeed(m_txBps);

    const uint64_t sessRx = sumRx >= m_sessionBaseRx ? (sumRx - m_sessionBaseRx) : 0;
    const uint64_t sessTx = sumTx >= m_sessionBaseTx ? (sumTx - m_sessionBaseTx) : 0;
    m_totalRxGb = static_cast<double>(sessRx) / (1024.0 * 1024.0 * 1024.0);
    m_totalTxGb = static_cast<double>(sessTx) / (1024.0 * 1024.0 * 1024.0);

    m_rxBuf.push_back(m_rxBps);
    m_txBuf.push_back(m_txBps);
    while (m_rxBuf.size() > kHistoryLen) m_rxBuf.pop_front();
    while (m_txBuf.size() > kHistoryLen) m_txBuf.pop_front();

    double maxVal = 65536.0;  // 64 KB/s floor so idle noise stays flat near bottom
    for (double v : m_rxBuf) maxVal = std::max(maxVal, v);
    for (double v : m_txBuf) maxVal = std::max(maxVal, v);
    m_peakBps = maxVal;

    m_rxHistory.clear();
    m_txHistory.clear();
    m_rxHistory.reserve(static_cast<qsizetype>(m_rxBuf.size()));
    m_txHistory.reserve(static_cast<qsizetype>(m_txBuf.size()));
    for (double v : m_rxBuf) m_rxHistory.append(v / maxVal);
    for (double v : m_txBuf) m_txHistory.append(v / maxVal);

    Q_EMIT statsChanged();
}
