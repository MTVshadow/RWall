import QtQuick
import org.rwall 1.0

Item {
    id: root

    property string outputName: "default"
    property var cfg: ({})

    function reloadCfg() {
        root.cfg = daemonConfig.configForOutput(root.outputName)
    }

    function cfgBool(key, defVal) {
        const v = root.cfg[key]
        return v !== undefined && v !== null ? !!v : defVal
    }

    function cfgNum(key, defVal) {
        const v = root.cfg[key]
        return v !== undefined && v !== null ? Number(v) : defVal
    }

    function cfgStr(key, defVal) {
        const v = root.cfg[key]
        return v !== undefined && v !== null ? String(v) : defVal
    }

    Component.onCompleted: {
        reloadCfg()
        // Apply any outputs WmWatcher already detected as occluded before this surface finished loading
        const occluded = wmWatcher.occludedOutputs()
        for (let i = 0; i < occluded.length; ++i) {
            engineView.setPaused(true, "fullscreen:" + occluded[i])
        }
    }

    Connections {
        target: daemonConfig
        function onConfigChanged() {
            root.reloadCfg()
        }
    }

    readonly property string configuredWeatherMode: {
        const m = root.cfgStr("WeatherEffectMode", "off")
        if (m === "off" && root.cfgBool("WeatherAutoRain", false)) return "auto"
        return m
    }

    readonly property string activeWeatherEffect: {
        if (root.configuredWeatherMode === "off") return "none"
        if (root.configuredWeatherMode === "auto") {
            return weatherWatcher.valid ? weatherWatcher.autoWeatherEffect : "none"
        }
        return root.configuredWeatherMode
    }

    readonly property bool audioActiveForWidgets: root.cfgBool("AudioReactive", false)
    readonly property double clockKickValue: (audioActiveForWidgets && root.cfgBool("ClockAudioReact", false))
        ? Math.min(1.6, engineView.audioKick * root.cfgNum("ClockAudioStrength", 1.0))
        : 0.0
    readonly property double sysMonKickValue: (audioActiveForWidgets && root.cfgBool("SysMonAudioReact", false))
        ? Math.min(1.6, engineView.audioKick * root.cfgNum("SysMonAudioStrength", 1.0))
        : 0.0
    readonly property double weatherKickValue: (audioActiveForWidgets && root.cfgBool("WeatherAudioReact", false))
        ? Math.min(1.6, engineView.audioKick * root.cfgNum("WeatherAudioStrength", 1.0))
        : 0.0
    readonly property double netKickValue: (audioActiveForWidgets && root.cfgBool("NetAudioReact", false))
        ? Math.min(1.6, engineView.audioKick * root.cfgNum("NetAudioStrength", 1.0))
        : 0.0
    readonly property double devKickValue: (audioActiveForWidgets && root.cfgBool("DevAudioReact", false))
        ? Math.min(1.6, engineView.audioKick * root.cfgNum("DevAudioStrength", 1.0))
        : 0.0

    RWallWeather {
        id: weatherWatcher
        active: root.cfgBool("WeatherEnabled", false)
                || root.configuredWeatherMode === "auto"
                || root.cfgBool("WeatherAutoRain", false)
                || root.cfgBool("WeatherNightDim", false)
        city: root.cfgStr("WeatherCity", "Kyiv")
    }

    RWallItem {
        id: engineView
        anchors.fill: parent
        isPreview: false
        outputName: root.outputName
        gameModeEnabled: root.cfgBool("GameModeAutoPause", true)
        pauseOnLockScreen: root.cfgBool("PauseOnLockScreen", true)
        pauseOnBattery: root.cfgBool("PauseOnBattery", false)
        transition: root.cfgStr("Transition", "fade")
        transitionDuration: root.cfgNum("TransitionDuration", 0.7)
        transitionAngle: root.cfgNum("TransitionAngle", 30.0)
        fillMode: root.cfgStr("FillMode", "cover")
        flipHorizontal: root.cfgBool("FlipHorizontal", false)
        flipVertical: root.cfgBool("FlipVertical", false)
        mediaRotation: Math.round(root.cfgNum("Rotation", 0))
        playbackSpeed: root.cfgNum("PlaybackSpeed", 1.0)
        effectsMask: Math.round(root.cfgNum("EffectsMask", 0))
        effectIntensity: root.cfgNum("EffectIntensity", 0.75)
        effectParamsJson: root.cfgStr("EffectParamsJson", "{}")
        overlaySource: root.cfgStr("OverlaySource", "")
        overlayBlend: root.cfgStr("OverlayBlend", "screen")
        overlayOpacity: root.cfgNum("OverlayOpacity", 0.85)
        audioReactive: root.cfgBool("AudioReactive", false)
        audioSensitivity: root.cfgNum("AudioSensitivity", 1.0)
        audioAlsaMode: root.cfgBool("AudioAlsaMode", false)
        audioAlsaDevice: root.cfgStr("AudioAlsaDevice", "")
        fxAudioMask: Math.round(root.cfgNum("FxAudioMask", 81919))
        fxAudioStrength: root.cfgNum("FxAudioStrength", 0.85)
        eqOpacity: root.cfgNum("EqOpacity", 0.85)
        circleOpacity: root.cfgNum("CircleOpacity", 0.90)
        vizApplyEffects: root.cfgBool("VizApplyEffects", false)
        vizColorMode: root.cfgStr("VizColorMode", "white")
        vizCustomColor: root.cfgStr("VizCustomColor", "#59D9FF")
        circleX: root.cfgNum("CircleX", 0.5)
        circleY: root.cfgNum("CircleY", 0.5)
        circleScale: root.cfgNum("CircleScale", 1.0)
        eqScale: root.cfgNum("EqScale", 1.0)
        circleStyle: root.cfgStr("CircleStyle", "wave")
        eqStyle: root.cfgStr("EqStyle", "bars")
        eqOffsetY: root.cfgNum("EqOffsetY", 0.0)
        eqMirror: root.cfgBool("EqMirror", false)
        eqColorMode: root.cfgStr("EqColorMode", "white")
        eqCustomColor: root.cfgStr("EqCustomColor", "#59D9FF")
        circleAmp: root.cfgNum("CircleAmp", 1.0)
        circleRotSpeed: root.cfgNum("CircleRotSpeed", 0.0)
        circleThickness: root.cfgNum("CircleThickness", 1.0)
        circleGlow: root.cfgNum("CircleGlow", 1.0)
        eqDensity: root.cfgNum("EqDensity", 1.0)
        eqBarWidth: root.cfgNum("EqBarWidth", 1.0)
        eqGlow: root.cfgNum("EqGlow", 1.0)
        eqShowPeaks: root.cfgBool("EqShowPeaks", true)
        circleSides: Math.round(root.cfgNum("CircleSides", 6))
        circleMorph: root.cfgNum("CircleMorph", 0.0)
        circleAspect: root.cfgNum("CircleAspect", 1.0)
        circleAngle: root.cfgNum("CircleAngle", 0.0)
        eqShapeMode: Math.round(root.cfgNum("EqShapeMode", 0))
        eqCurve: root.cfgNum("EqCurve", 0.0)
        eqTilt: root.cfgNum("EqTilt", 0.0)
        eqWidth: root.cfgNum("EqWidth", 1.0)
        eqOffsetX: root.cfgNum("EqOffsetX", 0.0)
        mprisArtColor: root.cfgBool("MprisArtColor", false)
        paletteSyncPlasma: false
        customShader: root.cfgStr("CustomShader", "")
        customShaderParamsJson: root.cfgStr("CustomShaderParamsJson", "")
        hwAccel: root.cfgBool("HwAccel", true)
        fpsLimit: Math.round(root.cfgNum("FpsLimit", 0))
        antiAliasing: Math.round(root.cfgNum("AntiAliasing", 0))
        postProcessing: Math.round(root.cfgNum("PostProcessing", 0))
        lightingMode: Math.round(root.cfgNum("LightingMode", 0))
        reflectionMode: Math.round(root.cfgNum("ReflectionMode", 0))
        graphicsStrength: root.cfgNum("GraphicsStrength", 0.75)
        blurMode: Math.round(root.cfgNum("BlurMode", 0))
        blurStrength: root.cfgNum("BlurStrength", 0.65)
        blurRadius: root.cfgNum("BlurRadius", 1.0)
        vignetteEnabled: root.cfgBool("VignetteEnabled", false)
        vignetteMode: Math.round(root.cfgNum("VignetteMode", 0))
        vignetteStrength: root.cfgNum("VignetteStrength", 0.55)
        vignetteRadius: root.cfgNum("VignetteRadius", 0.62)
        vignetteSoftness: root.cfgNum("VignetteSoftness", 0.45)
        vignetteColor: root.cfgStr("VignetteColor", "#000000")
        weatherEffect: root.activeWeatherEffect
        weatherIntensity: root.cfgNum("WeatherEffectIntensity", 0.55)
        weatherOpacity: root.cfgNum("WeatherEffectOpacity", 0.80)
        weatherWind: weatherWatcher.valid ? weatherWatcher.windKmh : 14.0
        weatherIsDay: weatherWatcher.valid
            ? weatherWatcher.isDay
            : ((new Date()).getHours() >= 6 && (new Date()).getHours() < 20)
        weatherEffectsMask: (root.cfgBool("WeatherAutoRain", false)
            && (root.activeWeatherEffect === "rain" || root.activeWeatherEffect === "storm")) ? 1024 : 0
        nightDim: (root.cfgBool("WeatherNightDim", false)
            && weatherWatcher.valid
            && !weatherWatcher.isDay) ? 0.30 : 0.0
        mouseParallax: root.cfgNum("MouseParallax", 0.0)
        playlistDir: root.cfgStr("PlaylistDir", "")
        playlistInterval: Math.round(root.cfgNum("PlaylistInterval", 600))
        playlistShuffle: root.cfgBool("PlaylistShuffle", false)
        source: root.cfgStr("Image", "")

        onAccentColorChanged: {
            if (root.cfgBool("PaletteSyncPlasma", false)) {
                wmWatcher.syncCompositorAccent(engineView.accentColor, engineView.accentColor2)
            }
        }
    }

    // WmWatcher pause policies (PauseOnFullscreen / PauseOnMaximized) are synced centrally
    // from DaemonConfig in C++ to avoid multi-monitor Binding conflicts.
    Connections {
        target: wmWatcher
        function onFullscreenPauseChanged(reason, paused) {
            engineView.setPaused(paused, reason)
        }
    }

    // Reused shared overlays from the Plasma plugin UI directory (zero code duplication!)
    Loader {
        anchors.fill: parent
        active: root.cfgBool("ShowMprisArt", false) || root.cfgBool("ShowMprisTrack", false) || root.cfgBool("MprisArtColor", false)
        source: rwallUiUrl + "/MprisCircleOverlay.qml"
        onLoaded: {
            item.engineView = engineView
            item.showArt = Qt.binding(() => root.cfgBool("ShowMprisArt", false))
            item.showTrackText = Qt.binding(() => root.cfgBool("ShowMprisTrack", false))
            item.vinylSpin = Qt.binding(() => root.cfgBool("MprisVinylSpin", false))
            item.extractArtPalette = Qt.binding(() => root.cfgBool("MprisArtColor", false))
            item.playing = Qt.binding(() => engineView.mprisPlaying)
            item.paused = Qt.binding(() => engineView.paused)
            item.title = Qt.binding(() => engineView.mprisTitle)
            item.artist = Qt.binding(() => engineView.mprisArtist)
            item.artUrl = Qt.binding(() => engineView.mprisArtUrl)
            item.circleX = Qt.binding(() => engineView.circleX)
            item.circleY = Qt.binding(() => engineView.circleY)
            item.circleScale = Qt.binding(() => engineView.circleScale)
            item.circleOpacity = Qt.binding(() => engineView.circleOpacity)
            item.audioBass = Qt.binding(() => engineView.audioBass)
            item.audioKick = Qt.binding(() => engineView.audioKick)
            item.mouseX = Qt.binding(() => engineView.mouseX)
            item.mouseY = Qt.binding(() => engineView.mouseY)
            item.mouseParallax = Qt.binding(() => engineView.mouseParallax)
            item.fxAudioStrength = Qt.binding(() => engineView.fxAudioStrength)
            item.crtActive = Qt.binding(() => (engineView.effectsMask & 16) !== 0)
            item.crtIntensity = Qt.binding(() => engineView.effectIntensity)
            item.crtBulge = Qt.binding(() => engineView.crtBulge)
            item.vizApplyEffects = Qt.binding(() => engineView.vizApplyEffects)
            item.accentColor = Qt.binding(() => engineView.accentColor)
        }
    }

    Loader {
        anchors.fill: parent
        active: root.cfgBool("ClockEnabled", false)
        source: rwallUiUrl + "/ClockOverlay.qml"
        onLoaded: {
            item.active = Qt.binding(() => root.cfgBool("ClockEnabled", false))
            item.clockStyle = Qt.binding(() => root.cfgStr("ClockStyle", "minimal"))
            item.clockEffect = Qt.binding(() => root.cfgStr("ClockEffect", "none"))
            item.fontFamily = Qt.binding(() => root.cfgStr("ClockFont", ""))
            item.fontWeight = Qt.binding(() => root.cfgStr("ClockFontWeight", "auto"))
            item.clockPosition = Qt.binding(() => root.cfgStr("ClockPosition", "top-right"))
            item.clockScale = Qt.binding(() => root.cfgNum("ClockScale", 1.0))
            item.clockOpacity = Qt.binding(() => root.cfgNum("ClockOpacity", 0.92))
            item.showSeconds = Qt.binding(() => root.cfgBool("ClockShowSeconds", false))
            item.showDate = Qt.binding(() => root.cfgBool("ClockShowDate", true))
            item.use24Hour = Qt.binding(() => root.cfgBool("Clock24Hour", true))
            item.colorMode = Qt.binding(() => root.cfgStr("ClockColorMode", "white"))
            item.customColor = Qt.binding(() => root.cfgStr("ClockCustomColor", "#FFFFFF"))
            item.offsetX = Qt.binding(() => root.cfgNum("ClockOffsetX", 0.0))
            item.offsetY = Qt.binding(() => root.cfgNum("ClockOffsetY", 0.0))
            item.bgOpacity = Qt.binding(() => root.cfgNum("ClockBgOpacity", -1.0))
            item.bgColor = Qt.binding(() => root.cfgStr("ClockBgColor", "#0D1018"))
            item.cornerRadius = Qt.binding(() => Math.round(root.cfgNum("ClockRadius", -1)))
            item.borderWidth = Qt.binding(() => Math.round(root.cfgNum("ClockBorderWidth", -1)))
            item.letterSpacing = Qt.binding(() => root.cfgNum("ClockLetterSpacing", 0.0))
            item.accentColor = Qt.binding(() => engineView.accentColor)
            item.audioReactEnabled = Qt.binding(() => root.audioActiveForWidgets && root.cfgBool("ClockAudioReact", false))
            item.audioKick = Qt.binding(() => root.clockKickValue)
            item.paused = Qt.binding(() => engineView.paused)
        }
    }

    Loader {
        anchors.fill: parent
        active: root.cfgBool("SysMonEnabled", false)
        source: rwallUiUrl + "/SystemMonitorOverlay.qml"
        onLoaded: {
            item.active = Qt.binding(() => root.cfgBool("SysMonEnabled", false))
            item.widgetStyle = Qt.binding(() => root.cfgStr("SysMonStyle", "glass"))
            item.widgetPosition = Qt.binding(() => root.cfgStr("SysMonPosition", "bottom-left"))
            item.widgetScale = Qt.binding(() => root.cfgNum("SysMonScale", 1.0))
            item.widgetOpacity = Qt.binding(() => root.cfgNum("SysMonOpacity", 0.90))
            item.colorMode = Qt.binding(() => root.cfgStr("SysMonColorMode", "white"))
            item.customColor = Qt.binding(() => root.cfgStr("SysMonCustomColor", "#FFFFFF"))
            item.fontFamily = Qt.binding(() => root.cfgStr("SysMonFont", ""))
            item.offsetX = Qt.binding(() => root.cfgNum("SysMonOffsetX", 0.0))
            item.offsetY = Qt.binding(() => root.cfgNum("SysMonOffsetY", 0.0))
            item.bgOpacity = Qt.binding(() => root.cfgNum("SysMonBgOpacity", -1.0))
            item.bgColor = Qt.binding(() => root.cfgStr("SysMonBgColor", "#0D1018"))
            item.cornerRadius = Qt.binding(() => Math.round(root.cfgNum("SysMonRadius", -1)))
            item.borderWidth = Qt.binding(() => Math.round(root.cfgNum("SysMonBorderWidth", -1)))
            item.accentColor = Qt.binding(() => engineView.accentColor)
            item.showCpu = Qt.binding(() => root.cfgBool("SysMonShowCpu", true))
            item.showRam = Qt.binding(() => root.cfgBool("SysMonShowRam", true))
            item.showGpu = Qt.binding(() => root.cfgBool("SysMonShowGpu", true))
            item.showVram = Qt.binding(() => root.cfgBool("SysMonShowVram", true))
            item.showTemp = Qt.binding(() => root.cfgBool("SysMonShowTemp", true))
            item.showDisks = Qt.binding(() => root.cfgBool("SysMonShowDisks", true))
            item.diskPaths = Qt.binding(() => root.cfgStr("SysMonDiskPaths", ""))
            item.showBars = Qt.binding(() => root.cfgBool("SysMonShowBars", true))
            item.updateIntervalMs = Qt.binding(() => Math.round(root.cfgNum("SysMonIntervalMs", 2000)))
            item.audioReactEnabled = Qt.binding(() => root.audioActiveForWidgets && root.cfgBool("SysMonAudioReact", false))
            item.audioKick = Qt.binding(() => root.sysMonKickValue)
            item.paused = Qt.binding(() => engineView.paused)
        }
    }

    Loader {
        anchors.fill: parent
        active: root.cfgBool("WeatherEnabled", false)
        source: rwallUiUrl + "/WeatherOverlay.qml"
        onLoaded: {
            item.active = Qt.binding(() => root.cfgBool("WeatherEnabled", false))
            item.weather = weatherWatcher
            item.widgetStyle = Qt.binding(() => root.cfgStr("WeatherStyle", "glass"))
            item.widgetPosition = Qt.binding(() => root.cfgStr("WeatherPosition", "top-left"))
            item.widgetScale = Qt.binding(() => root.cfgNum("WeatherScale", 1.0))
            item.widgetOpacity = Qt.binding(() => root.cfgNum("WeatherOpacity", 0.90))
            item.colorMode = Qt.binding(() => root.cfgStr("WeatherColorMode", "white"))
            item.customColor = Qt.binding(() => root.cfgStr("WeatherCustomColor", "#FFFFFF"))
            item.fontFamily = Qt.binding(() => root.cfgStr("WeatherFont", ""))
            item.offsetX = Qt.binding(() => root.cfgNum("WeatherOffsetX", 0.0))
            item.offsetY = Qt.binding(() => root.cfgNum("WeatherOffsetY", 0.0))
            item.bgOpacity = Qt.binding(() => root.cfgNum("WeatherBgOpacity", -1.0))
            item.bgColor = Qt.binding(() => root.cfgStr("WeatherBgColor", "#0D1018"))
            item.cornerRadius = Qt.binding(() => Math.round(root.cfgNum("WeatherRadius", -1)))
            item.borderWidth = Qt.binding(() => Math.round(root.cfgNum("WeatherBorderWidth", -1)))
            item.useFahrenheit = Qt.binding(() => root.cfgBool("WeatherUseFahrenheit", false))
            item.showCity = Qt.binding(() => root.cfgBool("WeatherShowCity", true))
            item.showCondition = Qt.binding(() => root.cfgBool("WeatherShowCondition", true))
            item.showWind = Qt.binding(() => root.cfgBool("WeatherShowWind", true))
            item.showHumidity = Qt.binding(() => root.cfgBool("WeatherShowHumidity", true))
            item.accentColor = Qt.binding(() => engineView.accentColor)
            item.audioReactEnabled = Qt.binding(() => root.audioActiveForWidgets && root.cfgBool("WeatherAudioReact", false))
            item.audioKick = Qt.binding(() => root.weatherKickValue)
            item.paused = Qt.binding(() => engineView.paused)
        }
    }

    Loader {
        anchors.fill: parent
        active: root.cfgBool("NetEnabled", false)
        source: rwallUiUrl + "/NetworkOverlay.qml"
        onLoaded: {
            item.active = Qt.binding(() => root.cfgBool("NetEnabled", false))
            item.widgetStyle = Qt.binding(() => root.cfgStr("NetStyle", "glass"))
            item.widgetPosition = Qt.binding(() => root.cfgStr("NetPosition", "bottom-right"))
            item.widgetScale = Qt.binding(() => root.cfgNum("NetScale", 1.0))
            item.widgetOpacity = Qt.binding(() => root.cfgNum("NetOpacity", 0.90))
            item.colorMode = Qt.binding(() => root.cfgStr("NetColorMode", "white"))
            item.customColor = Qt.binding(() => root.cfgStr("NetCustomColor", "#FFFFFF"))
            item.fontFamily = Qt.binding(() => root.cfgStr("NetFont", ""))
            item.offsetX = Qt.binding(() => root.cfgNum("NetOffsetX", 0.0))
            item.offsetY = Qt.binding(() => root.cfgNum("NetOffsetY", 0.0))
            item.bgOpacity = Qt.binding(() => root.cfgNum("NetBgOpacity", -1.0))
            item.bgColor = Qt.binding(() => root.cfgStr("NetBgColor", "#0D1018"))
            item.cornerRadius = Qt.binding(() => Math.round(root.cfgNum("NetRadius", -1)))
            item.borderWidth = Qt.binding(() => Math.round(root.cfgNum("NetBorderWidth", -1)))
            item.interfaceName = Qt.binding(() => root.cfgStr("NetInterface", ""))
            item.showGraph = Qt.binding(() => root.cfgBool("NetShowGraph", true))
            item.showInterface = Qt.binding(() => root.cfgBool("NetShowInterface", true))
            item.showTotal = Qt.binding(() => root.cfgBool("NetShowTotal", false))
            item.updateIntervalMs = Qt.binding(() => Math.round(root.cfgNum("NetIntervalMs", 1000)))
            item.accentColor = Qt.binding(() => engineView.accentColor)
            item.audioReactEnabled = Qt.binding(() => root.audioActiveForWidgets && root.cfgBool("NetAudioReact", false))
            item.audioKick = Qt.binding(() => root.netKickValue)
            item.paused = Qt.binding(() => engineView.paused)
        }
    }

    Loader {
        anchors.fill: parent
        active: root.cfgBool("DevEnabled", false)
        source: rwallUiUrl + "/DevicesOverlay.qml"
        onLoaded: {
            item.active = Qt.binding(() => root.cfgBool("DevEnabled", false))
            item.widgetStyle = Qt.binding(() => root.cfgStr("DevStyle", "glass"))
            item.widgetPosition = Qt.binding(() => root.cfgStr("DevPosition", "top-center"))
            item.widgetScale = Qt.binding(() => root.cfgNum("DevScale", 1.0))
            item.widgetOpacity = Qt.binding(() => root.cfgNum("DevOpacity", 0.90))
            item.colorMode = Qt.binding(() => root.cfgStr("DevColorMode", "white"))
            item.customColor = Qt.binding(() => root.cfgStr("DevCustomColor", "#FFFFFF"))
            item.fontFamily = Qt.binding(() => root.cfgStr("DevFont", ""))
            item.offsetX = Qt.binding(() => root.cfgNum("DevOffsetX", 0.0))
            item.offsetY = Qt.binding(() => root.cfgNum("DevOffsetY", 0.0))
            item.bgOpacity = Qt.binding(() => root.cfgNum("DevBgOpacity", -1.0))
            item.bgColor = Qt.binding(() => root.cfgStr("DevBgColor", "#0D1018"))
            item.cornerRadius = Qt.binding(() => Math.round(root.cfgNum("DevRadius", -1)))
            item.borderWidth = Qt.binding(() => Math.round(root.cfgNum("DevBorderWidth", -1)))
            item.showBars = Qt.binding(() => root.cfgBool("DevShowBars", true))
            item.showTimeLeft = Qt.binding(() => root.cfgBool("DevShowTimeLeft", true))
            item.showWhenEmpty = Qt.binding(() => root.cfgBool("DevShowWhenEmpty", false))
            item.accentColor = Qt.binding(() => engineView.accentColor)
            item.audioReactEnabled = Qt.binding(() => root.audioActiveForWidgets && root.cfgBool("DevAudioReact", false))
            item.audioKick = Qt.binding(() => root.devKickValue)
            item.paused = Qt.binding(() => engineView.paused)
        }
    }

    // Shared reactive API object exposed to user QML/JS widgets (~/.config/rwall/widgets/*.qml)
    QtObject {
        id: rwallScriptApi
        readonly property double audioBass: engineView.audioBass
        readonly property double audioKick: engineView.audioKick
        readonly property var audioBands: engineView.audioBands
        readonly property color accentColor: engineView.accentColor
        readonly property color accentColor2: engineView.accentColor2
        readonly property double mouseX: engineView.mouseX
        readonly property double mouseY: engineView.mouseY
        readonly property bool mprisPlaying: engineView.mprisPlaying
        readonly property string mprisTitle: engineView.mprisTitle
        readonly property string mprisArtist: engineView.mprisArtist
        readonly property string mprisArtUrl: engineView.mprisArtUrl
        readonly property var weather: weatherWatcher
        readonly property string outputName: engineView.outputName
        readonly property bool paused: engineView.paused
        readonly property real width: root.width
        readonly property real height: root.height
    }

    Loader {
        anchors.fill: parent
        active: root.cfgBool("CustomWidgetsEnabled", false)
        source: rwallUiUrl + "/UserWidgetsOverlay.qml"
        onLoaded: {
            item.active = Qt.binding(() => root.cfgBool("CustomWidgetsEnabled", false))
            item.widgetPathsJson = Qt.binding(() => root.cfgStr("CustomWidgetsJson", "[]"))
            item.rwallApi = rwallScriptApi
        }
    }

    // Background Ambient / Atmosphere Audio Track (rain, forest, fireplace, etc.)
    RWallAmbientPlayer {
        id: ambientPlayer
        readonly property string mediaBehavior: root.cfgStr("AmbientMediaBehavior", "duck")
        readonly property bool pauseWithWallpaper: root.cfgBool("AmbientPauseOnWallpaperPause", true)
        active: root.cfgBool("AmbientEnabled", false)
        source: root.cfgStr("AmbientSource", "")
        volume: root.cfgNum("AmbientVolume", 0.35)
        loop: true
        paused: (pauseWithWallpaper && engineView.paused)
                || (mediaBehavior === "pause" && engineView.mprisPlaying)
        ducked: (mediaBehavior === "duck" && engineView.mprisPlaying)
    }
}
