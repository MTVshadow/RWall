#include "system_stats_watcher.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QSet>
#include <QStorageInfo>
#include <QVariantMap>
#include <algorithm>
#include <cmath>
#include <dlfcn.h>

namespace {

// Runtime-loaded NVIDIA NVML bridge (zero build-time CUDA/NVIDIA dependencies!)
struct NvmlUtilization {
    unsigned int gpu;
    unsigned int memory;
};

struct NvmlMemory {
    unsigned long long total;
    unsigned long long free;
    unsigned long long used;
};

struct NvmlBridge {
    using InitFn = int (*)();
    using ShutdownFn = int (*)();
    using GetHandleFn = int (*)(unsigned int, void **);
    using GetUtilFn = int (*)(void *, NvmlUtilization *);
    using GetMemFn = int (*)(void *, NvmlMemory *);
    using GetTempFn = int (*)(void *, int, unsigned int *);

    void *lib = nullptr;
    void *device = nullptr;
    ShutdownFn shutdownFn = nullptr;
    GetUtilFn getUtilFn = nullptr;
    GetMemFn getMemFn = nullptr;
    GetTempFn getTempFn = nullptr;
    bool initialized = false;
    bool probed = false;

    static NvmlBridge &instance() {
        static NvmlBridge inst;
        return inst;
    }

    bool ensureReady() {
        if (probed) {
            return initialized && device != nullptr;
        }
        probed = true;
        lib = dlopen("libnvidia-ml.so.1", RTLD_LAZY | RTLD_LOCAL);
        if (!lib) {
            lib = dlopen("libnvidia-ml.so", RTLD_LAZY | RTLD_LOCAL);
        }
        if (!lib) {
            return false;
        }
        auto initFn = reinterpret_cast<InitFn>(dlsym(lib, "nvmlInit_v2"));
        if (!initFn) {
            initFn = reinterpret_cast<InitFn>(dlsym(lib, "nvmlInit"));
        }
        shutdownFn = reinterpret_cast<ShutdownFn>(dlsym(lib, "nvmlShutdown"));
        auto getHandleFn = reinterpret_cast<GetHandleFn>(dlsym(lib, "nvmlDeviceGetHandleByIndex_v2"));
        if (!getHandleFn) {
            getHandleFn = reinterpret_cast<GetHandleFn>(dlsym(lib, "nvmlDeviceGetHandleByIndex"));
        }
        getUtilFn = reinterpret_cast<GetUtilFn>(dlsym(lib, "nvmlDeviceGetUtilizationRates"));
        getMemFn = reinterpret_cast<GetMemFn>(dlsym(lib, "nvmlDeviceGetMemoryInfo"));
        getTempFn = reinterpret_cast<GetTempFn>(dlsym(lib, "nvmlDeviceGetTemperature"));

        if (!initFn || !getHandleFn || initFn() != 0) {
            dlclose(lib);
            lib = nullptr;
            return false;
        }
        initialized = true;
        if (getHandleFn(0, &device) != 0 || !device) {
            return false;
        }
        return true;
    }

    ~NvmlBridge() {
        if (initialized && shutdownFn) {
            shutdownFn();
        }
        if (lib) {
            dlclose(lib);
        }
    }
};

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

void RWallSystemStats::setDiskPaths(const QString &paths) {
    const QString trimmed = paths.trimmed();
    if (m_diskPaths == trimmed) {
        return;
    }
    m_diskPaths = trimmed;
    Q_EMIT diskPathsChanged();
    if (m_active && !m_paused) {
        readDisks(true);
        Q_EMIT statsChanged();
    }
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

    // If no AMD/DRM busy counter was found (e.g. NVIDIA proprietary or Intel+NVIDIA Optimus),
    // dynamically probe NVIDIA NVML (libnvidia-ml.so.1) with zero link-time dependency.
    if (!m_hasGpu && NvmlBridge::instance().ensureReady()) {
        m_useNvml = true;
        m_hasGpu = true;
    }

    // Discover CPU & GPU hwmon temperature sensors (AMD Ryzen, Intel Core, laptops, ARM, Intel Arc/i915)
    QString fallbackCpuTemp;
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
             name.contains(QLatin1String("zenpower")) || name.contains(QLatin1String("cpu_thermal")) ||
             name.contains(QLatin1String("x86_pkg_temp")))) {
            m_cpuTempPath = temp1;
        } else if (fallbackCpuTemp.isEmpty() &&
                   (name.contains(QLatin1String("acpitz")) || name.contains(QLatin1String("thinkpad")) ||
                    name.contains(QLatin1String("dell_smm")) || name.contains(QLatin1String("cpu")))) {
            fallbackCpuTemp = temp1;
        } else if (m_gpuTempPath.isEmpty() &&
                   (name.contains(QLatin1String("amdgpu")) || name.contains(QLatin1String("radeon")) ||
                    name.contains(QLatin1String("nouveau")) || name.contains(QLatin1String("xe")) ||
                    name.contains(QLatin1String("i915")))) {
            m_gpuTempPath = temp1;
        }
    }
    if (m_cpuTempPath.isEmpty() && !fallbackCpuTemp.isEmpty()) {
        m_cpuTempPath = fallbackCpuTemp;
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
    if (m_useNvml) {
        auto &nvml = NvmlBridge::instance();
        if (nvml.device) {
            NvmlUtilization util{};
            if (nvml.getUtilFn && nvml.getUtilFn(nvml.device, &util) == 0) {
                m_gpuPercent = std::clamp(static_cast<int>(util.gpu), 0, 100);
                m_hasGpu = true;
            }
            NvmlMemory mem{};
            if (nvml.getMemFn && nvml.getMemFn(nvml.device, &mem) == 0 && mem.total > 0) {
                m_vramUsedGb = static_cast<double>(mem.used) / (1024.0 * 1024.0 * 1024.0);
                m_vramTotalGb = static_cast<double>(mem.total) / (1024.0 * 1024.0 * 1024.0);
            }
            unsigned int tempC = 0;
            if (nvml.getTempFn && nvml.getTempFn(nvml.device, 0 /* NVML_TEMPERATURE_GPU */, &tempC) == 0) {
                m_gpuTempC = static_cast<int>(tempC);
            }
        }
    } else {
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
        if (!m_gpuTempPath.isEmpty() && readInt64File(m_gpuTempPath, val)) {
            m_gpuTempC = static_cast<int>(std::lround(static_cast<double>(val) / 1000.0));
        }
    }
    if (!m_cpuTempPath.isEmpty() && readInt64File(m_cpuTempPath, val)) {
        m_cpuTempC = static_cast<int>(std::lround(static_cast<double>(val) / 1000.0));
    }
}

void RWallSystemStats::readDisks(bool force) {
    if (!force && m_diskTimer.isValid() && m_diskTimer.elapsed() < 15000 && !m_disks.isEmpty()) {
        return;
    }
    m_diskTimer.restart();

    QVariantList result;
    QSet<QByteArray> seenDevices;

    auto appendStorage = [&](const QStorageInfo &info, const QString &customLabel) {
        if (!info.isValid() || !info.isReady() || info.bytesTotal() <= 0) {
            return;
        }
        const qint64 totalBytes = info.bytesTotal();
        const qint64 availBytes = info.bytesAvailable();
        const qint64 usedBytes = totalBytes >= availBytes ? (totalBytes - availBytes) : 0;
        const double totalGb = static_cast<double>(totalBytes) / (1024.0 * 1024.0 * 1024.0);
        const double usedGb = static_cast<double>(usedBytes) / (1024.0 * 1024.0 * 1024.0);
        const int pct = std::clamp(static_cast<int>(std::lround(100.0 * static_cast<double>(usedBytes) / static_cast<double>(totalBytes))), 0, 100);

        QString label = customLabel;
        if (label.isEmpty()) {
            const QString root = info.rootPath();
            if (root == QLatin1String("/")) {
                label = QStringLiteral("/");
            } else if (root == QLatin1String("/home")) {
                label = QStringLiteral("HOME");
            } else {
                label = QFileInfo(root).fileName();
                if (label.isEmpty()) {
                    label = root;
                }
                if (label.size() > 6) {
                    label = label.left(6);
                }
            }
        }

        QVariantMap entry;
        entry.insert(QStringLiteral("label"), label);
        entry.insert(QStringLiteral("path"), info.rootPath());
        entry.insert(QStringLiteral("usedGb"), usedGb);
        entry.insert(QStringLiteral("totalGb"), totalGb);
        entry.insert(QStringLiteral("percent"), pct);
        result.append(entry);
    };

    if (!m_diskPaths.isEmpty()) {
        const QStringList rawList = m_diskPaths.split(QLatin1Char(','), Qt::SkipEmptyParts);
        for (const QString &raw : rawList) {
            QString p = raw.trimmed();
            if (p.startsWith(QLatin1String("~/"))) {
                p = QDir::homePath() + p.mid(1);
            }
            if (p.isEmpty()) {
                continue;
            }
            const QStorageInfo info(p);
            QString lbl;
            if (p == QLatin1String("/")) {
                lbl = QStringLiteral("/");
            } else if (p == QLatin1String("/home")) {
                lbl = QStringLiteral("HOME");
            } else {
                lbl = QFileInfo(p).fileName();
                if (lbl.size() > 6) lbl = lbl.left(6);
            }
            appendStorage(info, lbl);
            if (result.size() >= 5) {
                break;
            }
        }
    } else {
        // Auto-detect: always include `/`, plus separate `/home` and real mounted drives under /mnt, /media, /run/media
        const QStorageInfo rootInfo(QStringLiteral("/"));
        if (rootInfo.isValid() && rootInfo.bytesTotal() > 0) {
            seenDevices.insert(rootInfo.device());
            appendStorage(rootInfo, QStringLiteral("/"));
        }
        const QList<QStorageInfo> volumes = QStorageInfo::mountedVolumes();
        for (const QStorageInfo &vol : volumes) {
            if (result.size() >= 4) {
                break;
            }
            if (!vol.isValid() || !vol.isReady() || vol.isReadOnly() || vol.bytesTotal() < (1024LL * 1024LL * 1024LL)) {
                continue;
            }
            const QString rp = vol.rootPath();
            if (rp == QLatin1String("/") || rp.startsWith(QLatin1String("/boot")) ||
                rp.startsWith(QLatin1String("/efi")) || rp.startsWith(QLatin1String("/snap")) ||
                rp.startsWith(QLatin1String("/var/")) || rp.startsWith(QLatin1String("/sys")) ||
                rp.startsWith(QLatin1String("/proc")) || rp.startsWith(QLatin1String("/dev")) ||
                rp.startsWith(QLatin1String("/tmp"))) {
                continue;
            }
            const QByteArray fs = vol.fileSystemType().toLower();
            if (fs == "tmpfs" || fs == "devtmpfs" || fs == "overlay" || fs == "squashfs" || fs == "ramfs") {
                continue;
            }
            if (!vol.device().isEmpty() && seenDevices.contains(vol.device())) {
                continue;
            }
            const bool interesting = (rp == QLatin1String("/home"))
                || rp.startsWith(QLatin1String("/mnt/"))
                || rp.startsWith(QLatin1String("/media/"))
                || rp.startsWith(QLatin1String("/run/media/"))
                || fs.contains("fuse");
            if (!interesting) {
                continue;
            }
            if (!vol.device().isEmpty()) {
                seenDevices.insert(vol.device());
            }
            appendStorage(vol, QString());
        }
    }

    m_disks = result;
}

void RWallSystemStats::sampleNow() {
    readCpu();
    readMem();
    readGpuAndTemps();
    readDisks(false);
    Q_EMIT statsChanged();
}
