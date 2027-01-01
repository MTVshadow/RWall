#include "daemon_config.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonDocument>
#include <QSaveFile>
#include <QStandardPaths>

DaemonConfig::DaemonConfig(QObject *parent)
    : QObject(parent) {
    QString cfgBase = QStandardPaths::writableLocation(QStandardPaths::ConfigLocation);
    if (cfgBase.isEmpty()) {
        cfgBase = QDir::homePath() + QStringLiteral("/.config");
    }
    const QString dir = cfgBase + QStringLiteral("/rwall");
    QDir().mkpath(dir);
    m_path = dir + QStringLiteral("/daemon.json");

    m_saveTimer.setSingleShot(true);
    m_saveTimer.setInterval(80);
    connect(&m_saveTimer, &QTimer::timeout, this, &DaemonConfig::saveNow);

    m_reloadTimer.setSingleShot(true);
    m_reloadTimer.setInterval(60);
    connect(&m_reloadTimer, &QTimer::timeout, this, &DaemonConfig::reload);

    connect(&m_watcher, &QFileSystemWatcher::fileChanged, this, [this]() {
        if (m_ignoreNextWatch) {
            m_ignoreNextWatch = false;
            ensureWatch();
            return;
        }
        m_reloadTimer.start();
    });
    connect(&m_watcher, &QFileSystemWatcher::directoryChanged, this, [this]() {
        if (m_ignoreNextWatch) {
            m_ignoreNextWatch = false;
            ensureWatch();
            return;
        }
        if (QFileInfo::exists(m_path)) {
            m_reloadTimer.start();
        }
    });

    loadFromDisk();
    ensureWatch();
}

QVariantMap DaemonConfig::defaultMonitorConfig() {
    QVariantMap m;
    m.insert(QStringLiteral("Image"), QString());
    m.insert(QStringLiteral("GalleryDir"), QString());
    m.insert(QStringLiteral("PlaylistDir"), QString());
    m.insert(QStringLiteral("PlaylistInterval"), 600);
    m.insert(QStringLiteral("PlaylistShuffle"), false);
    m.insert(QStringLiteral("Transition"), QStringLiteral("fade"));
    m.insert(QStringLiteral("TransitionDuration"), 0.7);
    m.insert(QStringLiteral("TransitionAngle"), 30.0);
    m.insert(QStringLiteral("FillMode"), QStringLiteral("cover"));
    m.insert(QStringLiteral("FlipHorizontal"), false);
    m.insert(QStringLiteral("FlipVertical"), false);
    m.insert(QStringLiteral("Rotation"), 0);
    m.insert(QStringLiteral("PlaybackSpeed"), 1.0);
    m.insert(QStringLiteral("EffectsMask"), 0);
    m.insert(QStringLiteral("EffectIntensity"), 0.75);
    m.insert(QStringLiteral("EffectParamsJson"), QStringLiteral("{}"));
    m.insert(QStringLiteral("OverlaySource"), QString());
    m.insert(QStringLiteral("OverlayBlend"), QStringLiteral("screen"));
    m.insert(QStringLiteral("OverlayOpacity"), 0.85);
    m.insert(QStringLiteral("AudioReactive"), false);
    m.insert(QStringLiteral("AudioSensitivity"), 1.0);
    m.insert(QStringLiteral("AudioAlsaMode"), false);
    m.insert(QStringLiteral("AudioAlsaDevice"), QString());
    m.insert(QStringLiteral("AmbientEnabled"), false);
    m.insert(QStringLiteral("AmbientSource"), QString());
    m.insert(QStringLiteral("AmbientVolume"), 0.35);
    m.insert(QStringLiteral("AmbientPauseOnWallpaperPause"), true);
    m.insert(QStringLiteral("AmbientMediaBehavior"), QStringLiteral("duck"));
    m.insert(QStringLiteral("FxAudioMask"), 81919);
    m.insert(QStringLiteral("FxAudioStrength"), 0.85);
    m.insert(QStringLiteral("WidgetAudioPulse"), false);
    m.insert(QStringLiteral("EqOpacity"), 0.85);
    m.insert(QStringLiteral("CircleOpacity"), 0.90);
    m.insert(QStringLiteral("VizApplyEffects"), false);
    m.insert(QStringLiteral("VizColorMode"), QStringLiteral("white"));
    m.insert(QStringLiteral("VizCustomColor"), QStringLiteral("#59D9FF"));
    m.insert(QStringLiteral("EqColorMode"), QStringLiteral("white"));
    m.insert(QStringLiteral("EqCustomColor"), QStringLiteral("#59D9FF"));
    m.insert(QStringLiteral("CircleX"), 0.5);
    m.insert(QStringLiteral("CircleY"), 0.5);
    m.insert(QStringLiteral("CircleScale"), 1.0);
    m.insert(QStringLiteral("EqScale"), 1.0);
    m.insert(QStringLiteral("CircleStyle"), QStringLiteral("wave"));
    m.insert(QStringLiteral("EqStyle"), QStringLiteral("bars"));
    m.insert(QStringLiteral("EqOffsetY"), 0.0);
    m.insert(QStringLiteral("EqMirror"), false);
    m.insert(QStringLiteral("CircleAmp"), 1.0);
    m.insert(QStringLiteral("CircleRotSpeed"), 0.0);
    m.insert(QStringLiteral("CircleThickness"), 1.0);
    m.insert(QStringLiteral("CircleGlow"), 1.0);
    m.insert(QStringLiteral("EqDensity"), 1.0);
    m.insert(QStringLiteral("EqBarWidth"), 1.0);
    m.insert(QStringLiteral("EqGlow"), 1.0);
    m.insert(QStringLiteral("EqShowPeaks"), true);
    m.insert(QStringLiteral("CircleSides"), 6);
    m.insert(QStringLiteral("CircleMorph"), 0.0);
    m.insert(QStringLiteral("CircleAspect"), 1.0);
    m.insert(QStringLiteral("CircleAngle"), 0.0);
    m.insert(QStringLiteral("EqShapeMode"), 0);
    m.insert(QStringLiteral("EqCurve"), 0.0);
    m.insert(QStringLiteral("EqTilt"), 0.0);
    m.insert(QStringLiteral("EqWidth"), 1.0);
    m.insert(QStringLiteral("EqOffsetX"), 0.0);
    m.insert(QStringLiteral("ShowMprisArt"), false);
    m.insert(QStringLiteral("ShowMprisTrack"), false);
    m.insert(QStringLiteral("MprisVinylSpin"), false);
    m.insert(QStringLiteral("MprisArtColor"), false);
    m.insert(QStringLiteral("PaletteSyncPlasma"), false);
    m.insert(QStringLiteral("CustomShader"), QString());
    m.insert(QStringLiteral("CustomShaderParamsJson"), QString());
    m.insert(QStringLiteral("CustomWidgetsEnabled"), false);
    m.insert(QStringLiteral("CustomWidgetsJson"), QStringLiteral("[]"));
    m.insert(QStringLiteral("ClockEnabled"), false);
    m.insert(QStringLiteral("ClockStyle"), QStringLiteral("minimal"));
    m.insert(QStringLiteral("ClockEffect"), QStringLiteral("none"));
    m.insert(QStringLiteral("ClockFont"), QString());
    m.insert(QStringLiteral("ClockFontWeight"), QStringLiteral("auto"));
    m.insert(QStringLiteral("ClockPosition"), QStringLiteral("top-right"));
    m.insert(QStringLiteral("ClockScale"), 1.0);
    m.insert(QStringLiteral("ClockOpacity"), 0.92);
    m.insert(QStringLiteral("ClockShowSeconds"), false);
    m.insert(QStringLiteral("ClockShowDate"), true);
    m.insert(QStringLiteral("Clock24Hour"), true);
    m.insert(QStringLiteral("ClockColorMode"), QStringLiteral("white"));
    m.insert(QStringLiteral("ClockCustomColor"), QStringLiteral("#FFFFFF"));
    m.insert(QStringLiteral("ClockAudioReact"), false);
    m.insert(QStringLiteral("ClockAudioStrength"), 1.0);
    m.insert(QStringLiteral("SysMonEnabled"), false);
    m.insert(QStringLiteral("SysMonStyle"), QStringLiteral("glass"));
    m.insert(QStringLiteral("SysMonPosition"), QStringLiteral("bottom-left"));
    m.insert(QStringLiteral("SysMonScale"), 1.0);
    m.insert(QStringLiteral("SysMonOpacity"), 0.90);
    m.insert(QStringLiteral("SysMonColorMode"), QStringLiteral("white"));
    m.insert(QStringLiteral("SysMonCustomColor"), QStringLiteral("#FFFFFF"));
    m.insert(QStringLiteral("SysMonShowGpu"), true);
    m.insert(QStringLiteral("SysMonShowTemp"), true);
    m.insert(QStringLiteral("SysMonAudioReact"), false);
    m.insert(QStringLiteral("SysMonAudioStrength"), 1.0);
    m.insert(QStringLiteral("WeatherEnabled"), false);
    m.insert(QStringLiteral("WeatherCity"), QStringLiteral("Kyiv"));
    m.insert(QStringLiteral("WeatherStyle"), QStringLiteral("glass"));
    m.insert(QStringLiteral("WeatherPosition"), QStringLiteral("top-left"));
    m.insert(QStringLiteral("WeatherScale"), 1.0);
    m.insert(QStringLiteral("WeatherOpacity"), 0.90);
    m.insert(QStringLiteral("WeatherColorMode"), QStringLiteral("white"));
    m.insert(QStringLiteral("WeatherCustomColor"), QStringLiteral("#FFFFFF"));
    m.insert(QStringLiteral("WeatherAudioReact"), false);
    m.insert(QStringLiteral("WeatherAudioStrength"), 1.0);
    m.insert(QStringLiteral("WeatherAutoRain"), false);
    m.insert(QStringLiteral("WeatherEffectMode"), QStringLiteral("off"));
    m.insert(QStringLiteral("WeatherEffectIntensity"), 0.55);
    m.insert(QStringLiteral("WeatherEffectOpacity"), 0.80);
    m.insert(QStringLiteral("WeatherNightDim"), false);
    m.insert(QStringLiteral("MouseParallax"), 0.0);
    m.insert(QStringLiteral("GameModeAutoPause"), true);
    m.insert(QStringLiteral("PauseOnFullscreen"), true);
    m.insert(QStringLiteral("PauseOnMaximized"), false);
    m.insert(QStringLiteral("PauseOnLockScreen"), true);
    m.insert(QStringLiteral("PauseOnBattery"), false);
    m.insert(QStringLiteral("HwAccel"), true);
    m.insert(QStringLiteral("FpsLimit"), 0);
    m.insert(QStringLiteral("AntiAliasing"), 0);
    m.insert(QStringLiteral("PostProcessing"), 0);
    m.insert(QStringLiteral("LightingMode"), 0);
    m.insert(QStringLiteral("ReflectionMode"), 0);
    m.insert(QStringLiteral("GraphicsStrength"), 0.75);
    m.insert(QStringLiteral("BlurMode"), 0);
    m.insert(QStringLiteral("BlurStrength"), 0.65);
    m.insert(QStringLiteral("BlurRadius"), 1.0);
    m.insert(QStringLiteral("VignetteEnabled"), false);
    m.insert(QStringLiteral("VignetteMode"), 0);
    m.insert(QStringLiteral("VignetteStrength"), 0.55);
    m.insert(QStringLiteral("VignetteRadius"), 0.62);
    m.insert(QStringLiteral("VignetteSoftness"), 0.45);
    m.insert(QStringLiteral("VignetteColor"), QStringLiteral("#000000"));
    m.insert(QStringLiteral("ClockOffsetX"), 0.0);
    m.insert(QStringLiteral("ClockOffsetY"), 0.0);
    m.insert(QStringLiteral("ClockBgOpacity"), -1.0);
    m.insert(QStringLiteral("ClockBgColor"), QStringLiteral("#0D1018"));
    m.insert(QStringLiteral("ClockRadius"), -1);
    m.insert(QStringLiteral("ClockBorderWidth"), -1);
    m.insert(QStringLiteral("ClockLetterSpacing"), 0.0);
    m.insert(QStringLiteral("SysMonFont"), QString());
    m.insert(QStringLiteral("SysMonOffsetX"), 0.0);
    m.insert(QStringLiteral("SysMonOffsetY"), 0.0);
    m.insert(QStringLiteral("SysMonBgOpacity"), -1.0);
    m.insert(QStringLiteral("SysMonBgColor"), QStringLiteral("#0D1018"));
    m.insert(QStringLiteral("SysMonRadius"), -1);
    m.insert(QStringLiteral("SysMonBorderWidth"), -1);
    m.insert(QStringLiteral("SysMonShowCpu"), true);
    m.insert(QStringLiteral("SysMonShowRam"), true);
    m.insert(QStringLiteral("SysMonShowVram"), true);
    m.insert(QStringLiteral("SysMonShowBars"), true);
    m.insert(QStringLiteral("SysMonIntervalMs"), 2000);
    m.insert(QStringLiteral("WeatherFont"), QString());
    m.insert(QStringLiteral("WeatherOffsetX"), 0.0);
    m.insert(QStringLiteral("WeatherOffsetY"), 0.0);
    m.insert(QStringLiteral("WeatherBgOpacity"), -1.0);
    m.insert(QStringLiteral("WeatherBgColor"), QStringLiteral("#0D1018"));
    m.insert(QStringLiteral("WeatherRadius"), -1);
    m.insert(QStringLiteral("WeatherBorderWidth"), -1);
    m.insert(QStringLiteral("WeatherUseFahrenheit"), false);
    m.insert(QStringLiteral("WeatherShowCity"), true);
    m.insert(QStringLiteral("WeatherShowCondition"), true);
    m.insert(QStringLiteral("WeatherShowWind"), true);
    m.insert(QStringLiteral("WeatherShowHumidity"), true);
    m.insert(QStringLiteral("SysMonShowDisks"), true);
    m.insert(QStringLiteral("SysMonDiskPaths"), QString());
    m.insert(QStringLiteral("NetEnabled"), false);
    m.insert(QStringLiteral("NetStyle"), QStringLiteral("glass"));
    m.insert(QStringLiteral("NetPosition"), QStringLiteral("bottom-right"));
    m.insert(QStringLiteral("NetScale"), 1.0);
    m.insert(QStringLiteral("NetOpacity"), 0.90);
    m.insert(QStringLiteral("NetColorMode"), QStringLiteral("white"));
    m.insert(QStringLiteral("NetCustomColor"), QStringLiteral("#FFFFFF"));
    m.insert(QStringLiteral("NetFont"), QString());
    m.insert(QStringLiteral("NetOffsetX"), 0.0);
    m.insert(QStringLiteral("NetOffsetY"), 0.0);
    m.insert(QStringLiteral("NetBgOpacity"), -1.0);
    m.insert(QStringLiteral("NetBgColor"), QStringLiteral("#0D1018"));
    m.insert(QStringLiteral("NetRadius"), -1);
    m.insert(QStringLiteral("NetBorderWidth"), -1);
    m.insert(QStringLiteral("NetInterface"), QString());
    m.insert(QStringLiteral("NetShowGraph"), true);
    m.insert(QStringLiteral("NetShowInterface"), true);
    m.insert(QStringLiteral("NetShowTotal"), false);
    m.insert(QStringLiteral("NetIntervalMs"), 1000);
    m.insert(QStringLiteral("NetAudioReact"), false);
    m.insert(QStringLiteral("NetAudioStrength"), 1.0);
    m.insert(QStringLiteral("DevEnabled"), false);
    m.insert(QStringLiteral("DevStyle"), QStringLiteral("glass"));
    m.insert(QStringLiteral("DevPosition"), QStringLiteral("top-center"));
    m.insert(QStringLiteral("DevScale"), 1.0);
    m.insert(QStringLiteral("DevOpacity"), 0.90);
    m.insert(QStringLiteral("DevColorMode"), QStringLiteral("white"));
    m.insert(QStringLiteral("DevCustomColor"), QStringLiteral("#FFFFFF"));
    m.insert(QStringLiteral("DevFont"), QString());
    m.insert(QStringLiteral("DevOffsetX"), 0.0);
    m.insert(QStringLiteral("DevOffsetY"), 0.0);
    m.insert(QStringLiteral("DevBgOpacity"), -1.0);
    m.insert(QStringLiteral("DevBgColor"), QStringLiteral("#0D1018"));
    m.insert(QStringLiteral("DevRadius"), -1);
    m.insert(QStringLiteral("DevBorderWidth"), -1);
    m.insert(QStringLiteral("DevShowBars"), true);
    m.insert(QStringLiteral("DevShowTimeLeft"), true);
    m.insert(QStringLiteral("DevShowWhenEmpty"), false);
    m.insert(QStringLiteral("DevAudioReact"), false);
    m.insert(QStringLiteral("DevAudioStrength"), 1.0);
    return m;
}

QVariantMap DaemonConfig::configForOutput(const QString &outputName) const {
    QVariantMap result = defaultMonitorConfig();

    const QJsonObject defObj = m_root.value(QStringLiteral("default")).toObject();
    for (auto it = defObj.constBegin(); it != defObj.constEnd(); ++it) {
        result.insert(it.key(), it.value().toVariant());
    }

    const QJsonObject outputsObj = m_root.value(QStringLiteral("outputs")).toObject();
    if (!outputName.isEmpty() && outputName != QLatin1String("__all__")) {
        const QJsonObject outObj = outputsObj.value(outputName).toObject();
        for (auto it = outObj.constBegin(); it != outObj.constEnd(); ++it) {
            result.insert(it.key(), it.value().toVariant());
        }
    }
    return result;
}

void DaemonConfig::setValue(const QString &outputName, const QString &key, const QVariant &value) {
    if (key.isEmpty()) {
        return;
    }
    const QJsonValue jval = QJsonValue::fromVariant(value);
    if (outputName.isEmpty() || outputName == QLatin1String("__all__")) {
        QJsonObject defObj = m_root.value(QStringLiteral("default")).toObject();
        defObj.insert(key, jval);
        m_root.insert(QStringLiteral("default"), defObj);

        QJsonObject outputsObj = m_root.value(QStringLiteral("outputs")).toObject();
        for (const QString &outKey : outputsObj.keys()) {
            QJsonObject o = outputsObj.value(outKey).toObject();
            o.insert(key, jval);
            outputsObj.insert(outKey, o);
        }
        m_root.insert(QStringLiteral("outputs"), outputsObj);
    } else {
        QJsonObject outputsObj = m_root.value(QStringLiteral("outputs")).toObject();
        QJsonObject outObj = outputsObj.value(outputName).toObject();
        outObj.insert(key, jval);
        outputsObj.insert(outputName, outObj);
        m_root.insert(QStringLiteral("outputs"), outputsObj);
    }

    ++m_revision;
    scheduleSave();
    Q_EMIT outputConfigChanged(outputName);
    Q_EMIT configChanged();
}

void DaemonConfig::setOutputConfig(const QString &outputName, const QVariantMap &map) {
    QJsonObject obj;
    for (auto it = map.constBegin(); it != map.constEnd(); ++it) {
        obj.insert(it.key(), QJsonValue::fromVariant(it.value()));
    }
    if (outputName.isEmpty() || outputName == QLatin1String("__all__")) {
        m_root.insert(QStringLiteral("default"), obj);
        QJsonObject outputsObj = m_root.value(QStringLiteral("outputs")).toObject();
        for (const QString &outKey : outputsObj.keys()) {
            outputsObj.insert(outKey, obj);
        }
        m_root.insert(QStringLiteral("outputs"), outputsObj);
    } else {
        QJsonObject outputsObj = m_root.value(QStringLiteral("outputs")).toObject();
        outputsObj.insert(outputName, obj);
        m_root.insert(QStringLiteral("outputs"), outputsObj);
    }

    ++m_revision;
    scheduleSave();
    Q_EMIT outputConfigChanged(outputName);
    Q_EMIT configChanged();
}

void DaemonConfig::ensureWatch() {
    const QString dir = QFileInfo(m_path).absolutePath();
    if (!m_watcher.directories().contains(dir) && QDir(dir).exists()) {
        m_watcher.addPath(dir);
    }
    if (!m_watcher.files().contains(m_path) && QFileInfo::exists(m_path)) {
        m_watcher.addPath(m_path);
    }
}

void DaemonConfig::loadFromDisk() {
    QFile f(m_path);
    if (!f.open(QIODevice::ReadOnly)) {
        return;
    }
    const QJsonDocument doc = QJsonDocument::fromJson(f.readAll());
    if (doc.isObject()) {
        m_root = doc.object();
    }
}

void DaemonConfig::reload() {
    loadFromDisk();
    ensureWatch();
    ++m_revision;
    Q_EMIT configChanged();
}

void DaemonConfig::scheduleSave() {
    m_saveTimer.start();
}

void DaemonConfig::saveNow() {
    m_saveTimer.stop();
    QDir().mkpath(QFileInfo(m_path).absolutePath());
    m_ignoreNextWatch = true;
    QSaveFile f(m_path);
    if (f.open(QIODevice::WriteOnly)) {
        const QJsonDocument doc(m_root);
        f.write(doc.toJson(QJsonDocument::Indented));
        f.commit();
    }
    ensureWatch();
}
