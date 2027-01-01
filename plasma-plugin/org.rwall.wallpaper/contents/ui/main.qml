import QtQuick
import QtQuick.Window
import org.kde.plasma.plasmoid
import "./org/rwall"

WallpaperItem {
    id: root

    readonly property bool isLockScreen: Qt.application.name.toLowerCase().indexOf("kscreenlocker") !== -1
    readonly property bool isPreviewSurface: !isLockScreen && (root.width > 0 && root.height > 0 && (root.width < 480 || root.height < 360))
    readonly property bool pauseOnFullscreen: root.configuration.PauseOnFullscreen !== undefined
        ? root.configuration.PauseOnFullscreen
        : true
    readonly property bool pauseOnMaximized: root.configuration.PauseOnMaximized !== undefined
        ? root.configuration.PauseOnMaximized
        : false
    readonly property string configuredWeatherMode: {
        const m = root.configuration.WeatherEffectMode || "off"
        if (m === "off" && root.configuration.WeatherAutoRain === true) return "auto"
        return m
    }
    readonly property string activeWeatherEffect: {
        if (root.isLockScreen || root.configuredWeatherMode === "off") return "none"
        if (root.configuredWeatherMode === "auto") {
            return weatherWatcher.valid ? weatherWatcher.autoWeatherEffect : "none"
        }
        return root.configuredWeatherMode
    }

    readonly property bool audioActiveForWidgets: !root.isLockScreen && (root.configuration.AudioReactive === true)
    readonly property double clockKickValue: (audioActiveForWidgets && root.configuration.ClockAudioReact === true)
        ? Math.min(1.6, engineView.audioKick * (root.configuration.ClockAudioStrength !== undefined ? root.configuration.ClockAudioStrength : 1.0))
        : 0.0
    readonly property double sysMonKickValue: (audioActiveForWidgets && root.configuration.SysMonAudioReact === true)
        ? Math.min(1.6, engineView.audioKick * (root.configuration.SysMonAudioStrength !== undefined ? root.configuration.SysMonAudioStrength : 1.0))
        : 0.0
    readonly property double weatherKickValue: (audioActiveForWidgets && root.configuration.WeatherAudioReact === true)
        ? Math.min(1.6, engineView.audioKick * (root.configuration.WeatherAudioStrength !== undefined ? root.configuration.WeatherAudioStrength : 1.0))
        : 0.0
    readonly property double netKickValue: (audioActiveForWidgets && root.configuration.NetAudioReact === true)
        ? Math.min(1.6, engineView.audioKick * (root.configuration.NetAudioStrength !== undefined ? root.configuration.NetAudioStrength : 1.0))
        : 0.0
    readonly property double devKickValue: (audioActiveForWidgets && root.configuration.DevAudioReact === true)
        ? Math.min(1.6, engineView.audioKick * (root.configuration.DevAudioStrength !== undefined ? root.configuration.DevAudioStrength : 1.0))
        : 0.0

    RWallWeather {
        id: weatherWatcher
        active: !root.isLockScreen
                && !root.isPreviewSurface
                && (root.configuration.WeatherEnabled === true
                    || root.configuredWeatherMode === "auto"
                    || root.configuration.WeatherAutoRain === true
                    || root.configuration.WeatherNightDim === true)
        city: root.configuration.WeatherCity || "Kyiv"
    }

    // Loaded lazily only on real desktop surfaces (never on Lock Screen or tiny Settings thumbnails).
    Loader {
        id: windowPauseLoader
        active: !root.isLockScreen
                && !root.isPreviewSurface
                && root.width >= 200
                && root.height >= 200
                && (root.pauseOnFullscreen || root.pauseOnMaximized)
        source: "WindowPauseMonitor.qml"
        onLoaded: {
            if (item) {
                item.engineView = engineView
                item.pauseOnFullscreen = Qt.binding(() => root.pauseOnFullscreen)
                item.pauseOnMaximized = Qt.binding(() => root.pauseOnMaximized)
                item.updatePauseState()
            }
        }
    }

    RWallItem {
        id: engineView
        anchors.fill: parent
        isPreview: root.isPreviewSurface
        outputName: Screen.name || "default"
        gameModeEnabled: !root.isLockScreen && (root.configuration.GameModeAutoPause !== undefined
            ? root.configuration.GameModeAutoPause
            : true)
        pauseOnLockScreen: !root.isLockScreen && (root.configuration.PauseOnLockScreen !== undefined
            ? root.configuration.PauseOnLockScreen
            : true)
        pauseOnBattery: !root.isLockScreen && (root.configuration.PauseOnBattery !== undefined
            ? root.configuration.PauseOnBattery
            : false)
        transition: root.configuration.Transition || "fade"
        transitionDuration: root.configuration.TransitionDuration !== undefined
            ? root.configuration.TransitionDuration
            : 0.7
        transitionAngle: root.configuration.TransitionAngle !== undefined
            ? root.configuration.TransitionAngle
            : 30.0
        fillMode: root.configuration.FillMode || "cover"
        flipHorizontal: root.configuration.FlipHorizontal === true
        flipVertical: root.configuration.FlipVertical === true
        mediaRotation: root.configuration.Rotation !== undefined
            ? root.configuration.Rotation
            : 0
        playbackSpeed: root.configuration.PlaybackSpeed !== undefined
            ? root.configuration.PlaybackSpeed
            : 1.0
        effectsMask: root.configuration.EffectsMask !== undefined
            ? root.configuration.EffectsMask
            : 0
        effectIntensity: root.configuration.EffectIntensity !== undefined
            ? root.configuration.EffectIntensity
            : 0.75
        effectParamsJson: root.configuration.EffectParamsJson || "{}"
        overlaySource: root.configuration.OverlaySource || ""
        overlayBlend: root.configuration.OverlayBlend || "screen"
        overlayOpacity: root.configuration.OverlayOpacity !== undefined
            ? root.configuration.OverlayOpacity
            : 0.85
        audioReactive: !root.isLockScreen && (root.configuration.AudioReactive !== undefined
            ? root.configuration.AudioReactive
            : false)
        audioSensitivity: root.configuration.AudioSensitivity !== undefined
            ? root.configuration.AudioSensitivity
            : 1.0
        audioAlsaMode: root.configuration.AudioAlsaMode === true
        audioAlsaDevice: root.configuration.AudioAlsaDevice || ""
        fxAudioMask: root.configuration.FxAudioMask !== undefined
            ? root.configuration.FxAudioMask
            : 81919
        fxAudioStrength: root.configuration.FxAudioStrength !== undefined
            ? root.configuration.FxAudioStrength
            : 0.85
        eqOpacity: root.configuration.EqOpacity !== undefined
            ? root.configuration.EqOpacity
            : 0.85
        circleOpacity: root.configuration.CircleOpacity !== undefined
            ? root.configuration.CircleOpacity
            : 0.90
        vizApplyEffects: root.configuration.VizApplyEffects !== undefined
            ? root.configuration.VizApplyEffects
            : false
        vizColorMode: root.configuration.VizColorMode || "white"
        vizCustomColor: root.configuration.VizCustomColor || "#59D9FF"
        circleX: root.configuration.CircleX !== undefined ? root.configuration.CircleX : 0.5
        circleY: root.configuration.CircleY !== undefined ? root.configuration.CircleY : 0.5
        circleScale: root.configuration.CircleScale !== undefined ? root.configuration.CircleScale : 1.0
        eqScale: root.configuration.EqScale !== undefined ? root.configuration.EqScale : 1.0
        circleStyle: root.configuration.CircleStyle || "wave"
        eqStyle: root.configuration.EqStyle || "bars"
        eqOffsetY: root.configuration.EqOffsetY !== undefined ? root.configuration.EqOffsetY : 0.0
        eqMirror: root.configuration.EqMirror === true
        eqColorMode: root.configuration.EqColorMode || "white"
        eqCustomColor: root.configuration.EqCustomColor || "#59D9FF"
        circleAmp: root.configuration.CircleAmp !== undefined ? root.configuration.CircleAmp : 1.0
        circleRotSpeed: root.configuration.CircleRotSpeed !== undefined ? root.configuration.CircleRotSpeed : 0.0
        circleThickness: root.configuration.CircleThickness !== undefined ? root.configuration.CircleThickness : 1.0
        circleGlow: root.configuration.CircleGlow !== undefined ? root.configuration.CircleGlow : 1.0
        eqDensity: root.configuration.EqDensity !== undefined ? root.configuration.EqDensity : 1.0
        eqBarWidth: root.configuration.EqBarWidth !== undefined ? root.configuration.EqBarWidth : 1.0
        eqGlow: root.configuration.EqGlow !== undefined ? root.configuration.EqGlow : 1.0
        eqShowPeaks: root.configuration.EqShowPeaks !== undefined ? root.configuration.EqShowPeaks : true
        circleSides: root.configuration.CircleSides !== undefined ? root.configuration.CircleSides : 6
        circleMorph: root.configuration.CircleMorph !== undefined ? root.configuration.CircleMorph : 0.0
        circleAspect: root.configuration.CircleAspect !== undefined ? root.configuration.CircleAspect : 1.0
        circleAngle: root.configuration.CircleAngle !== undefined ? root.configuration.CircleAngle : 0.0
        eqShapeMode: root.configuration.EqShapeMode !== undefined ? root.configuration.EqShapeMode : 0
        eqCurve: root.configuration.EqCurve !== undefined ? root.configuration.EqCurve : 0.0
        eqTilt: root.configuration.EqTilt !== undefined ? root.configuration.EqTilt : 0.0
        eqWidth: root.configuration.EqWidth !== undefined ? root.configuration.EqWidth : 1.0
        eqOffsetX: root.configuration.EqOffsetX !== undefined ? root.configuration.EqOffsetX : 0.0
        mprisArtColor: !root.isLockScreen && (root.configuration.MprisArtColor === true)
        paletteSyncPlasma: !root.isLockScreen && (root.configuration.PaletteSyncPlasma !== undefined
            ? root.configuration.PaletteSyncPlasma
            : false)
        customShader: root.configuration.CustomShader || ""
        customShaderParamsJson: root.configuration.CustomShaderParamsJson || ""
        hwAccel: root.configuration.HwAccel !== undefined ? root.configuration.HwAccel : true
        fpsLimit: root.configuration.FpsLimit !== undefined ? root.configuration.FpsLimit : 0
        antiAliasing: root.configuration.AntiAliasing !== undefined ? root.configuration.AntiAliasing : 0
        postProcessing: root.configuration.PostProcessing !== undefined ? root.configuration.PostProcessing : 0
        lightingMode: root.configuration.LightingMode !== undefined ? root.configuration.LightingMode : 0
        reflectionMode: root.configuration.ReflectionMode !== undefined ? root.configuration.ReflectionMode : 0
        graphicsStrength: root.configuration.GraphicsStrength !== undefined ? root.configuration.GraphicsStrength : 0.75
        blurMode: root.configuration.BlurMode !== undefined ? root.configuration.BlurMode : 0
        blurStrength: root.configuration.BlurStrength !== undefined ? root.configuration.BlurStrength : 0.65
        blurRadius: root.configuration.BlurRadius !== undefined ? root.configuration.BlurRadius : 1.0
        vignetteEnabled: root.configuration.VignetteEnabled === true
        vignetteMode: root.configuration.VignetteMode !== undefined ? root.configuration.VignetteMode : 0
        vignetteStrength: root.configuration.VignetteStrength !== undefined ? root.configuration.VignetteStrength : 0.55
        vignetteRadius: root.configuration.VignetteRadius !== undefined ? root.configuration.VignetteRadius : 0.62
        vignetteSoftness: root.configuration.VignetteSoftness !== undefined ? root.configuration.VignetteSoftness : 0.45
        vignetteColor: root.configuration.VignetteColor || "#000000"
        weatherEffect: root.activeWeatherEffect
        weatherIntensity: root.configuration.WeatherEffectIntensity !== undefined
            ? root.configuration.WeatherEffectIntensity
            : 0.55
        weatherOpacity: root.configuration.WeatherEffectOpacity !== undefined
            ? root.configuration.WeatherEffectOpacity
            : 0.80
        weatherWind: weatherWatcher.valid ? weatherWatcher.windKmh : 14.0
        weatherIsDay: weatherWatcher.valid
            ? weatherWatcher.isDay
            : ((new Date()).getHours() >= 6 && (new Date()).getHours() < 20)
        weatherEffectsMask: (!root.isLockScreen
            && root.configuration.WeatherAutoRain === true
            && (root.activeWeatherEffect === "rain" || root.activeWeatherEffect === "storm")) ? 1024 : 0
        nightDim: (!root.isLockScreen
            && root.configuration.WeatherNightDim === true
            && weatherWatcher.valid
            && !weatherWatcher.isDay) ? 0.30 : 0.0
        mouseParallax: root.configuration.MouseParallax !== undefined
            ? root.configuration.MouseParallax
            : 0.0
        playlistDir: root.configuration.PlaylistDir || ""
        playlistInterval: root.configuration.PlaylistInterval !== undefined
            ? root.configuration.PlaylistInterval
            : 600
        playlistShuffle: root.configuration.PlaylistShuffle !== undefined
            ? root.configuration.PlaylistShuffle
            : false
        source: root.configuration.Image || ""
    }

    // Circular MPRIS album cover & track label synced to the pulsing audio circle
    MprisCircleOverlay {
        anchors.fill: parent
        engineView: engineView
        showArt: !root.isLockScreen && (root.configuration.ShowMprisArt === true)
        showTrackText: !root.isLockScreen && (root.configuration.ShowMprisTrack === true)
        vinylSpin: root.configuration.MprisVinylSpin === true
        extractArtPalette: !root.isLockScreen && (root.configuration.MprisArtColor === true)
        playing: engineView.mprisPlaying
        paused: engineView.paused
        title: engineView.mprisTitle
        artist: engineView.mprisArtist
        artUrl: engineView.mprisArtUrl
        circleX: engineView.circleX
        circleY: engineView.circleY
        circleScale: engineView.circleScale
        circleOpacity: engineView.circleOpacity
        audioBass: engineView.audioBass
        audioKick: engineView.audioKick
        mouseX: engineView.mouseX
        mouseY: engineView.mouseY
        mouseParallax: engineView.mouseParallax
        fxAudioStrength: engineView.fxAudioStrength
        crtActive: (engineView.effectsMask & 16) !== 0
        crtIntensity: engineView.effectIntensity
        crtBulge: engineView.crtBulge
        vizApplyEffects: engineView.vizApplyEffects
        accentColor: engineView.accentColor
    }

    // Customizable Clock overlay rendered on top of wallpaper (behind desktop icons)
    ClockOverlay {
        anchors.fill: parent
        active: root.configuration.ClockEnabled === true
        clockStyle: root.configuration.ClockStyle || "minimal"
        clockEffect: root.configuration.ClockEffect || "none"
        fontFamily: root.configuration.ClockFont || ""
        fontWeight: root.configuration.ClockFontWeight || "auto"
        clockPosition: root.configuration.ClockPosition || "top-right"
        clockScale: root.configuration.ClockScale !== undefined ? root.configuration.ClockScale : 1.0
        clockOpacity: root.configuration.ClockOpacity !== undefined ? root.configuration.ClockOpacity : 0.92
        showSeconds: root.configuration.ClockShowSeconds === true
        showDate: root.configuration.ClockShowDate !== undefined ? root.configuration.ClockShowDate : true
        use24Hour: root.configuration.Clock24Hour !== undefined ? root.configuration.Clock24Hour : true
        colorMode: root.configuration.ClockColorMode || "white"
        customColor: root.configuration.ClockCustomColor || "#FFFFFF"
        offsetX: root.configuration.ClockOffsetX !== undefined ? root.configuration.ClockOffsetX : 0.0
        offsetY: root.configuration.ClockOffsetY !== undefined ? root.configuration.ClockOffsetY : 0.0
        bgOpacity: root.configuration.ClockBgOpacity !== undefined ? root.configuration.ClockBgOpacity : -1.0
        bgColor: root.configuration.ClockBgColor || "#0D1018"
        cornerRadius: root.configuration.ClockRadius !== undefined ? root.configuration.ClockRadius : -1
        borderWidth: root.configuration.ClockBorderWidth !== undefined ? root.configuration.ClockBorderWidth : -1
        letterSpacing: root.configuration.ClockLetterSpacing !== undefined ? root.configuration.ClockLetterSpacing : 0.0
        accentColor: engineView.accentColor
        audioReactEnabled: root.audioActiveForWidgets && root.configuration.ClockAudioReact === true
        audioKick: root.clockKickValue
        paused: engineView.paused
    }

    // Lightweight System Monitor overlay (CPU / RAM / GPU / VRAM / Temp)
    SystemMonitorOverlay {
        anchors.fill: parent
        active: !root.isLockScreen && (root.configuration.SysMonEnabled === true)
        widgetStyle: root.configuration.SysMonStyle || "glass"
        widgetPosition: root.configuration.SysMonPosition || "bottom-left"
        widgetScale: root.configuration.SysMonScale !== undefined ? root.configuration.SysMonScale : 1.0
        widgetOpacity: root.configuration.SysMonOpacity !== undefined ? root.configuration.SysMonOpacity : 0.90
        colorMode: root.configuration.SysMonColorMode || "white"
        customColor: root.configuration.SysMonCustomColor || "#FFFFFF"
        fontFamily: root.configuration.SysMonFont || ""
        offsetX: root.configuration.SysMonOffsetX !== undefined ? root.configuration.SysMonOffsetX : 0.0
        offsetY: root.configuration.SysMonOffsetY !== undefined ? root.configuration.SysMonOffsetY : 0.0
        bgOpacity: root.configuration.SysMonBgOpacity !== undefined ? root.configuration.SysMonBgOpacity : -1.0
        bgColor: root.configuration.SysMonBgColor || "#0D1018"
        cornerRadius: root.configuration.SysMonRadius !== undefined ? root.configuration.SysMonRadius : -1
        borderWidth: root.configuration.SysMonBorderWidth !== undefined ? root.configuration.SysMonBorderWidth : -1
        accentColor: engineView.accentColor
        showCpu: root.configuration.SysMonShowCpu !== undefined ? root.configuration.SysMonShowCpu : true
        showRam: root.configuration.SysMonShowRam !== undefined ? root.configuration.SysMonShowRam : true
        showGpu: root.configuration.SysMonShowGpu !== undefined ? root.configuration.SysMonShowGpu : true
        showVram: root.configuration.SysMonShowVram !== undefined ? root.configuration.SysMonShowVram : true
        showTemp: root.configuration.SysMonShowTemp !== undefined ? root.configuration.SysMonShowTemp : true
        showDisks: root.configuration.SysMonShowDisks !== undefined ? root.configuration.SysMonShowDisks : true
        diskPaths: root.configuration.SysMonDiskPaths || ""
        showBars: root.configuration.SysMonShowBars !== undefined ? root.configuration.SysMonShowBars : true
        updateIntervalMs: root.configuration.SysMonIntervalMs !== undefined ? root.configuration.SysMonIntervalMs : 2000
        audioReactEnabled: root.audioActiveForWidgets && root.configuration.SysMonAudioReact === true
        audioKick: root.sysMonKickValue
        paused: engineView.paused
    }

    // Live Open-Meteo Weather overlay (no API key required)
    WeatherOverlay {
        anchors.fill: parent
        active: !root.isLockScreen && (root.configuration.WeatherEnabled === true)
        weather: weatherWatcher
        widgetStyle: root.configuration.WeatherStyle || "glass"
        widgetPosition: root.configuration.WeatherPosition || "top-left"
        widgetScale: root.configuration.WeatherScale !== undefined ? root.configuration.WeatherScale : 1.0
        widgetOpacity: root.configuration.WeatherOpacity !== undefined ? root.configuration.WeatherOpacity : 0.90
        colorMode: root.configuration.WeatherColorMode || "white"
        customColor: root.configuration.WeatherCustomColor || "#FFFFFF"
        fontFamily: root.configuration.WeatherFont || ""
        offsetX: root.configuration.WeatherOffsetX !== undefined ? root.configuration.WeatherOffsetX : 0.0
        offsetY: root.configuration.WeatherOffsetY !== undefined ? root.configuration.WeatherOffsetY : 0.0
        bgOpacity: root.configuration.WeatherBgOpacity !== undefined ? root.configuration.WeatherBgOpacity : -1.0
        bgColor: root.configuration.WeatherBgColor || "#0D1018"
        cornerRadius: root.configuration.WeatherRadius !== undefined ? root.configuration.WeatherRadius : -1
        borderWidth: root.configuration.WeatherBorderWidth !== undefined ? root.configuration.WeatherBorderWidth : -1
        useFahrenheit: root.configuration.WeatherUseFahrenheit === true
        showCity: root.configuration.WeatherShowCity !== undefined ? root.configuration.WeatherShowCity : true
        showCondition: root.configuration.WeatherShowCondition !== undefined ? root.configuration.WeatherShowCondition : true
        showWind: root.configuration.WeatherShowWind !== undefined ? root.configuration.WeatherShowWind : true
        showHumidity: root.configuration.WeatherShowHumidity !== undefined ? root.configuration.WeatherShowHumidity : true
        accentColor: engineView.accentColor
        audioReactEnabled: root.audioActiveForWidgets && root.configuration.WeatherAudioReact === true
        audioKick: root.weatherKickValue
        paused: engineView.paused
    }

    // Live Network Speed & Sparkline Monitor (/proc/net/dev)
    NetworkOverlay {
        anchors.fill: parent
        active: !root.isLockScreen && (root.configuration.NetEnabled === true)
        widgetStyle: root.configuration.NetStyle || "glass"
        widgetPosition: root.configuration.NetPosition || "bottom-right"
        widgetScale: root.configuration.NetScale !== undefined ? root.configuration.NetScale : 1.0
        widgetOpacity: root.configuration.NetOpacity !== undefined ? root.configuration.NetOpacity : 0.90
        colorMode: root.configuration.NetColorMode || "white"
        customColor: root.configuration.NetCustomColor || "#FFFFFF"
        fontFamily: root.configuration.NetFont || ""
        offsetX: root.configuration.NetOffsetX !== undefined ? root.configuration.NetOffsetX : 0.0
        offsetY: root.configuration.NetOffsetY !== undefined ? root.configuration.NetOffsetY : 0.0
        bgOpacity: root.configuration.NetBgOpacity !== undefined ? root.configuration.NetBgOpacity : -1.0
        bgColor: root.configuration.NetBgColor || "#0D1018"
        cornerRadius: root.configuration.NetRadius !== undefined ? root.configuration.NetRadius : -1
        borderWidth: root.configuration.NetBorderWidth !== undefined ? root.configuration.NetBorderWidth : -1
        interfaceName: root.configuration.NetInterface || ""
        showGraph: root.configuration.NetShowGraph !== undefined ? root.configuration.NetShowGraph : true
        showInterface: root.configuration.NetShowInterface !== undefined ? root.configuration.NetShowInterface : true
        showTotal: root.configuration.NetShowTotal === true
        updateIntervalMs: root.configuration.NetIntervalMs !== undefined ? root.configuration.NetIntervalMs : 1000
        accentColor: engineView.accentColor
        audioReactEnabled: root.audioActiveForWidgets && root.configuration.NetAudioReact === true
        audioKick: root.netKickValue
        paused: engineView.paused
    }

    // Battery & Wireless Peripheral Charge Widget (UPower D-Bus)
    DevicesOverlay {
        anchors.fill: parent
        active: !root.isLockScreen && (root.configuration.DevEnabled === true)
        widgetStyle: root.configuration.DevStyle || "glass"
        widgetPosition: root.configuration.DevPosition || "top-center"
        widgetScale: root.configuration.DevScale !== undefined ? root.configuration.DevScale : 1.0
        widgetOpacity: root.configuration.DevOpacity !== undefined ? root.configuration.DevOpacity : 0.90
        colorMode: root.configuration.DevColorMode || "white"
        customColor: root.configuration.DevCustomColor || "#FFFFFF"
        fontFamily: root.configuration.DevFont || ""
        offsetX: root.configuration.DevOffsetX !== undefined ? root.configuration.DevOffsetX : 0.0
        offsetY: root.configuration.DevOffsetY !== undefined ? root.configuration.DevOffsetY : 0.0
        bgOpacity: root.configuration.DevBgOpacity !== undefined ? root.configuration.DevBgOpacity : -1.0
        bgColor: root.configuration.DevBgColor || "#0D1018"
        cornerRadius: root.configuration.DevRadius !== undefined ? root.configuration.DevRadius : -1
        borderWidth: root.configuration.DevBorderWidth !== undefined ? root.configuration.DevBorderWidth : -1
        showBars: root.configuration.DevShowBars !== undefined ? root.configuration.DevShowBars : true
        showTimeLeft: root.configuration.DevShowTimeLeft !== undefined ? root.configuration.DevShowTimeLeft : true
        showWhenEmpty: root.configuration.DevShowWhenEmpty === true
        accentColor: engineView.accentColor
        audioReactEnabled: root.audioActiveForWidgets && root.configuration.DevAudioReact === true
        audioKick: root.devKickValue
        paused: engineView.paused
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

    // Opt-in Custom QML/JS User Widgets
    UserWidgetsOverlay {
        anchors.fill: parent
        active: !root.isLockScreen && !root.isPreviewSurface && (root.configuration.CustomWidgetsEnabled === true)
        widgetPathsJson: root.configuration.CustomWidgetsJson || "[]"
        rwallApi: rwallScriptApi
    }

    // Background Ambient / Atmosphere Audio Track (rain, forest, fireplace, etc.)
    RWallAmbientPlayer {
        id: ambientPlayer
        readonly property string mediaBehavior: root.configuration.AmbientMediaBehavior || "duck"
        readonly property bool pauseWithWallpaper: root.configuration.AmbientPauseOnWallpaperPause !== undefined
            ? root.configuration.AmbientPauseOnWallpaperPause
            : true
        active: !root.isLockScreen && !root.isPreviewSurface && (root.configuration.AmbientEnabled === true)
        source: root.configuration.AmbientSource || ""
        volume: root.configuration.AmbientVolume !== undefined ? root.configuration.AmbientVolume : 0.35
        loop: true
        paused: (pauseWithWallpaper && engineView.paused)
                || (mediaBehavior === "pause" && engineView.mprisPlaying)
        ducked: (mediaBehavior === "duck" && engineView.mprisPlaying)
    }
}
