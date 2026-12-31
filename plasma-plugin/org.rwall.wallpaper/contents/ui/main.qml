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
        mprisArtColor: !root.isLockScreen && (root.configuration.MprisArtColor === true)
        paletteSyncPlasma: !root.isLockScreen && (root.configuration.PaletteSyncPlasma !== undefined
            ? root.configuration.PaletteSyncPlasma
            : false)
        customShader: root.configuration.CustomShader || ""
        hwAccel: root.configuration.HwAccel !== undefined ? root.configuration.HwAccel : true
        fpsLimit: root.configuration.FpsLimit !== undefined ? root.configuration.FpsLimit : 0
        antiAliasing: root.configuration.AntiAliasing !== undefined ? root.configuration.AntiAliasing : 0
        postProcessing: root.configuration.PostProcessing !== undefined ? root.configuration.PostProcessing : 0
        lightingMode: root.configuration.LightingMode !== undefined ? root.configuration.LightingMode : 0
        reflectionMode: root.configuration.ReflectionMode !== undefined ? root.configuration.ReflectionMode : 0
        graphicsStrength: root.configuration.GraphicsStrength !== undefined ? root.configuration.GraphicsStrength : 0.75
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
        accentColor: engineView.accentColor
        showGpu: root.configuration.SysMonShowGpu !== undefined ? root.configuration.SysMonShowGpu : true
        showTemp: root.configuration.SysMonShowTemp !== undefined ? root.configuration.SysMonShowTemp : true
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
        accentColor: engineView.accentColor
        audioReactEnabled: root.audioActiveForWidgets && root.configuration.WeatherAudioReact === true
        audioKick: root.weatherKickValue
        paused: engineView.paused
    }
}
