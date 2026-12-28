#include "system_stats_watcher.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <algorithm>
#include <cmath>

namespace {
bool readTextFile(const QString &path, QByteArray &out) {
    if (path.isEmpty()) {
        return false;
    }
    QFile f(path);
    if (!f.open(QIODevice::ReadOnly)) {
        return false;
    }
    out = f.readAll();
    return !out.isEmpty();
}

bool readInt64File(const QString &path, qint64 &val) {
    QByteArray raw;
    if (!readTextFile(path, raw)) {
        return false;
    }
    bool ok = false;
    val = raw.trimmed().toLongLong(&ok);
    return ok;
}
}  // namespace

RWallSystemStats::RWallSystemStats(QObject *parent)
    : QObject(parent) {
    m_timer.setInterval(m_intervalMs);
    connect(&m_timer, &QTimer::timeout, this, &RWallSystemStats::sampleNow);
}

void RWallSystemStats::setActive(bool a) {
    if (m_active == a) {
        return;
    }
    m_active = a;
    Q_EMIT activeChanged();
    updateTimerState();
}

void RWallSystemStats::setPaused(bool p) {
    if (m_paused == p) {
        return;
    }
    m_paused = p;
    Q_EMIT pausedChanged();
    updateTimerState();
}

void RWallSystemStats::setIntervalMs(int ms) {
    const int clamped = std::clamp(ms, 500, 30000);
    if (m_intervalMs == clamped) {
        return;
    }
    m_intervalMs = clamped;
    m_timer.setInterval(m_intervalMs);
    Q_EMIT intervalMsChanged();
}

void RWallSystemStats::updateTimerState() {
    if (m_active && !m_paused) {
        if (!m_sysfsDiscovered) {
            discoverSysfsPaths();
        }
        sampleNow();
        if (!m_timer.isActive()) {
            m_timer.start();
        }
    } else if (m_timer.isActive()) {
        m_timer.stop();
    }
}

void RWallSystemStats::discoverSysfsPaths() {
    m_sysfsDiscovered = true;

    // Discover AMD/Intel DRM sysfs counters (gpu_busy_percent + VRAM)
    QDir drmDir(QStringLiteral("/sys/class/drm"));
    const QStringList cards = drmDir.entryList({QStringLiteral("card*")}, QDir::Dirs);
    for (const QString &card : cards) {
        if (card.contains(QLatin1Char('-'))) {
            continue;  // skip card0-HDMI-A-1 connector dirs
        }
        const QString dev = drmDir.filePath(card + QStringLiteral("/device"));
        const QString busy = dev + QStringLiteral("/gpu_busy_percent");
        if (QFileInfo::exists(busy)) {
            m_gpuBusyPath = busy;
            const QString vu = dev + QStringLiteral("/mem_info_vram_used");
            const QString vt = dev + QStringLiteral("/mem_info_vram_total");
            if (QFileInfo::exists(vu) && QFileInfo::exists(vt)) {
                m_vramUsedPath = vu;
                m_vramTotalPath = vt;
            }
            m_hasGpu = true;
            break;
        }
    }

    // Discover CPU & GPU hwmon temperature sensors
    QDir hwmonDir(QStringLiteral("/sys/class/hwmon"));
    const QStringList hwmons = hwmonDir.entryList({QStringLiteral("hwmon*")}, QDir::Dirs);
    for (const QString &hm : hwmons) {
        const QString base = hwmonDir.filePath(hm);
        QByteArray nameRaw;
        if (!readTextFile(base + QStringLiteral("/name"), nameRaw)) {
            continue;
        }
        const QString name = QString::fromLatin1(nameRaw.trimmed()).toLower();
        const QString temp1 = base + QStringLiteral("/temp1_input");
        if (!QFileInfo::exists(temp1)) {
            continue;
        }
        if (m_cpuTempPath.isEmpty() &&
            (name.contains(QLatin1String("k10temp")) || name.contains(QLatin1String("coretemp")) ||
             name.contains(QLatin1String("zenpower")) || name.contains(QLatin1String("cpu")))) {
            m_cpuTempPath = temp1;
        } else if (m_gpuTempPath.isEmpty() &&
                   (name.contains(QLatin1String("amdgpu")) || name.contains(QLatin1String("radeon")) ||
                    name.contains(QLatin1String("nouveau")) || name.contains(QLatin1String("xe")))) {
            m_gpuTempPath = temp1;
        }
    }
}

void RWallSystemStats::readCpu() {
    QByteArray raw;
    if (!readTextFile(QStringLiteral("/proc/stat"), raw)) {
        return;
    }
    const int nl = raw.indexOf('\n');
    const QByteArray firstLine = (nl > 0 ? raw.left(nl) : raw).simplified();
    const QList<QByteArray> parts = firstLine.split(' ');
    if (parts.size() < 5 || parts[0] != "cpu") {
        return;
    }
    uint64_t total = 0;
    uint64_t idle = 0;
    for (int i = 1; i < parts.size(); ++i) {
        const uint64_t v = parts[i].toULongLong();
        total += v;
        if (i == 4 || i == 5) {  // idle + iowait
            idle += v;
        }
    }
    if (m_prevCpuTotal > 0 && total > m_prevCpuTotal) {
        const uint64_t dTotal = total - m_prevCpuTotal;
        const uint64_t dIdle = idle >= m_prevCpuIdle ? (idle - m_prevCpuIdle) : 0;
        const double pct = 100.0 * static_cast<double>(dTotal - std::min(dTotal, dIdle)) / static_cast<double>(dTotal);
        m_cpuPercent = std::clamp(static_cast<int>(std::lround(pct)), 0, 100);
    }
    m_prevCpuTotal = total;
    m_prevCpuIdle = idle;
}

void RWallSystemStats::readMem() {
    QByteArray raw;
    if (!readTextFile(QStringLiteral("/proc/meminfo"), raw)) {
        return;
    }
    uint64_t totalKb = 0;
    uint64_t availKb = 0;
    const QList<QByteArray> lines = raw.split('\n');
    for (const QByteArray &line : lines) {
        if (line.startsWith("MemTotal:")) {
            const QList<QByteArray> p = line.simplified().split(' ');
            if (p.size() >= 2) totalKb = p[1].toULongLong();
        } else if (line.startsWith("MemAvailable:")) {
            const QList<QByteArray> p = line.simplified().split(' ');
            if (p.size() >= 2) availKb = p[1].toULongLong();
        }
        if (totalKb > 0 && availKb > 0) {
            break;
        }
    }
    if (totalKb > 0) {
        const uint64_t usedKb = totalKb >= availKb ? (totalKb - availKb) : 0;
        m_ramTotalGb = static_cast<double>(totalKb) / (1024.0 * 1024.0);
        m_ramUsedGb = static_cast<double>(usedKb) / (1024.0 * 1024.0);
        m_ramPercent = std::clamp(static_cast<int>(std::lround(100.0 * usedKb / totalKb)), 0, 100);
    }
}

void RWallSystemStats::readGpuAndTemps() {
    qint64 val = 0;
    if (!m_gpuBusyPath.isEmpty() && readInt64File(m_gpuBusyPath, val)) {
        m_gpuPercent = std::clamp(static_cast<int>(val), 0, 100);
        m_hasGpu = true;
    }
    if (!m_vramUsedPath.isEmpty() && readInt64File(m_vramUsedPath, val)) {
        m_vramUsedGb = static_cast<double>(val) / (1024.0 * 1024.0 * 1024.0);
    }
    if (!m_vramTotalPath.isEmpty() && readInt64File(m_vramTotalPath, val)) {
        m_vramTotalGb = static_cast<double>(val) / (1024.0 * 1024.0 * 1024.0);
    }
    if (!m_cpuTempPath.isEmpty() && readInt64File(m_cpuTempPath, val)) {
        m_cpuTempC = static_cast<int>(std::lround(static_cast<double>(val) / 1000.0));
    }
    if (!m_gpuTempPath.isEmpty() && readInt64File(m_gpuTempPath, val)) {
        m_gpuTempC = static_cast<int>(std::lround(static_cast<double>(val) / 1000.0));
    }
}

void RWallSystemStats::sampleNow() {
    readCpu();
    readMem();
    readGpuAndTemps();
    Q_EMIT statsChanged();
}
