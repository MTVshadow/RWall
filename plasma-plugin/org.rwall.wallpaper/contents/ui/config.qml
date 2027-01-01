import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Dialogs
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import "./org/rwall"

ColumnLayout {
    id: root
    spacing: Kirigami.Units.smallSpacing

    property var configDialog
    property var wallpaperConfiguration
    property string cfg_Image: ""
    property string cfg_GalleryDir: ""
    property string cfg_PlaylistDir: ""
    property int cfg_PlaylistInterval: 600
    property bool cfg_PlaylistShuffle: false
    property string cfg_Transition: "fade"
    property double cfg_TransitionDuration: 0.7
    property double cfg_TransitionAngle: 30.0
    property string cfg_FillMode: "cover"
    property bool cfg_FlipHorizontal: false
    property bool cfg_FlipVertical: false
    property int cfg_Rotation: 0
    property double cfg_PlaybackSpeed: 1.0
    property int cfg_EffectsMask: 0
    property double cfg_EffectIntensity: 0.75
    property string cfg_EffectParamsJson: "{}"
    property double cfg_CircleAmp: 1.0
    property double cfg_CircleRotSpeed: 0.0
    property double cfg_CircleThickness: 1.0
    property double cfg_CircleGlow: 1.0
    property double cfg_EqDensity: 1.0
    property double cfg_EqBarWidth: 1.0
    property double cfg_EqGlow: 1.0
    property bool cfg_EqShowPeaks: true
    property int cfg_CircleSides: 6
    property double cfg_CircleMorph: 0.0
    property double cfg_CircleAspect: 1.0
    property double cfg_CircleAngle: 0.0
    property int cfg_EqShapeMode: 0
    property double cfg_EqCurve: 0.0
    property double cfg_EqTilt: 0.0
    property double cfg_EqWidth: 1.0
    property double cfg_EqOffsetX: 0.0
    property var userCircleShapePresets: []
    property var userEqShapePresets: []
    readonly property var eqShapeModeOptions: [
        { value: 0, label: "Дуга (Купол / Чаша)" },
        { value: 1, label: "Клин (V / Дах Λ)" },
        { value: 2, label: "Хвиля (Синусоїда S)" },
        { value: 3, label: "3D Перспектива (Трапеція)" },
        { value: 4, label: "Зигзаг (Кіберпанк)" }
    ]
    readonly property var builtinCircleShapePresets: [
        { name: "Коло",        data: { sides: 6, morph:  0.00, aspect: 1.00, angle:   0 } },
        { name: "Трикутник",   data: { sides: 3, morph:  1.00, aspect: 1.00, angle:   0 } },
        { name: "Квадрат",     data: { sides: 4, morph:  1.00, aspect: 1.00, angle:  45 } },
        { name: "Ромб",        data: { sides: 4, morph:  1.00, aspect: 0.78, angle:   0 } },
        { name: "П'ятикутник", data: { sides: 5, morph:  1.00, aspect: 1.00, angle:   0 } },
        { name: "Гексагон",    data: { sides: 6, morph:  1.00, aspect: 1.00, angle:   0 } },
        { name: "Зірка",       data: { sides: 5, morph: -0.90, aspect: 1.00, angle:   0 } },
        { name: "Овал",        data: { sides: 6, morph:  0.00, aspect: 1.55, angle:   0 } }
    ]
    readonly property var builtinEqShapePresets: [
        { name: "Прямий",    data: { mode: 0, curve:  0.00, tilt:   0, width: 1.00, offsetX: 0.00 } },
        { name: "Купол",     data: { mode: 0, curve:  0.65, tilt:   0, width: 0.90, offsetX: 0.00 } },
        { name: "Чаша",      data: { mode: 0, curve: -0.60, tilt:   0, width: 0.92, offsetX: 0.00 } },
        { name: "Клин V",    data: { mode: 1, curve: -0.75, tilt:   0, width: 0.92, offsetX: 0.00 } },
        { name: "Хвиля S",   data: { mode: 2, curve:  0.70, tilt:   0, width: 0.95, offsetX: 0.00 } },
        { name: "3D Сцена",  data: { mode: 3, curve:  0.65, tilt:   0, width: 0.90, offsetX: 0.00 } },
        { name: "Зигзаг",    data: { mode: 4, curve:  0.60, tilt:   0, width: 0.94, offsetX: 0.00 } },
        { name: "Діагональ", data: { mode: 0, curve:  0.00, tilt: -14, width: 0.68, offsetX: 0.00 } }
    ]
    property var fxParamsObj: ({})
    property bool _updatingFxJson: false
    property string cfg_OverlaySource: ""
    property string cfg_OverlayBlend: "screen"
    property double cfg_OverlayOpacity: 0.85
    property bool cfg_AudioReactive: false
    property double cfg_AudioSensitivity: 1.0
    property bool cfg_AudioAlsaMode: false
    property string cfg_AudioAlsaDevice: ""
    property bool cfg_AmbientEnabled: false
    property string cfg_AmbientSource: ""
    property double cfg_AmbientVolume: 0.35
    property bool cfg_AmbientPauseOnWallpaperPause: true
    property string cfg_AmbientMediaBehavior: "duck"
    property var userAmbientTracksList: []
    readonly property var ambientMediaBehaviorOptions: [
        { value: "duck",  label: "Приглушувати до 25% під час музики / відео" },
        { value: "pause", label: "Ставити на паузу, коли грає музика / відео" },
        { value: "keep",  label: "Грати разом (не змінювати гучність)" }
    ]
    property int cfg_FxAudioMask: 81919
    property double cfg_FxAudioStrength: 0.85
    property bool cfg_WidgetAudioPulse: true
    property double cfg_EqOpacity: 0.85
    property double cfg_CircleOpacity: 0.90
    property bool cfg_VizApplyEffects: false
    property string cfg_VizColorMode: "white"
    property string cfg_VizCustomColor: "#59D9FF"
    property string cfg_EqColorMode: "white"
    property string cfg_EqCustomColor: "#59D9FF"
    property double cfg_CircleX: 0.5
    property double cfg_CircleY: 0.5
    property double cfg_CircleScale: 1.0
    property double cfg_EqScale: 1.0
    property string cfg_CircleStyle: "wave"
    property string cfg_EqStyle: "bars"
    property double cfg_EqOffsetY: 0.0
    property bool cfg_EqMirror: false
    property bool cfg_ShowMprisArt: false
    property bool cfg_ShowMprisTrack: false
    property bool cfg_MprisVinylSpin: false
    property bool cfg_MprisArtColor: false
    property bool cfg_PaletteSyncPlasma: false
    property string cfg_CustomShader: ""
    property string cfg_CustomShaderParamsJson: ""
    property bool cfg_CustomWidgetsEnabled: false
    property string cfg_CustomWidgetsJson: "[]"
    property var userShadersList: []
    property var userWidgetsList: []
    property var activeShaderMeta: ({ name: "", description: "", params: [], isSimpleScript: false })
    property var activeShaderParamValues: [0.5, 0.5, 0.5, 0.5]
    property string scriptStatusMsg: ""
    property bool cfg_ClockEnabled: false
    property string cfg_ClockStyle: "minimal"
    property string cfg_ClockEffect: "none"
    property string cfg_ClockFont: ""
    property string cfg_ClockFontWeight: "auto"
    property string cfg_ClockPosition: "top-right"
    property double cfg_ClockScale: 1.0
    property double cfg_ClockOpacity: 0.92
    property bool cfg_ClockShowSeconds: false
    property bool cfg_ClockShowDate: true
    property bool cfg_Clock24Hour: true
    property string cfg_ClockColorMode: "white"
    property string cfg_ClockCustomColor: "#FFFFFF"
    property bool cfg_ClockAudioReact: false
    property double cfg_ClockAudioStrength: 1.0
    property bool cfg_SysMonEnabled: false
    property string cfg_SysMonStyle: "glass"
    property string cfg_SysMonPosition: "bottom-left"
    property double cfg_SysMonScale: 1.0
    property double cfg_SysMonOpacity: 0.90
    property string cfg_SysMonColorMode: "white"
    property string cfg_SysMonCustomColor: "#FFFFFF"
    property bool cfg_SysMonShowGpu: true
    property bool cfg_SysMonShowTemp: true
    property bool cfg_SysMonAudioReact: false
    property double cfg_SysMonAudioStrength: 1.0
    property bool cfg_WeatherEnabled: false
    property string cfg_WeatherCity: "Kyiv"
    property string cfg_WeatherStyle: "glass"
    property string cfg_WeatherPosition: "top-left"
    property double cfg_WeatherScale: 1.0
    property double cfg_WeatherOpacity: 0.90
    property string cfg_WeatherColorMode: "white"
    property string cfg_WeatherCustomColor: "#FFFFFF"
    property bool cfg_WeatherAudioReact: false
    property double cfg_WeatherAudioStrength: 1.0
    property bool cfg_WeatherAutoRain: false
    property string cfg_WeatherEffectMode: "off"
    property double cfg_WeatherEffectIntensity: 0.55
    property double cfg_WeatherEffectOpacity: 0.80
    property bool cfg_WeatherNightDim: false
    property double cfg_MouseParallax: 0.0
    property bool cfg_GameModeAutoPause: true
    property bool cfg_PauseOnFullscreen: true
    property bool cfg_PauseOnMaximized: false
    property bool cfg_PauseOnLockScreen: true
    property bool cfg_PauseOnBattery: false
    property bool cfg_HwAccel: true
    property int cfg_FpsLimit: 0
    property int cfg_AntiAliasing: 0
    property int cfg_PostProcessing: 0
    property int cfg_LightingMode: 0
    property int cfg_ReflectionMode: 0
    property double cfg_GraphicsStrength: 0.75
    property int cfg_BlurMode: 0
    property double cfg_BlurStrength: 0.65
    property double cfg_BlurRadius: 1.0
    property bool cfg_VignetteEnabled: false
    property int cfg_VignetteMode: 0
    property double cfg_VignetteStrength: 0.55
    property double cfg_VignetteRadius: 0.62
    property double cfg_VignetteSoftness: 0.45
    property string cfg_VignetteColor: "#000000"
    property double cfg_ClockOffsetX: 0.0
    property double cfg_ClockOffsetY: 0.0
    property double cfg_ClockBgOpacity: -1.0
    property string cfg_ClockBgColor: "#0D1018"
    property int cfg_ClockRadius: -1
    property int cfg_ClockBorderWidth: -1
    property double cfg_ClockLetterSpacing: 0.0
    property string cfg_SysMonFont: ""
    property double cfg_SysMonOffsetX: 0.0
    property double cfg_SysMonOffsetY: 0.0
    property double cfg_SysMonBgOpacity: -1.0
    property string cfg_SysMonBgColor: "#0D1018"
    property int cfg_SysMonRadius: -1
    property int cfg_SysMonBorderWidth: -1
    property bool cfg_SysMonShowCpu: true
    property bool cfg_SysMonShowRam: true
    property bool cfg_SysMonShowVram: true
    property bool cfg_SysMonShowBars: true
    property int cfg_SysMonIntervalMs: 2000
    property string cfg_WeatherFont: ""
    property double cfg_WeatherOffsetX: 0.0
    property double cfg_WeatherOffsetY: 0.0
    property double cfg_WeatherBgOpacity: -1.0
    property string cfg_WeatherBgColor: "#0D1018"
    property int cfg_WeatherRadius: -1
    property int cfg_WeatherBorderWidth: -1
    property bool cfg_WeatherUseFahrenheit: false
    property bool cfg_WeatherShowCity: true
    property bool cfg_WeatherShowCondition: true
    property bool cfg_WeatherShowWind: true
    property bool cfg_WeatherShowHumidity: true
    property bool cfg_SysMonShowDisks: true
    property string cfg_SysMonDiskPaths: ""
    property bool cfg_NetEnabled: false
    property string cfg_NetStyle: "glass"
    property string cfg_NetPosition: "bottom-right"
    property double cfg_NetScale: 1.0
    property double cfg_NetOpacity: 0.90
    property string cfg_NetColorMode: "white"
    property string cfg_NetCustomColor: "#FFFFFF"
    property string cfg_NetFont: ""
    property double cfg_NetOffsetX: 0.0
    property double cfg_NetOffsetY: 0.0
    property double cfg_NetBgOpacity: -1.0
    property string cfg_NetBgColor: "#0D1018"
    property int cfg_NetRadius: -1
    property int cfg_NetBorderWidth: -1
    property string cfg_NetInterface: ""
    property bool cfg_NetShowGraph: true
    property bool cfg_NetShowInterface: true
    property bool cfg_NetShowTotal: false
    property int cfg_NetIntervalMs: 1000
    property bool cfg_NetAudioReact: false
    property double cfg_NetAudioStrength: 1.0
    property bool cfg_DevEnabled: false
    property string cfg_DevStyle: "glass"
    property string cfg_DevPosition: "top-center"
    property double cfg_DevScale: 1.0
    property double cfg_DevOpacity: 0.90
    property string cfg_DevColorMode: "white"
    property string cfg_DevCustomColor: "#FFFFFF"
    property string cfg_DevFont: ""
    property double cfg_DevOffsetX: 0.0
    property double cfg_DevOffsetY: 0.0
    property double cfg_DevBgOpacity: -1.0
    property string cfg_DevBgColor: "#0D1018"
    property int cfg_DevRadius: -1
    property int cfg_DevBorderWidth: -1
    property bool cfg_DevShowBars: true
    property bool cfg_DevShowTimeLeft: true
    property bool cfg_DevShowWhenEmpty: false
    property bool cfg_DevAudioReact: false
    property double cfg_DevAudioStrength: 1.0

    property bool clockAdvOpen: false
    property bool sysMonAdvOpen: false
    property bool weatherAdvOpen: false
    property bool netAdvOpen: false
    property bool devAdvOpen: false

    // Profiles & Day/Night runtime state loaded from Rust ProfilesStore
    property var profilesMap: ({})
    property var profileNames: []
    property bool dnEnabled: false
    property int dnMorningHour: 6
    property int dnDayHour: 12
    property int dnEveningHour: 18
    property int dnNightHour: 22
    property string dnMorning: ""
    property string dnDay: ""
    property string dnEvening: ""
    property string dnNight: ""
    property string profileStatusMsg: ""

    readonly property var transitions: [
        { value: "fade",     label: "Плавне згасання (Fade)" },
        { value: "wipe",     label: "Шторка (Wipe)" },
        { value: "grow",     label: "Хвиля з центру (Grow)" },
        { value: "wave",     label: "Водна хвиля (Wave)" },
        { value: "pixelate", label: "Пікселізація (Pixelate)" },
        { value: "none",     label: "Миттєво (Без переходу)" }
    ]
    readonly property var fillModes: [
        { value: "cover",   label: "Заповнити екран (Cover)" },
        { value: "contain", label: "Вмістити повністю (Contain)" },
        { value: "stretch", label: "Розтягнути (Stretch)" },
        { value: "center",  label: "По центру 1:1 (Center)" }
    ]
    readonly property var fpsLimitOptions: [
        { value: 0,   label: "Авто (Без ліміту)" },
        { value: 15,  label: "15 FPS (Максимальна економія)" },
        { value: 24,  label: "24 FPS (Кіно)" },
        { value: 30,  label: "30 FPS (Баланс)" },
        { value: 45,  label: "45 FPS" },
        { value: 60,  label: "60 FPS (Плавно)" },
        { value: 75,  label: "75 FPS" },
        { value: 90,  label: "90 FPS" },
        { value: 120, label: "120 FPS (Ультра)" }
    ]
    readonly property var antiAliasingOptions: [
        { value: 0, label: "Вимкнено (Найшвидше)" },
        { value: 1, label: "FXAA (М'яке згладжування країв)" },
        { value: 2, label: "SSAA 2× (Ультра чіткість / RGSS)" }
    ]
    readonly property var postProcessingOptions: [
        { value: 0, label: "Вимкнено (Оригінал)" },
        { value: 1, label: "Стандарт (ACES + контраст + віньєтка)" },
        { value: 2, label: "Ультра (ACES + CAS-різкість + HDR)" }
    ]
    readonly property var lightingModeOptions: [
        { value: 0, label: "Вимкнено" },
        { value: 1, label: "Студійне (2.5D об'ємне світло)" },
        { value: 2, label: "Динамічне (Курсор + аудіо-підсвітка)" }
    ]
    readonly property var reflectionModeOptions: [
        { value: 0, label: "Вимкнено" },
        { value: 1, label: "Глянцева / водна підлога (знизу)" },
        { value: 2, label: "Скло екрану + глянцева підлога" }
    ]
    readonly property var vizColorModes: [
        { value: "white",   label: "Білий (класика)" },
        { value: "auto",    label: "Авто зі шпалери / обкладинки" },
        { value: "custom",  label: "Власний колір (#HEX)" },
        { value: "rainbow", label: "Веселка (динамічний RGB)" }
    ]
    readonly property var circleStyles: [
        { value: "wave",       label: "Органічні хвилі (3 кільця, дзеркальний FFT)" },
        { value: "bars",       label: "Радіальні промені (64 смуги NCS / Trap Nation)" },
        { value: "shockwave",  label: "Хвилі + ударна хвиля (Shockwave на кік)" },
        { value: "dual_bars",  label: "Двосторонні промені (всередину і назовні)" },
        { value: "led_ring",   label: "LED-кільце (сегментовані ретро-промені)" },
        { value: "dots_orbit", label: "Орбіта частинок (світлові точки по колу)" },
        { value: "sunburst",   label: "Сонячна корона (м'яке неонове сяйво)" },
        { value: "polygon",    label: "Кібер-полігон (шестикутник із хвилями)" },
        { value: "helix",      label: "Подвійна спіраль (ДНК-кільце)" },
        { value: "radar",      label: "Радар / Сонар (обертовий промінь + кільця)" },
        { value: "eclipse",    label: "Сонячне затемнення (плазмова корона)" },
        { value: "needles",    label: "Лазерні голки (128 тонких променів + піки)" }
    ]
    readonly property var eqStyles: [
        { value: "bars",         label: "Стовпчики + падаючі піки (Peak Hold)" },
        { value: "classic",      label: "Класичні широкі стовпчики (минулий стиль)" },
        { value: "led",          label: "Ретро LED-сегменти (80-ті / Hi-Fi)" },
        { value: "wave",         label: "Плавна неонова хвиля (Smooth Wave)" },
        { value: "reflection",   label: "Подвійне відображення (дзеркало вниз)" },
        { value: "dots",         label: "Світлові крапки (літаючі піки)" },
        { value: "mountain",     label: "Подвійні хребти (шари гір + силует піків)" },
        { value: "blocks",       label: "Студійні блоки (16 широких каналів)" },
        { value: "cyber_grid",   label: "Кібер-сітка (Synthwave горизонт)" },
        { value: "oscilloscope", label: "Осцилограф (подвійна світлова хвиля)" },
        { value: "flame",        label: "Полум'я / Енергія (жива аура)" },
        { value: "needles",      label: "Лазерні голки (128 тонких стовпчиків)" },
        { value: "horizon",      label: "Лінія-горизонт по центру (—^—O—^—)" }
    ]
    readonly property var clockStyles: [
        { value: "minimal",   label: "Мінімалізм (чистий шрифт)" },
        { value: "glass",     label: "Скляна картка (Glass)" },
        { value: "neon",      label: "Неонове світіння (GPU Glow)" },
        { value: "analog",    label: "Аналоговий циферблат" },
        { value: "cyber",     label: "Кіберпанк HUD (рамка + скан-лінія)" },
        { value: "glitch",    label: "Глітч-годинник (RGB-розшарування)" },
        { value: "retro_led", label: "Ретро LED-дисплей (7-сегментна панель)" },
        { value: "aurora",    label: "Аврора (градієнтне сяйво)" },
        { value: "flip",      label: "Перекидний ретро-годинник (Flip Clock)" }
    ]
    readonly property var clockEffects: [
        { value: "none",     label: "Без додаткового ефекту" },
        { value: "glow",     label: "Неонове GPU-світіння (поверх будь-якого стилю)" },
        { value: "glitch",   label: "Періодичний RGB-глітч цифр" },
        { value: "pulse",    label: "Плавне дихання яскравості" },
        { value: "shadow3d", label: "Об'ємна 3D-тінь" }
    ]
    readonly property var clockFontWeights: [
        { value: "auto",     label: "Авто (за стилем)" },
        { value: "light",    label: "Тонкий (Light)" },
        { value: "normal",   label: "Звичайний (Regular)" },
        { value: "demibold", label: "Напівжирний (SemiBold)" },
        { value: "bold",     label: "Жирний (Bold)" }
    ]
    readonly property var weatherWidgetStyles: [
        { value: "minimal", label: "Мінімалізм (прозорий)" },
        { value: "glass",   label: "Скляна картка (Glass)" },
        { value: "neon",    label: "Неонове світіння (GPU Glow)" },
        { value: "cyber",   label: "Кіберпанк HUD (дужки + скан-лінія)" },
        { value: "aurora",  label: "Аврора (градієнтна картка)" },
        { value: "pill",    label: "Компактна капсула (Pill в 1 рядок)" },
        { value: "outline", label: "Контурна рамка (Wireframe)" }
    ]
    readonly property var widgetStyles: [
        { value: "minimal", label: "Мінімалізм (прозорий)" },
        { value: "glass",   label: "Скляна картка (Glass)" },
        { value: "neon",    label: "Неонове світіння (GPU Glow)" },
        { value: "cyber",   label: "Кіберпанк HUD (дужки)" },
        { value: "aurora",  label: "Аврора (градієнтна картка)" },
        { value: "compact", label: "Компактна стрічка (в 1 рядок)" }
    ]
    readonly property var blurModeOptions: [
        { value: 0, label: "Вимкнено" },
        { value: 1, label: "Загальне розмиття фону (Рівномірне)" },
        { value: 2, label: "Розмиття по Гаусу (Плавне Gaussian)" },
        { value: 3, label: "Горизонтальні смуги (Рифлене розмиття по X)" },
        { value: 4, label: "Вертикальні смуги (Рифлене скло по Y)" },
        { value: 5, label: "Подвійні смуги X + Y (Матова клітинка / Скло)" }
    ]
    readonly property var vignetteModeOptions: [
        { value: 0, label: "Класична (Кругла / Еліптична)" },
        { value: 1, label: "Горизонтальні смуги (Зверху і знизу / Кіно)" },
        { value: 2, label: "Вертикальні смуги (Зліва і справа)" },
        { value: 3, label: "Прямокутна рамка (По всіх 4 сторонах)" },
        { value: 4, label: "Горизонтальні полоски (Смугаста / Жалюзі)" },
        { value: 5, label: "Вертикальні полоски (Смугаста шторка)" }
    ]
    readonly property var sysMonIntervals: [
        { value: 1000, label: "1 секунда (Швидко)" },
        { value: 2000, label: "2 секунди (Баланс)" },
        { value: 5000, label: "5 секунд (Економно)" }
    ]
    readonly property var quickClockFonts: {
        const installed = Qt.fontFamilies()
        const preferred = [
            "JetBrains Mono", "Fira Code", "Hack", "Cascadia Code", "IBM Plex Mono",
            "Noto Sans", "Inter", "Roboto", "Ubuntu", "DejaVu Sans", "Liberation Sans",
            "Orbitron", "Audiowide", "Montserrat", "Comfortaa", "monospace"
        ]
        const out = [{ value: "", label: "Системний (за замовчуванням)" }]
        const added = { "": true }
        for (let i = 0; i < preferred.length; ++i) {
            const f = preferred[i]
            if ((f === "monospace" || installed.indexOf(f) !== -1) && !added[f]) {
                out.push({ value: f, label: f })
                added[f] = true
            }
        }
        if (root.cfg_ClockFont && !added[root.cfg_ClockFont]) {
            out.push({ value: root.cfg_ClockFont, label: root.cfg_ClockFont + " (обраний)" })
        }
        return out
    }
    readonly property var widgetPositions: [
        { value: "top-left",      label: "Зверху ліворуч" },
        { value: "top-center",    label: "Зверху по центру" },
        { value: "top-right",     label: "Зверху праворуч" },
        { value: "center",        label: "По центру екрана" },
        { value: "bottom-left",   label: "Знизу ліворуч" },
        { value: "bottom-center", label: "Знизу по центру" },
        { value: "bottom-right",  label: "Знизу праворуч" }
    ]
    readonly property var widgetColorModes: [
        { value: "white",  label: "Білий" },
        { value: "auto",   label: "Авто зі шпалери" },
        { value: "custom", label: "Власний колір (#HEX)" }
    ]
    readonly property var weatherEffectModes: [
        { value: "off",   label: "Вимкнено" },
        { value: "auto",  label: "Авто за реальною погодою (Open-Meteo)" },
        { value: "snow",  label: "Сніг (примусово / прев'ю)" },
        { value: "fog",   label: "Туман / Димка (примусово / прев'ю)" },
        { value: "rain",  label: "Дощ із вітром (примусово / прев'ю)" },
        { value: "storm", label: "Гроза з блискавками (примусово / прев'ю)" },
        { value: "sun",   label: "Сонячні промені / Зорі (примусово / прев'ю)" }
    ]
    readonly property var blendModes: [
        { value: "screen",   label: "Екран (Screen — для відео на чорному фоні)" },
        { value: "add",      label: "Додавання (Add — іскри, світіння, бліки)" },
        { value: "alpha",    label: "Прозорість (Alpha — для прозорих GIF/PNG)" },
        { value: "multiply", label: "Множення (Multiply — темний бруд/плівка)" },
        { value: "overlay",  label: "Перекриття (Overlay — контрастне змішування)" }
    ]

    // ─── Responsive layout helpers (prevent horizontal overflow in narrow KCM) ─
    component FitForm : Kirigami.FormLayout {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        Layout.preferredWidth: 0
        Layout.maximumWidth: root.width
        wideMode: root.width >= Kirigami.Units.gridUnit * 44
    }

    component WrapCheckBox : QQC2.CheckBox {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        Layout.preferredWidth: 0
    }

    component FitComboBox : QQC2.ComboBox {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        Layout.preferredWidth: 0
    }

    component FitRow : RowLayout {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        Layout.preferredWidth: 0
    }

    component FitTextField : QQC2.TextField {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        Layout.preferredWidth: 0
    }

    component FitSlider : QQC2.Slider {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        Layout.preferredWidth: 0
    }

    RWallTools {
        id: rwallTools
    }

    RWallGalleryModel {
        id: galleryModel
        folder: root.cfg_GalleryDir.length > 0 ? root.cfg_GalleryDir : rwallTools.defaultWallpapersDir()
    }

    Component.onCompleted: {
        syncFxParamsFromJson()
        reloadProfiles()
        reloadUserScripts()
        reloadShapePresets()
    }

    function reloadShapePresets() {
        try {
            root.userCircleShapePresets = rwallTools.listShapePresets("circle") || []
            root.userEqShapePresets = rwallTools.listShapePresets("eq") || []
        } catch (e) {
            root.userCircleShapePresets = []
            root.userEqShapePresets = []
        }
    }

    function applyCircleShapePreset(d) {
        if (!d) return
        if (d.sides !== undefined) root.cfg_CircleSides = Math.round(Number(d.sides))
        if (d.morph !== undefined) root.cfg_CircleMorph = Number(d.morph)
        if (d.aspect !== undefined) root.cfg_CircleAspect = Number(d.aspect)
        if (d.angle !== undefined) root.cfg_CircleAngle = Number(d.angle)
        if (d.style !== undefined && String(d.style).length > 0) root.cfg_CircleStyle = String(d.style)
    }

    function saveCurrentCircleShapePreset(name) {
        const clean = (name || "").trim()
        if (clean.length === 0) return false
        const ok = rwallTools.saveShapePreset("circle", clean, {
            sides: root.cfg_CircleSides,
            morph: Number(root.cfg_CircleMorph.toFixed(3)),
            aspect: Number(root.cfg_CircleAspect.toFixed(3)),
            angle: Math.round(root.cfg_CircleAngle),
            style: root.cfg_CircleStyle
        })
        if (ok) root.reloadShapePresets()
        return ok
    }

    function deleteUserCircleShapePreset(name) {
        if (rwallTools.deleteShapePreset("circle", name)) {
            root.reloadShapePresets()
        }
    }

    function applyEqShapePreset(d) {
        if (!d) return
        if (d.mode !== undefined) root.cfg_EqShapeMode = Math.round(Number(d.mode))
        if (d.curve !== undefined) root.cfg_EqCurve = Number(d.curve)
        if (d.tilt !== undefined) root.cfg_EqTilt = Number(d.tilt)
        if (d.width !== undefined) root.cfg_EqWidth = Number(d.width)
        if (d.offsetX !== undefined) root.cfg_EqOffsetX = Number(d.offsetX)
        if (d.style !== undefined && String(d.style).length > 0) root.cfg_EqStyle = String(d.style)
    }

    function saveCurrentEqShapePreset(name) {
        const clean = (name || "").trim()
        if (clean.length === 0) return false
        const ok = rwallTools.saveShapePreset("eq", clean, {
            mode: root.cfg_EqShapeMode,
            curve: Number(root.cfg_EqCurve.toFixed(3)),
            tilt: Math.round(root.cfg_EqTilt),
            width: Number(root.cfg_EqWidth.toFixed(3)),
            offsetX: Number(root.cfg_EqOffsetX.toFixed(3)),
            style: root.cfg_EqStyle
        })
        if (ok) root.reloadShapePresets()
        return ok
    }

    function deleteUserEqShapePreset(name) {
        if (rwallTools.deleteShapePreset("eq", name)) {
            root.reloadShapePresets()
        }
    }

    onCfg_CustomShaderChanged: {
        refreshActiveShaderMeta(false)
    }

    onCfg_CustomShaderParamsJsonChanged: {
        refreshActiveShaderMeta(false)
    }

    function reloadUserScripts() {
        try {
            root.userShadersList = rwallTools.listUserShaders() || []
            root.userWidgetsList = rwallTools.listUserWidgets() || []
            root.userAmbientTracksList = rwallTools.listUserAmbientTracks() || []
        } catch (e) {
            root.userShadersList = []
            root.userWidgetsList = []
            root.userAmbientTracksList = []
        }
        refreshActiveShaderMeta(false)
    }

    function ambientDropdownModel() {
        const items = ["(Оберіть трек з папки ambient/ або файлу нижче)"]
        for (let i = 0; i < root.userAmbientTracksList.length; ++i) {
            const t = root.userAmbientTracksList[i]
            items.push(t.name + " (" + t.fileName + ")")
        }
        return items
    }

    function ambientDropdownIndex() {
        if (!root.cfg_AmbientSource) return 0
        for (let i = 0; i < root.userAmbientTracksList.length; ++i) {
            if (root.userAmbientTracksList[i].path === root.cfg_AmbientSource) {
                return i + 1
            }
        }
        return 0
    }

    function refreshActiveShaderMeta(resetToDefaults) {
        if (!root.cfg_CustomShader || root.cfg_CustomShader.trim().length === 0) {
            root.activeShaderMeta = { name: "", description: "", params: [], isSimpleScript: false }
            root.activeShaderParamValues = [0.5, 0.5, 0.5, 0.5]
            return
        }
        const meta = rwallTools.parseShaderMetadata(root.cfg_CustomShader) || { name: "", description: "", params: [], isSimpleScript: false }
        root.activeShaderMeta = meta
        const params = meta.params || []
        const vals = [0.5, 0.5, 0.5, 0.5]
        for (let i = 0; i < 4 && i < params.length; ++i) {
            vals[i] = Number(params[i].def)
        }
        if (!resetToDefaults && root.cfg_CustomShaderParamsJson && root.cfg_CustomShaderParamsJson.trim().length > 0) {
            try {
                const parsed = JSON.parse(root.cfg_CustomShaderParamsJson)
                if (Array.isArray(parsed)) {
                    for (let i = 0; i < 4 && i < parsed.length; ++i) {
                        const num = Number(parsed[i])
                        if (!isNaN(num)) {
                            if (i < params.length) {
                                vals[i] = Math.max(Number(params[i].min), Math.min(Number(params[i].max), num))
                            } else {
                                vals[i] = num
                            }
                        }
                    }
                }
            } catch (e) {}
        }
        root.activeShaderParamValues = vals
        if (resetToDefaults) {
            root.cfg_CustomShaderParamsJson = params.length > 0 ? JSON.stringify(vals) : ""
        }
    }

    function selectUserShaderPath(path) {
        const clean = (path || "").trim()
        root.cfg_CustomShader = clean
        root.refreshActiveShaderMeta(true)
    }

    function setCustomShaderParam(idx, val) {
        const arr = [
            Number(root.activeShaderParamValues[0] !== undefined ? root.activeShaderParamValues[0] : 0.5),
            Number(root.activeShaderParamValues[1] !== undefined ? root.activeShaderParamValues[1] : 0.5),
            Number(root.activeShaderParamValues[2] !== undefined ? root.activeShaderParamValues[2] : 0.5),
            Number(root.activeShaderParamValues[3] !== undefined ? root.activeShaderParamValues[3] : 0.5)
        ]
        arr[idx] = Math.round(Number(val) * 10000) / 10000
        root.activeShaderParamValues = arr
        root.cfg_CustomShaderParamsJson = JSON.stringify(arr)
    }

    function shaderDropdownModel() {
        const items = ["(Вбудований шейдер RWall)"]
        for (let i = 0; i < root.userShadersList.length; ++i) {
            const s = root.userShadersList[i]
            items.push(s.name + " (" + s.fileName + ")")
        }
        return items
    }

    function shaderDropdownIndex() {
        if (!root.cfg_CustomShader) return 0
        for (let i = 0; i < root.userShadersList.length; ++i) {
            if (root.userShadersList[i].path === root.cfg_CustomShader) {
                return i + 1
            }
        }
        return 0
    }

    function enabledCustomWidgetsArray() {
        try {
            const parsed = JSON.parse(root.cfg_CustomWidgetsJson || "[]")
            return Array.isArray(parsed) ? parsed : []
        } catch (e) {
            return []
        }
    }

    function isCustomWidgetEnabled(path) {
        return enabledCustomWidgetsArray().indexOf(path) !== -1
    }

    function toggleCustomWidget(path, checked) {
        const arr = enabledCustomWidgetsArray().slice()
        const idx = arr.indexOf(path)
        if (checked && idx === -1) {
            arr.push(path)
        } else if (!checked && idx !== -1) {
            arr.splice(idx, 1)
        }
        root.cfg_CustomWidgetsJson = JSON.stringify(arr)
    }

    function installStarterScripts() {
        if (rwallTools.installExampleScripts()) {
            root.reloadUserScripts()
            root.scriptStatusMsg = "Встановлено 3 приклади: 2 GLSL-шейдери (коло та еквалайзер) і 1 QML-віджет!"
        } else {
            root.scriptStatusMsg = "Не вдалося записати файли прикладів у ~/.config/rwall/"
        }
    }

    onCfg_EffectParamsJsonChanged: {
        if (!root._updatingFxJson) {
            syncFxParamsFromJson()
        }
    }

    function syncFxParamsFromJson() {
        try {
            const parsed = JSON.parse(root.cfg_EffectParamsJson || "{}")
            root.fxParamsObj = (parsed && typeof parsed === "object") ? parsed : {}
        } catch (e) {
            root.fxParamsObj = {}
        }
    }

    function getFxParam(spec, idx) {
        const arr = root.fxParamsObj[spec.key]
        if (arr && arr.length > idx && typeof arr[idx] === "number") {
            return arr[idx]
        }
        return spec.params[idx].def
    }

    function setFxParam(spec, idx, val) {
        const next = Object.assign({}, root.fxParamsObj)
        const prev = next[spec.key]
        const arr = [
            (prev && prev.length > 0) ? prev[0] : spec.params[0].def,
            (prev && prev.length > 1) ? prev[1] : spec.params[1].def,
            (prev && prev.length > 2) ? prev[2] : spec.params[2].def,
            (prev && prev.length > 3) ? prev[3] : spec.params[3].def
        ]
        arr[idx] = Number(val.toFixed(3))
        next[spec.key] = arr
        root._updatingFxJson = true
        root.fxParamsObj = next
        root.cfg_EffectParamsJson = JSON.stringify(next)
        root._updatingFxJson = false
    }

    function resetFxParams(spec) {
        const next = Object.assign({}, root.fxParamsObj)
        delete next[spec.key]
        root._updatingFxJson = true
        root.fxParamsObj = next
        root.cfg_EffectParamsJson = JSON.stringify(next)
        root._updatingFxJson = false
    }

    function formatFxVal(param, val) {
        if (param.unit === "%") return Math.round(val * 100) + "%"
        if (param.unit === "x") return val.toFixed(2) + "x"
        if (param.unit === "int") return String(Math.round(val))
        if (param.unit === "hue") return Math.round(val * 360) + "°"
        if (param.unit === "sign") return (val >= 0 ? "+" : "") + Math.round(val * 100) + "%"
        return val.toFixed(2)
    }

    function hueColor(h) {
        return Qt.hsla(((h % 1.0) + 1.0) % 1.0, 0.92, 0.55, 1.0)
    }

    function optionIndex(arr, val) {
        for (let i = 0; i < arr.length; ++i) {
            if (arr[i].value === val) return i
        }
        return 0
    }

    function urlToLocalPath(fileUrl) {
        const raw = fileUrl.toString()
        const stripped = raw.startsWith("file://") ? raw.slice(7) : raw
        try {
            return decodeURIComponent(stripped)
        } catch (e) {
            return stripped
        }
    }

    function hasEffect(bit) {
        return (root.cfg_EffectsMask & bit) !== 0
    }

    function toggleEffect(bit) {
        root.cfg_EffectsMask = root.cfg_EffectsMask ^ bit
    }

    function hasFxAudio(bit) {
        return (root.cfg_FxAudioMask & bit) !== 0
    }

    function toggleFxAudio(bit) {
        root.cfg_FxAudioMask = (root.cfg_FxAudioMask ^ bit) & 81919
    }

    function applyVisualPreset(visualMask) {
        const audioBits = root.cfg_EffectsMask & 49152
        root.cfg_EffectsMask = visualMask | audioBits
    }

    function activeVisualSummary() {
        const names = []
        for (let i = 0; i < effectSpecs.length; ++i) {
            const item = effectSpecs[i]
            if ((root.cfg_EffectsMask & item.bit) !== 0) {
                names.push(item.title)
            }
        }
        return names.length === 0 ? "Немає активних візуальних ефектів" : "Активно: " + names.join(" + ")
    }

    function openColorPicker(targetKey, initialHex) {
        colorDialog.targetKey = targetKey
        colorDialog.selectedColor = initialHex
        colorDialog.open()
    }

    function hexToRgbArray(hex) {
        const s = (hex || "#59D9FF").replace("#", "")
        if (s.length !== 6) return [0.35, 0.85, 1.0]
        const r = parseInt(s.slice(0, 2), 16)
        const g = parseInt(s.slice(2, 4), 16)
        const b = parseInt(s.slice(4, 6), 16)
        if (isNaN(r) || isNaN(g) || isNaN(b)) return [0.35, 0.85, 1.0]
        return [r / 255.0, g / 255.0, b / 255.0]
    }

    function rgbArrayToHex(arr) {
        if (!arr || arr.length < 3) return "#59D9FF"
        const h = (v) => Math.max(0, Math.min(255, Math.round(v * 255))).toString(16).padStart(2, "0").toUpperCase()
        return "#" + h(arr[0]) + h(arr[1]) + h(arr[2])
    }

    function styleIndexFromList(arr, val) {
        const idx = optionIndex(arr, val)
        return idx >= 0 ? idx : 0
    }

    function buildUiConfigObject() {
        return {
            Image: root.cfg_Image,
            FillMode: root.cfg_FillMode,
            FlipHorizontal: root.cfg_FlipHorizontal,
            FlipVertical: root.cfg_FlipVertical,
            Rotation: root.cfg_Rotation,
            Transition: root.cfg_Transition,
            TransitionDuration: root.cfg_TransitionDuration,
            TransitionAngle: root.cfg_TransitionAngle,
            PlaybackSpeed: root.cfg_PlaybackSpeed,
            EffectsMask: root.cfg_EffectsMask,
            EffectIntensity: root.cfg_EffectIntensity,
            EffectParamsJson: root.cfg_EffectParamsJson,
            CircleAmp: root.cfg_CircleAmp,
            CircleRotSpeed: root.cfg_CircleRotSpeed,
            CircleThickness: root.cfg_CircleThickness,
            CircleGlow: root.cfg_CircleGlow,
            EqDensity: root.cfg_EqDensity,
            EqBarWidth: root.cfg_EqBarWidth,
            EqGlow: root.cfg_EqGlow,
            EqShowPeaks: root.cfg_EqShowPeaks,
            CircleSides: root.cfg_CircleSides,
            CircleMorph: root.cfg_CircleMorph,
            CircleAspect: root.cfg_CircleAspect,
            CircleAngle: root.cfg_CircleAngle,
            EqShapeMode: root.cfg_EqShapeMode,
            EqCurve: root.cfg_EqCurve,
            EqTilt: root.cfg_EqTilt,
            EqWidth: root.cfg_EqWidth,
            EqOffsetX: root.cfg_EqOffsetX,
            OverlaySource: root.cfg_OverlaySource,
            OverlayBlend: root.cfg_OverlayBlend,
            OverlayOpacity: root.cfg_OverlayOpacity,
            CustomShader: root.cfg_CustomShader,
            CustomShaderParamsJson: root.cfg_CustomShaderParamsJson,
            CustomWidgetsEnabled: root.cfg_CustomWidgetsEnabled,
            CustomWidgetsJson: root.cfg_CustomWidgetsJson,
            AudioReactive: root.cfg_AudioReactive,
            AudioSensitivity: root.cfg_AudioSensitivity,
            AudioAlsaMode: root.cfg_AudioAlsaMode,
            AudioAlsaDevice: root.cfg_AudioAlsaDevice,
            AmbientEnabled: root.cfg_AmbientEnabled,
            AmbientSource: root.cfg_AmbientSource,
            AmbientVolume: root.cfg_AmbientVolume,
            AmbientPauseOnWallpaperPause: root.cfg_AmbientPauseOnWallpaperPause,
            AmbientMediaBehavior: root.cfg_AmbientMediaBehavior,
            FxAudioMask: root.cfg_FxAudioMask,
            FxAudioStrength: root.cfg_FxAudioStrength,
            ClockAudioReact: root.cfg_ClockAudioReact,
            ClockAudioStrength: root.cfg_ClockAudioStrength,
            SysMonAudioReact: root.cfg_SysMonAudioReact,
            SysMonAudioStrength: root.cfg_SysMonAudioStrength,
            WeatherAudioReact: root.cfg_WeatherAudioReact,
            WeatherAudioStrength: root.cfg_WeatherAudioStrength,
            EqOpacity: root.cfg_EqOpacity,
            CircleOpacity: root.cfg_CircleOpacity,
            VizApplyEffects: root.cfg_VizApplyEffects,
            VizColorMode: root.cfg_VizColorMode,
            VizCustomColor: root.cfg_VizCustomColor,
            EqColorMode: root.cfg_EqColorMode,
            EqCustomColor: root.cfg_EqCustomColor,
            CircleX: root.cfg_CircleX,
            CircleY: root.cfg_CircleY,
            CircleScale: root.cfg_CircleScale,
            EqScale: root.cfg_EqScale,
            CircleStyle: root.cfg_CircleStyle,
            EqStyle: root.cfg_EqStyle,
            EqOffsetY: root.cfg_EqOffsetY,
            EqMirror: root.cfg_EqMirror,
            ShowMprisArt: root.cfg_ShowMprisArt,
            ShowMprisTrack: root.cfg_ShowMprisTrack,
            MprisVinylSpin: root.cfg_MprisVinylSpin,
            MprisArtColor: root.cfg_MprisArtColor,
            PaletteSyncPlasma: root.cfg_PaletteSyncPlasma,
            MouseParallax: root.cfg_MouseParallax,
            ClockEnabled: root.cfg_ClockEnabled,
            ClockStyle: root.cfg_ClockStyle,
            ClockEffect: root.cfg_ClockEffect,
            ClockFont: root.cfg_ClockFont,
            ClockFontWeight: root.cfg_ClockFontWeight,
            ClockPosition: root.cfg_ClockPosition,
            ClockScale: root.cfg_ClockScale,
            ClockOpacity: root.cfg_ClockOpacity,
            ClockShowSeconds: root.cfg_ClockShowSeconds,
            ClockShowDate: root.cfg_ClockShowDate,
            Clock24Hour: root.cfg_Clock24Hour,
            ClockColorMode: root.cfg_ClockColorMode,
            ClockCustomColor: root.cfg_ClockCustomColor,
            SysMonEnabled: root.cfg_SysMonEnabled,
            SysMonStyle: root.cfg_SysMonStyle,
            SysMonPosition: root.cfg_SysMonPosition,
            SysMonScale: root.cfg_SysMonScale,
            SysMonOpacity: root.cfg_SysMonOpacity,
            SysMonColorMode: root.cfg_SysMonColorMode,
            SysMonCustomColor: root.cfg_SysMonCustomColor,
            SysMonShowGpu: root.cfg_SysMonShowGpu,
            SysMonShowTemp: root.cfg_SysMonShowTemp,
            WeatherEnabled: root.cfg_WeatherEnabled,
            WeatherCity: root.cfg_WeatherCity,
            WeatherStyle: root.cfg_WeatherStyle,
            WeatherPosition: root.cfg_WeatherPosition,
            WeatherScale: root.cfg_WeatherScale,
            WeatherOpacity: root.cfg_WeatherOpacity,
            WeatherColorMode: root.cfg_WeatherColorMode,
            WeatherCustomColor: root.cfg_WeatherCustomColor,
            WeatherAutoRain: root.cfg_WeatherAutoRain,
            WeatherEffectMode: root.cfg_WeatherEffectMode,
            WeatherEffectIntensity: root.cfg_WeatherEffectIntensity,
            WeatherEffectOpacity: root.cfg_WeatherEffectOpacity,
            WeatherNightDim: root.cfg_WeatherNightDim,
            FpsLimit: root.cfg_FpsLimit,
            AntiAliasing: root.cfg_AntiAliasing,
            PostProcessing: root.cfg_PostProcessing,
            LightingMode: root.cfg_LightingMode,
            ReflectionMode: root.cfg_ReflectionMode,
            GraphicsStrength: root.cfg_GraphicsStrength,
            BlurMode: root.cfg_BlurMode,
            BlurStrength: root.cfg_BlurStrength,
            BlurRadius: root.cfg_BlurRadius,
            VignetteEnabled: root.cfg_VignetteEnabled,
            VignetteMode: root.cfg_VignetteMode,
            VignetteStrength: root.cfg_VignetteStrength,
            VignetteRadius: root.cfg_VignetteRadius,
            VignetteSoftness: root.cfg_VignetteSoftness,
            VignetteColor: root.cfg_VignetteColor,
            ClockOffsetX: root.cfg_ClockOffsetX,
            ClockOffsetY: root.cfg_ClockOffsetY,
            ClockBgOpacity: root.cfg_ClockBgOpacity,
            ClockBgColor: root.cfg_ClockBgColor,
            ClockRadius: root.cfg_ClockRadius,
            ClockBorderWidth: root.cfg_ClockBorderWidth,
            ClockLetterSpacing: root.cfg_ClockLetterSpacing,
            SysMonFont: root.cfg_SysMonFont,
            SysMonOffsetX: root.cfg_SysMonOffsetX,
            SysMonOffsetY: root.cfg_SysMonOffsetY,
            SysMonBgOpacity: root.cfg_SysMonBgOpacity,
            SysMonBgColor: root.cfg_SysMonBgColor,
            SysMonRadius: root.cfg_SysMonRadius,
            SysMonBorderWidth: root.cfg_SysMonBorderWidth,
            SysMonShowCpu: root.cfg_SysMonShowCpu,
            SysMonShowRam: root.cfg_SysMonShowRam,
            SysMonShowVram: root.cfg_SysMonShowVram,
            SysMonShowBars: root.cfg_SysMonShowBars,
            SysMonIntervalMs: root.cfg_SysMonIntervalMs,
            WeatherFont: root.cfg_WeatherFont,
            WeatherOffsetX: root.cfg_WeatherOffsetX,
            WeatherOffsetY: root.cfg_WeatherOffsetY,
            WeatherBgOpacity: root.cfg_WeatherBgOpacity,
            WeatherBgColor: root.cfg_WeatherBgColor,
            WeatherRadius: root.cfg_WeatherRadius,
            WeatherBorderWidth: root.cfg_WeatherBorderWidth,
            WeatherUseFahrenheit: root.cfg_WeatherUseFahrenheit,
            WeatherShowCity: root.cfg_WeatherShowCity,
            WeatherShowCondition: root.cfg_WeatherShowCondition,
            WeatherShowWind: root.cfg_WeatherShowWind,
            WeatherShowHumidity: root.cfg_WeatherShowHumidity,
            SysMonShowDisks: root.cfg_SysMonShowDisks,
            SysMonDiskPaths: root.cfg_SysMonDiskPaths,
            NetEnabled: root.cfg_NetEnabled,
            NetStyle: root.cfg_NetStyle,
            NetPosition: root.cfg_NetPosition,
            NetScale: root.cfg_NetScale,
            NetOpacity: root.cfg_NetOpacity,
            NetColorMode: root.cfg_NetColorMode,
            NetCustomColor: root.cfg_NetCustomColor,
            NetFont: root.cfg_NetFont,
            NetOffsetX: root.cfg_NetOffsetX,
            NetOffsetY: root.cfg_NetOffsetY,
            NetBgOpacity: root.cfg_NetBgOpacity,
            NetBgColor: root.cfg_NetBgColor,
            NetRadius: root.cfg_NetRadius,
            NetBorderWidth: root.cfg_NetBorderWidth,
            NetInterface: root.cfg_NetInterface,
            NetShowGraph: root.cfg_NetShowGraph,
            NetShowInterface: root.cfg_NetShowInterface,
            NetShowTotal: root.cfg_NetShowTotal,
            NetIntervalMs: root.cfg_NetIntervalMs,
            NetAudioReact: root.cfg_NetAudioReact,
            NetAudioStrength: root.cfg_NetAudioStrength,
            DevEnabled: root.cfg_DevEnabled,
            DevStyle: root.cfg_DevStyle,
            DevPosition: root.cfg_DevPosition,
            DevScale: root.cfg_DevScale,
            DevOpacity: root.cfg_DevOpacity,
            DevColorMode: root.cfg_DevColorMode,
            DevCustomColor: root.cfg_DevCustomColor,
            DevFont: root.cfg_DevFont,
            DevOffsetX: root.cfg_DevOffsetX,
            DevOffsetY: root.cfg_DevOffsetY,
            DevBgOpacity: root.cfg_DevBgOpacity,
            DevBgColor: root.cfg_DevBgColor,
            DevRadius: root.cfg_DevRadius,
            DevBorderWidth: root.cfg_DevBorderWidth,
            DevShowBars: root.cfg_DevShowBars,
            DevShowTimeLeft: root.cfg_DevShowTimeLeft,
            DevShowWhenEmpty: root.cfg_DevShowWhenEmpty,
            DevAudioReact: root.cfg_DevAudioReact,
            DevAudioStrength: root.cfg_DevAudioStrength
        }
    }

    function buildProfileObject() {
        return {
            path: root.cfg_Image.length > 0 ? root.cfg_Image : null,
            fit: root.cfg_FillMode,
            effects: root.cfg_EffectsMask,
            effect_intensity: root.cfg_EffectIntensity,
            speed: root.cfg_PlaybackSpeed,
            overlay_path: root.cfg_OverlaySource.length > 0 ? root.cfg_OverlaySource : null,
            overlay_blend: root.cfg_OverlayBlend,
            overlay_opacity: root.cfg_OverlayOpacity,
            overlay_fit: root.cfg_FillMode,
            audio_reactive: root.cfg_AudioReactive,
            audio_sensitivity: root.cfg_AudioSensitivity,
            eq_opacity: root.cfg_EqOpacity,
            circle_opacity: root.cfg_CircleOpacity,
            viz_apply_effects: root.cfg_VizApplyEffects,
            viz_color_mode: root.cfg_VizColorMode,
            viz_custom_color: root.hexToRgbArray(root.cfg_VizCustomColor),
            circle_x: root.cfg_CircleX,
            circle_y: root.cfg_CircleY,
            circle_scale: root.cfg_CircleScale,
            eq_scale: root.cfg_EqScale,
            circle_style: root.styleIndexFromList(root.circleStyles, root.cfg_CircleStyle),
            eq_style: root.styleIndexFromList(root.eqStyles, root.cfg_EqStyle),
            eq_offset_y: root.cfg_EqOffsetY,
            eq_mirror: root.cfg_EqMirror,
            eq_color_mode: root.cfg_EqColorMode,
            eq_custom_color: root.hexToRgbArray(root.cfg_EqCustomColor),
            ui_config: root.buildUiConfigObject()
        }
    }

    function applyProfileObjectToCfg(p, uiOverride) {
        const ui = (uiOverride && typeof uiOverride === "object") ? uiOverride
                 : (p && p.ui_config && typeof p.ui_config === "object" ? p.ui_config : null)
        if (p) {
            if (p.path) root.cfg_Image = p.path
            if (p.fit) root.cfg_FillMode = p.fit
            if (p.effects !== undefined) root.cfg_EffectsMask = p.effects
            if (p.effect_intensity !== undefined) root.cfg_EffectIntensity = p.effect_intensity
            if (p.speed !== undefined) root.cfg_PlaybackSpeed = p.speed
            root.cfg_OverlaySource = p.overlay_path || ""
            if (p.overlay_blend) root.cfg_OverlayBlend = p.overlay_blend
            if (p.overlay_opacity !== undefined) root.cfg_OverlayOpacity = p.overlay_opacity
            if (p.audio_reactive !== undefined) root.cfg_AudioReactive = p.audio_reactive
            if (p.audio_sensitivity !== undefined) root.cfg_AudioSensitivity = p.audio_sensitivity
            if (p.eq_opacity !== undefined) root.cfg_EqOpacity = p.eq_opacity
            if (p.circle_opacity !== undefined) root.cfg_CircleOpacity = p.circle_opacity
            if (p.viz_apply_effects !== undefined) root.cfg_VizApplyEffects = p.viz_apply_effects
            if (p.viz_color_mode) root.cfg_VizColorMode = p.viz_color_mode
            if (p.viz_custom_color) root.cfg_VizCustomColor = root.rgbArrayToHex(p.viz_custom_color)
            if (p.eq_color_mode) root.cfg_EqColorMode = p.eq_color_mode
            if (p.eq_custom_color) root.cfg_EqCustomColor = root.rgbArrayToHex(p.eq_custom_color)
            if (p.circle_x !== undefined) root.cfg_CircleX = p.circle_x
            if (p.circle_y !== undefined) root.cfg_CircleY = p.circle_y
            if (p.circle_scale !== undefined) root.cfg_CircleScale = p.circle_scale
            if (p.eq_scale !== undefined) root.cfg_EqScale = p.eq_scale
            if (p.circle_style !== undefined && p.circle_style < root.circleStyles.length) {
                root.cfg_CircleStyle = root.circleStyles[p.circle_style].value
            }
            if (p.eq_style !== undefined && p.eq_style < root.eqStyles.length) {
                root.cfg_EqStyle = root.eqStyles[p.eq_style].value
            }
            if (p.eq_offset_y !== undefined) root.cfg_EqOffsetY = p.eq_offset_y
            if (p.eq_mirror !== undefined) root.cfg_EqMirror = p.eq_mirror
        }
        if (ui) {
            // Never allow imported profiles/packs to silently enable arbitrary QML scripts or redirect host devices
            const blockedKeys = {
                CustomWidgetsEnabled: true,
                CustomWidgetsJson: true,
                AudioAlsaMode: true,
                AudioAlsaDevice: true,
                GalleryDir: true,
                PlaylistDir: true
            }
            for (const key in ui) {
                if (blockedKeys[key]) continue
                const propName = "cfg_" + key
                if (root[propName] !== undefined && ui[key] !== null && ui[key] !== undefined) {
                    root[propName] = ui[key]
                }
            }
        }
    }

    function reloadProfiles() {
        try {
            const raw = rwallTools.getProfilesJson()
            if (!raw || raw.length === 0) return
            const data = JSON.parse(raw)
            root.profilesMap = data.profiles || {}
            root.profileNames = Object.keys(root.profilesMap).sort()
            const dn = data.day_night || {}
            root.dnEnabled = !!dn.enabled
            root.dnMorningHour = dn.morning_hour !== undefined ? dn.morning_hour : 6
            root.dnDayHour = dn.day_hour !== undefined ? dn.day_hour : 12
            root.dnEveningHour = dn.evening_hour !== undefined ? dn.evening_hour : 18
            root.dnNightHour = dn.night_hour !== undefined ? dn.night_hour : 22
            root.dnMorning = dn.morning || ""
            root.dnDay = dn.day || ""
            root.dnEvening = dn.evening || ""
            root.dnNight = dn.night || ""
        } catch (e) {
            root.profileStatusMsg = "Помилка читання профілів: " + e
        }
    }

    function saveDayNightSchedule() {
        const sched = {
            enabled: root.dnEnabled,
            morning_hour: root.dnMorningHour,
            day_hour: root.dnDayHour,
            evening_hour: root.dnEveningHour,
            night_hour: root.dnNightHour,
            morning: root.dnMorning.length > 0 ? root.dnMorning : null,
            day: root.dnDay.length > 0 ? root.dnDay : null,
            evening: root.dnEvening.length > 0 ? root.dnEvening : null,
            night: root.dnNight.length > 0 ? root.dnNight : null
        }
        if (rwallTools.setDayNightJson(JSON.stringify(sched))) {
            root.profileStatusMsg = root.dnEnabled
                ? "Розклад «День / Ніч» збережено та активовано"
                : "Розклад «День / Ніч» збережено (вимкнено)"
        }
    }

    function profileSlotOptions() {
        return ["(Не змінювати)"].concat(root.profileNames)
    }

    function profileSlotIndex(val) {
        if (!val) return 0
        const idx = root.profileNames.indexOf(val)
        return idx >= 0 ? idx + 1 : 0
    }

    readonly property var effectSpecs: [
        {
            bit: 1, key: "bw", title: "Чорно-білий",
            subtitle: "Монохром Rec.709 із налаштуванням контрасту та тонування",
            params: [
                { label: "Сила:",      min: 0.0, max: 1.0, step: 0.05, def: 1.0,  unit: "%" },
                { label: "Контраст:",  min: 0.5, max: 2.0, step: 0.05, def: 1.15, unit: "x" },
                { label: "Яскравість:", min: 0.5, max: 1.5, step: 0.05, def: 1.0, unit: "x" },
                { label: "Тон (хол/тепл):", min: -1.0, max: 1.0, step: 0.05, def: 0.0, unit: "sign" }
            ]
        },
        {
            bit: 2, key: "glitch", title: "Цифровий глітч",
            subtitle: "Зсуви смуг, RGB-розшарування, спалахи та scanlines (анімація)",
            params: [
                { label: "Сила:",        min: 0.0, max: 1.0, step: 0.05, def: 1.0, unit: "%" },
                { label: "Частота:",     min: 0.2, max: 3.0, step: 0.1,  def: 1.0, unit: "x" },
                { label: "Зсув RGB:",    min: 0.0, max: 2.5, step: 0.1,  def: 1.0, unit: "x" },
                { label: "Розмір смуг:", min: 0.4, max: 2.5, step: 0.1,  def: 1.0, unit: "x" }
            ]
        },
        {
            bit: 4, key: "film", title: "Плівковий глітч (VHS / Кіноплівка)",
            subtitle: "Зерно 24 FPS, подряпини, пил, мерехтіння та віньєтка (анімація)",
            params: [
                { label: "Сила:",       min: 0.0, max: 1.0, step: 0.05, def: 1.0, unit: "%" },
                { label: "Зерно:",      min: 0.0, max: 2.0, step: 0.1,  def: 1.0, unit: "x" },
                { label: "Подряпини:",  min: 0.0, max: 2.0, step: 0.1,  def: 1.0, unit: "x" },
                { label: "Віньєтка:",   min: 0.0, max: 2.0, step: 0.1,  def: 1.0, unit: "x" }
            ]
        },
        {
            bit: 8, key: "stereo", title: "3D Стереоскопія",
            subtitle: "Red–Cyan 3D анагліф із глибиною та паралаксом",
            params: [
                { label: "Сила:",         min: 0.0, max: 1.0, step: 0.05, def: 1.0, unit: "%" },
                { label: "Глибина 3D:",   min: 0.2, max: 2.5, step: 0.1,  def: 1.0, unit: "x" },
                { label: "Паралакс миші:", min: 0.0, max: 2.0, step: 0.1, def: 1.0, unit: "x" },
                { label: "Насиченість:",  min: 0.0, max: 1.5, step: 0.05, def: 1.0, unit: "%" }
            ]
        },
        {
            bit: 16, key: "crt", title: "ЕЛТ-монітор (CRT)",
            subtitle: "Випуклий кінескоп на весь екран, RGB-решітка, scanlines і блиск скла",
            params: [
                { label: "Сила:",            min: 0.0, max: 1.0, step: 0.05, def: 1.0, unit: "%" },
                { label: "Випуклість:",      min: 0.0, max: 2.0, step: 0.1,  def: 1.0, unit: "x" },
                { label: "Scanlines / RGB:", min: 0.0, max: 2.0, step: 0.1,  def: 1.0, unit: "x" },
                { label: "Аберація / блиск:", min: 0.0, max: 2.0, step: 0.1, def: 1.0, unit: "x" }
            ]
        },
        {
            bit: 32, key: "bloom", title: "Неонове світіння (Bloom)",
            subtitle: "М'яке світіння навколо яскравих ділянок і вогнів",
            params: [
                { label: "Сила:",        min: 0.0, max: 1.0,  step: 0.05, def: 1.0,  unit: "%" },
                { label: "Поріг світла:", min: 0.1, max: 0.90, step: 0.05, def: 0.45, unit: "%" },
                { label: "Радіус:",      min: 0.3, max: 2.5,  step: 0.1,  def: 1.0,  unit: "x" },
                { label: "Насиченість:", min: 0.5, max: 2.0,  step: 0.1,  def: 1.0,  unit: "x" }
            ]
        },
        {
            bit: 64, key: "pixel", title: "Піксель-арт (Pixelate)",
            subtitle: "Ретро-пікселізація з квантуванням палітри та сіткою",
            params: [
                { label: "Сила:",          min: 0.0,  max: 1.0,  step: 0.05, def: 1.0,  unit: "%" },
                { label: "Розмір пікселя:", min: 0.25, max: 2.5, step: 0.05, def: 1.0,  unit: "x" },
                { label: "Рівнів кольору:", min: 4.0,  max: 32.0, step: 1.0, def: 14.0, unit: "int" },
                { label: "Сітка пікселів:", min: 0.0,  max: 1.0,  step: 0.05, def: 0.0, unit: "%" }
            ]
        },
        {
            bit: 128, key: "sepia", title: "Сепія (Вінтаж)",
            subtitle: "Тепла антикварна палітра з контрастом і віньєткою",
            params: [
                { label: "Сила:",     min: 0.0, max: 1.0, step: 0.05, def: 1.0,  unit: "%" },
                { label: "Теплота:",  min: 0.5, max: 1.6, step: 0.05, def: 1.0,  unit: "x" },
                { label: "Контраст:", min: 0.6, max: 1.6, step: 0.05, def: 1.0,  unit: "x" },
                { label: "Віньєтка:", min: 0.0, max: 1.5, step: 0.05, def: 0.35, unit: "%" }
            ]
        },
        {
            bit: 256, key: "neon", title: "Неонові контури (Edge Glow)",
            subtitle: "Виділення границь кіберпанк-неоном із вибором відтінку",
            params: [
                { label: "Сила:",        min: 0.0, max: 1.0, step: 0.05, def: 1.0,  unit: "%" },
                { label: "Чутливість:",  min: 0.3, max: 2.5, step: 0.1,  def: 1.0,  unit: "x" },
                { label: "Відтінок:",    min: 0.0, max: 1.0, step: 0.02, def: 0.0,  unit: "hue", isHue: true, hueBase: 0.51 },
                { label: "Темний фон:",  min: 0.0, max: 1.0, step: 0.05, def: 0.35, unit: "%" }
            ]
        },
        {
            bit: 512, key: "vaporwave", title: "Vaporwave / Синтвейв",
            subtitle: "Неоново-рожеві світла, бірюзові тіні та зсув палітри",
            params: [
                { label: "Сила:",            min: 0.0, max: 1.0, step: 0.05, def: 1.0, unit: "%" },
                { label: "Рожевий акцент:",  min: 0.2, max: 2.0, step: 0.1,  def: 1.0, unit: "x" },
                { label: "Бірюзові тіні:",   min: 0.2, max: 2.0, step: 0.1,  def: 1.0, unit: "x" },
                { label: "Зсув палітри:",    min: 0.0, max: 1.0, step: 0.02, def: 0.0, unit: "hue", isHue: true, hueBase: 0.90 }
            ]
        },
        {
            bit: 1024, key: "rain", title: "Краплі дощу на склі",
            subtitle: "Живі краплі з заломленням шпалери позаду (анімація)",
            params: [
                { label: "Сила:",        min: 0.0, max: 1.0, step: 0.05, def: 1.0, unit: "%" },
                { label: "Швидкість:",   min: 0.2, max: 2.5, step: 0.1,  def: 1.0, unit: "x" },
                { label: "Густота:",     min: 0.4, max: 2.2, step: 0.1,  def: 1.0, unit: "x" },
                { label: "Заломлення:",  min: 0.2, max: 2.5, step: 0.1,  def: 1.0, unit: "x" }
            ]
        },
        {
            bit: 2048, key: "matrix", title: "Матриця (Цифровий дощ)",
            subtitle: "Падаючі символи поверх шпалери з вибором кольору й швидкості (анімація)",
            params: [
                { label: "Сила:",       min: 0.0, max: 1.0, step: 0.05, def: 1.0,  unit: "%" },
                { label: "Швидкість:",  min: 0.2, max: 2.5, step: 0.1,  def: 1.0,  unit: "x" },
                { label: "Щільність:",  min: 0.4, max: 2.0, step: 0.1,  def: 1.0,  unit: "x" },
                { label: "Колір:",      min: 0.0, max: 1.0, step: 0.02, def: 0.33, unit: "hue", isHue: true, hueBase: 0.0 }
            ]
        },
        {
            bit: 4096, key: "thermal", title: "Тепловізор (Thermal)",
            subtitle: "Інфрачервона теплова палітра з контрастом та інверсією",
            params: [
                { label: "Сила:",       min: 0.0,  max: 1.0, step: 0.05, def: 1.0, unit: "%" },
                { label: "Контраст:",   min: 0.5,  max: 2.0, step: 0.05, def: 1.0, unit: "x" },
                { label: "Зсув шкали:", min: -0.4, max: 0.4, step: 0.02, def: 0.0, unit: "sign" },
                { label: "Інверсія:",   min: 0.0,  max: 1.0, step: 0.05, def: 0.0, unit: "%" }
            ]
        },
        {
            bit: 8192, key: "ripple", title: "Водні хвилі (Ripple)",
            subtitle: "Спотворення води, каустики й хвилі від курсора (анімація)",
            params: [
                { label: "Сила:",      min: 0.0, max: 1.0, step: 0.05, def: 1.0, unit: "%" },
                { label: "Швидкість:", min: 0.2, max: 2.5, step: 0.1,  def: 1.0, unit: "x" },
                { label: "Частота:",   min: 0.4, max: 2.5, step: 0.1,  def: 1.0, unit: "x" },
                { label: "Каустики:",  min: 0.0, max: 2.0, step: 0.1,  def: 1.0, unit: "x" }
            ]
        },
        {
            bit: 65536, key: "glints", title: "Бліки (Оптичні спалахи / Lens Flare)",
            subtitle: "Іскристі зоряні бліки, боке та анаморфні оптичні відблиски (анімація + курсор)",
            params: [
                { label: "Сила:",           min: 0.0, max: 1.0, step: 0.05, def: 1.0,  unit: "%" },
                { label: "Кількість:",      min: 0.3, max: 2.5, step: 0.1,  def: 1.0,  unit: "x" },
                { label: "Розмір ореолу:",  min: 0.4, max: 2.2, step: 0.1,  def: 1.0,  unit: "x" },
                { label: "Кольоровий блік:", min: 0.0, max: 1.0, step: 0.05, def: 0.35, unit: "%" }
            ]
        }
    ]

    // ─── Top Navigation Tabs (6 clean categories) ─────────────────────────────
    QQC2.TabBar {
        id: tabBar
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        Layout.preferredWidth: 0
        clip: true

        QQC2.TabButton { text: "Шпалера"; width: implicitWidth }
        QQC2.TabButton { text: "Ефекти";  width: implicitWidth }
        QQC2.TabButton { text: "Аудіо";   width: implicitWidth }
        QQC2.TabButton { text: "Віджети"; width: implicitWidth }
        QQC2.TabButton { text: "Профілі"; width: implicitWidth }
        QQC2.TabButton { text: "Система"; width: implicitWidth }
    }

    // =========================================================================
    // TAB 0: ШПАЛЕРА (Галерея мініатюр, Drag & Drop, Wallpaper Engine, Плейлист)
    // =========================================================================
    FitForm {
        visible: tabBar.currentIndex === 0

        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: "Галерея шпалер та Drag & Drop"
        }

        ColumnLayout {
            Kirigami.FormData.label: "Галерея:"
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            Layout.preferredWidth: 0
            spacing: Kirigami.Units.smallSpacing

            Flow {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                Layout.preferredWidth: 0
                spacing: Kirigami.Units.smallSpacing

                QQC2.TextField {
                    width: Math.min(parent.width, Math.max(160, parent.width - 240))
                    placeholderText: "Пошук за назвою або типом…"
                    text: galleryModel.searchQuery
                    onTextChanged: galleryModel.searchQuery = text
                }

                QQC2.Button {
                    text: galleryModel.favoritesOnly ? "★ Улюблені" : "☆ Улюблені"
                    checkable: true
                    checked: galleryModel.favoritesOnly
                    onToggled: galleryModel.favoritesOnly = checked
                }

                QQC2.Button {
                    text: "Папка…"
                    onClicked: galleryFolderDialog.open()
                }

                QQC2.Button {
                    text: "Steam WE"
                    checkable: true
                    checked: galleryModel.includeWorkshop
                    onClicked: galleryModel.scanWallpaperEngine()
                    QQC2.ToolTip.visible: hovered
                    QQC2.ToolTip.text: "Сканувати локальні відео/фото шпалери зі Steam Workshop (Wallpaper Engine)"
                }
            }

            QQC2.Label {
                visible: galleryModel.workshopStatus.length > 0
                text: galleryModel.workshopStatus
                opacity: 0.78
                font.pointSize: Kirigami.Theme.smallFont.pointSize
            }

            Rectangle {
                id: galleryDropFrame
                Layout.fillWidth: true
                Layout.preferredHeight: Kirigami.Units.gridUnit * 12
                radius: 6
                color: dropArea.containsDrag
                    ? Qt.rgba(Kirigami.Theme.highlightColor.r, Kirigami.Theme.highlightColor.g, Kirigami.Theme.highlightColor.b, 0.16)
                    : Kirigami.Theme.backgroundColor
                border.width: dropArea.containsDrag ? 2 : 1
                border.color: dropArea.containsDrag ? Kirigami.Theme.highlightColor : Kirigami.Theme.disabledTextColor

                DropArea {
                    id: dropArea
                    anchors.fill: parent
                    onDropped: (drop) => {
                        if (drop.hasUrls && drop.urls.length > 0) {
                            const local = root.urlToLocalPath(drop.urls[0])
                            if (local.toLowerCase().endsWith(".rwall")) {
                                const res = JSON.parse(rwallTools.importPack(local, true))
                                if (res.ok) {
                                    root.applyProfileObjectToCfg(res.profile, res.ui_config)
                                    root.reloadProfiles()
                                    root.profileStatusMsg = "Імпортовано тему «" + res.name + "»"
                                }
                            } else {
                                root.cfg_Image = local
                            }
                        }
                    }
                }

                QQC2.ScrollView {
                    anchors.fill: parent
                    anchors.margins: 4
                    clip: true

                    GridView {
                        id: galleryGrid
                        model: galleryModel
                        cellWidth: 136
                        cellHeight: 96
                        boundsBehavior: Flickable.StopAtBounds

                        delegate: Item {
                            width: galleryGrid.cellWidth
                            height: galleryGrid.cellHeight

                            readonly property bool isCurrent: root.cfg_Image === model.path

                            Rectangle {
                                anchors.fill: parent
                                anchors.margins: 4
                                radius: 6
                                clip: true
                                color: Qt.rgba(0.10, 0.11, 0.14, 0.85)
                                border.width: isCurrent ? 2 : 1
                                border.color: isCurrent ? Kirigami.Theme.highlightColor : Qt.rgba(1, 1, 1, 0.12)

                                Image {
                                    anchors.fill: parent
                                    source: model.thumbUrl
                                    fillMode: Image.PreserveAspectCrop
                                    asynchronous: true
                                    cache: true
                                    sourceSize.width: 240
                                    sourceSize.height: 160
                                }

                                QQC2.Label {
                                    anchors.centerIn: parent
                                    visible: model.thumbUrl.length === 0
                                    text: model.mediaType.toUpperCase()
                                    opacity: 0.55
                                    font.bold: true
                                }

                                // Top-left media type badge
                                Rectangle {
                                    anchors.top: parent.top
                                    anchors.left: parent.left
                                    anchors.margins: 4
                                    width: badgeLbl.implicitWidth + 8
                                    height: 16
                                    radius: 3
                                    color: model.isWorkshop ? Qt.rgba(0.12, 0.45, 0.85, 0.88) : Qt.rgba(0, 0, 0, 0.68)
                                    visible: model.mediaType !== "image" || model.isWorkshop

                                    Text {
                                        id: badgeLbl
                                        anchors.centerIn: parent
                                        text: model.isWorkshop ? ("WE " + model.mediaType.toUpperCase()) : model.mediaType.toUpperCase()
                                        color: "#FFFFFF"
                                        font.pixelSize: 9
                                        font.bold: true
                                    }
                                }

                                // Bottom title bar
                                Rectangle {
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.bottom: parent.bottom
                                    height: 20
                                    color: Qt.rgba(0, 0, 0, 0.64)

                                    Text {
                                        anchors.fill: parent
                                        anchors.leftMargin: 5
                                        anchors.rightMargin: 5
                                        verticalAlignment: Text.AlignVCenter
                                        text: model.title
                                        color: "#FFFFFF"
                                        font.pixelSize: 10
                                        elide: Text.ElideRight
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.cfg_Image = model.path
                                }

                                // Top-right favorite star button
                                Rectangle {
                                    anchors.top: parent.top
                                    anchors.right: parent.right
                                    anchors.margins: 4
                                    width: 20
                                    height: 20
                                    radius: 10
                                    color: Qt.rgba(0, 0, 0, 0.62)

                                    Text {
                                        anchors.centerIn: parent
                                        text: model.favorite ? "★" : "☆"
                                        color: model.favorite ? "#FFD54F" : "#DDDDDD"
                                        font.pixelSize: 12
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: (mouse) => {
                                            mouse.accepted = true
                                            galleryModel.toggleFavorite(model.path)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                QQC2.Label {
                    anchors.centerIn: parent
                    visible: galleryModel.totalCount === 0
                    text: "Перетягніть сюди зображення, GIF, відео або .rwall\nабо оберіть папку галереї вище"
                    horizontalAlignment: Text.AlignHCenter
                    opacity: 0.65
                }
            }
        }

        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: "Джерело та відображення"
        }

        FitRow {
            Kirigami.FormData.label: "Файл шпалери:"

            FitTextField {
                text: root.cfg_Image
                placeholderText: "Зображення, GIF, WebP, MP4, WebM… або rwall img <file>"
                onEditingFinished: root.cfg_Image = text
            }

            QQC2.Button {
                text: "Обрати…"
                onClicked: fileDialog.open()
            }

            QQC2.Button {
                text: "✕"
                enabled: root.cfg_Image.length > 0
                onClicked: root.cfg_Image = ""
            }
        }

        FitComboBox {
            Kirigami.FormData.label: "Масштабування:"
            model: root.fillModes
            textRole: "label"
            currentIndex: root.optionIndex(root.fillModes, root.cfg_FillMode)
            onActivated: root.cfg_FillMode = root.fillModes[currentIndex].value
        }

        Flow {
            Kirigami.FormData.label: "Орієнтація:"
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            Layout.preferredWidth: 0
            spacing: Kirigami.Units.smallSpacing

            QQC2.Button {
                text: "⇄ Дзеркало (гор.)"
                checkable: true
                checked: root.cfg_FlipHorizontal
                onToggled: root.cfg_FlipHorizontal = checked
            }

            QQC2.Button {
                text: "⇅ Перевернути (верт.)"
                checkable: true
                checked: root.cfg_FlipVertical
                onToggled: root.cfg_FlipVertical = checked
            }

            QQC2.Button {
                text: "↻ Повернути (" + root.cfg_Rotation + "°)"
                onClicked: root.cfg_Rotation = (root.cfg_Rotation + 90) % 360
            }

            QQC2.Button {
                text: "↺ Скинути"
                visible: root.cfg_FlipHorizontal || root.cfg_FlipVertical || root.cfg_Rotation !== 0
                onClicked: {
                    root.cfg_FlipHorizontal = false
                    root.cfg_FlipVertical = false
                    root.cfg_Rotation = 0
                }
            }
        }

        FitComboBox {
            Kirigami.FormData.label: "Ефект переходу:"
            model: root.transitions
            textRole: "label"
            currentIndex: root.optionIndex(root.transitions, root.cfg_Transition)
            onActivated: root.cfg_Transition = root.transitions[currentIndex].value
        }

        QQC2.SpinBox {
            Kirigami.FormData.label: "Тривалість переходу (мс):"
            enabled: root.cfg_Transition !== "none"
            from: 0
            to: 5000
            stepSize: 50
            value: Math.round(root.cfg_TransitionDuration * 1000)
            onValueModified: root.cfg_TransitionDuration = value / 1000.0
        }

        FitRow {
            Kirigami.FormData.label: "Кут переходу (°):"
            visible: root.cfg_Transition === "wipe" || root.cfg_Transition === "wave"

            FitSlider {
                from: 0.0
                to: 360.0
                stepSize: 5.0
                value: root.cfg_TransitionAngle
                onMoved: root.cfg_TransitionAngle = value
            }

            QQC2.Label {
                Layout.minimumWidth: Kirigami.Units.gridUnit * 3
                horizontalAlignment: Text.AlignRight
                text: Math.round(root.cfg_TransitionAngle) + "°"
            }
        }

        FitRow {
            Kirigami.FormData.label: "Швидкість відео / GIF:"

            FitSlider {
                from: 0.25
                to: 2.0
                stepSize: 0.05
                value: root.cfg_PlaybackSpeed
                onMoved: root.cfg_PlaybackSpeed = value
            }

            QQC2.Label {
                Layout.minimumWidth: Kirigami.Units.gridUnit * 3
                horizontalAlignment: Text.AlignRight
                text: root.cfg_PlaybackSpeed.toFixed(2) + "x"
            }
        }

        FitRow {
            Kirigami.FormData.label: "3D-паралакс миші:"

            FitSlider {
                from: 0.0
                to: 1.0
                stepSize: 0.05
                value: root.cfg_MouseParallax
                onMoved: root.cfg_MouseParallax = value
            }

            QQC2.Label {
                Layout.minimumWidth: Kirigami.Units.gridUnit * 3
                horizontalAlignment: Text.AlignRight
                text: Math.round(root.cfg_MouseParallax * 100) + "%"
            }
        }

        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: "Плейлист / Слайдшоу та тема KDE"
        }

        FitRow {
            Kirigami.FormData.label: "Папка слайдшоу:"

            FitTextField {
                text: root.cfg_PlaylistDir
                placeholderText: "Порожньо = одна шпалера (або rwall playlist <dir>)"
                onEditingFinished: root.cfg_PlaylistDir = text
            }

            QQC2.Button {
                text: "Папка…"
                onClicked: folderDialog.open()
            }

            QQC2.Button {
                text: "✕"
                enabled: root.cfg_PlaylistDir.length > 0
                onClicked: root.cfg_PlaylistDir = ""
            }
        }

        Flow {
            Kirigami.FormData.label: "Інтервал (сек):"
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            Layout.preferredWidth: 0
            spacing: Kirigami.Units.smallSpacing
            enabled: root.cfg_PlaylistDir.length > 0

            QQC2.SpinBox {
                from: 0
                to: 86400
                stepSize: 30
                value: root.cfg_PlaylistInterval
                onValueModified: root.cfg_PlaylistInterval = value
            }

            QQC2.CheckBox {
                text: "Випадковий порядок (Shuffle)"
                checked: root.cfg_PlaylistShuffle
                onToggled: root.cfg_PlaylistShuffle = checked
            }
        }

        WrapCheckBox {
            Kirigami.FormData.label: "Акцент Plasma:"
            text: "Автоматично синхронізувати акцентний колір теми KDE зі шпалерою"
            checked: root.cfg_PaletteSyncPlasma
            onToggled: root.cfg_PaletteSyncPlasma = checked
        }
    }

    // =========================================================================
    // TAB 1: ЕФЕКТИ (GPU-ефекти, накладання з файлу, власний GLSL-шейдер)
    // =========================================================================
    FitForm {
        visible: tabBar.currentIndex === 1

        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: "GPU-ефекти (можна поєднувати будь-які)"
        }

        ColumnLayout {
            Kirigami.FormData.label: "Ефекти:"
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            Layout.preferredWidth: 0
            spacing: Kirigami.Units.smallSpacing

            QQC2.Label {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                Layout.preferredWidth: 0
                text: root.activeVisualSummary() + ((root.cfg_EffectsMask & 81919) !== 0 ? "  (параметри розкрито нижче)" : "")
                font.bold: (root.cfg_EffectsMask & 81919) !== 0
                opacity: (root.cfg_EffectsMask & 81919) !== 0 ? 1.0 : 0.7
                wrapMode: Text.WordWrap
            }

            Flow {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                Layout.preferredWidth: 0
                spacing: Kirigami.Units.smallSpacing

                QQC2.Button { text: "Скинути ефекти"; enabled: (root.cfg_EffectsMask & 81919) !== 0; onClicked: root.applyVisualPreset(0) }
                QQC2.Button { text: "Нуар";       checked: (root.cfg_EffectsMask & 81919) === 5;    onClicked: root.applyVisualPreset(5) }
                QQC2.Button { text: "VHS";        checked: (root.cfg_EffectsMask & 81919) === 22;   onClicked: root.applyVisualPreset(22) }
                QQC2.Button { text: "3D Глітч";   checked: (root.cfg_EffectsMask & 81919) === 10;   onClicked: root.applyVisualPreset(10) }
                QQC2.Button { text: "Кіберпанк";  checked: (root.cfg_EffectsMask & 81919) === 290;  onClicked: root.applyVisualPreset(290) }
                QQC2.Button { text: "Ретро CRT";  checked: (root.cfg_EffectsMask & 81919) === 80;   onClicked: root.applyVisualPreset(80) }
                QQC2.Button { text: "Дощова ніч"; checked: (root.cfg_EffectsMask & 81919) === 1056; onClicked: root.applyVisualPreset(1056) }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                Layout.preferredWidth: 0
                spacing: 4

                Repeater {
                    model: root.effectSpecs
                    delegate: Rectangle {
                        id: fxCard
                        readonly property var spec: modelData
                        readonly property bool active: root.hasEffect(spec.bit)

                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        Layout.preferredWidth: 0
                        implicitHeight: cardCol.implicitHeight + 12
                        radius: 6
                        color: active
                            ? Qt.rgba(Kirigami.Theme.highlightColor.r, Kirigami.Theme.highlightColor.g, Kirigami.Theme.highlightColor.b, 0.10)
                            : Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.03)
                        border.width: 1
                        border.color: active
                            ? Qt.rgba(Kirigami.Theme.highlightColor.r, Kirigami.Theme.highlightColor.g, Kirigami.Theme.highlightColor.b, 0.55)
                            : Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.12)

                        ColumnLayout {
                            id: cardCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: 6
                            spacing: 4

                            RowLayout {
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                spacing: Kirigami.Units.smallSpacing

                                QQC2.CheckBox {
                                    checked: fxCard.active
                                    onToggled: root.toggleEffect(fxCard.spec.bit)
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    Layout.minimumWidth: 0
                                    Layout.preferredWidth: 0
                                    spacing: 0

                                    QQC2.Label {
                                        text: fxCard.spec.title
                                        font.bold: fxCard.active
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                        Layout.minimumWidth: 0
                                        Layout.preferredWidth: 0
                                    }

                                    QQC2.Label {
                                        text: fxCard.spec.subtitle
                                        opacity: 0.72
                                        font.pointSize: Kirigami.Theme.smallFont.pointSize
                                        wrapMode: Text.WordWrap
                                        Layout.fillWidth: true
                                        Layout.minimumWidth: 0
                                        Layout.preferredWidth: 0
                                    }
                                }

                                QQC2.ToolButton {
                                    visible: fxCard.active
                                    checkable: true
                                    checked: root.hasFxAudio(fxCard.spec.bit)
                                    text: "🎵"
                                    opacity: checked ? 1.0 : 0.45
                                    QQC2.ToolTip.visible: hovered
                                    QQC2.ToolTip.text: checked
                                        ? "Реакція цього ефекту на музику (кік/бас) увімкнена — натисніть, щоб вимкнути"
                                        : "Реакція цього ефекту на музику вимкнена — натисніть, щоб увімкнути"
                                    onToggled: root.toggleFxAudio(fxCard.spec.bit)
                                }

                                QQC2.ToolButton {
                                    visible: fxCard.active
                                    text: "↺"
                                    QQC2.ToolTip.visible: hovered
                                    QQC2.ToolTip.text: "Скинути параметри ефекту до стандартних"
                                    onClicked: root.resetFxParams(fxCard.spec)
                                }
                            }

                            // Auto-expanded per-effect 4-parameter tuning panel
                            ColumnLayout {
                                visible: fxCard.active
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                Layout.preferredWidth: 0
                                Layout.leftMargin: Kirigami.Units.gridUnit * 1.2
                                Layout.topMargin: 2
                                spacing: 2

                                Repeater {
                                    model: fxCard.spec.params
                                    delegate: RowLayout {
                                        Layout.fillWidth: true
                                        Layout.minimumWidth: 0
                                        Layout.preferredWidth: 0
                                        spacing: Kirigami.Units.smallSpacing

                                        readonly property var pSpec: modelData
                                        readonly property int pIdx: index
                                        readonly property double curVal: root.getFxParam(fxCard.spec, pIdx)

                                        QQC2.Label {
                                            Layout.preferredWidth: Kirigami.Units.gridUnit * 6.5
                                            Layout.minimumWidth: Kirigami.Units.gridUnit * 5.0
                                            elide: Text.ElideRight
                                            text: pSpec.label
                                            font.pointSize: Kirigami.Theme.smallFont.pointSize
                                            opacity: 0.9
                                        }

                                        Rectangle {
                                            visible: !!pSpec.isHue
                                            width: 14
                                            height: 14
                                            radius: 7
                                            color: root.hueColor((pSpec.hueBase || 0.0) + curVal)
                                            border.width: 1
                                            border.color: Kirigami.Theme.disabledTextColor
                                        }

                                        FitSlider {
                                            id: fxSlider
                                            from: pSpec.min
                                            to: pSpec.max
                                            stepSize: pSpec.step
                                            onMoved: root.setFxParam(fxCard.spec, pIdx, value)

                                            Binding {
                                                target: fxSlider
                                                property: "value"
                                                value: curVal
                                                when: !fxSlider.pressed
                                            }
                                        }

                                        QQC2.Label {
                                            Layout.minimumWidth: Kirigami.Units.gridUnit * 2.8
                                            horizontalAlignment: Text.AlignRight
                                            font.pointSize: Kirigami.Theme.smallFont.pointSize
                                            text: root.formatFxVal(pSpec, curVal)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        FitRow {
            Kirigami.FormData.label: "Загальна сила (майстер):"
            enabled: root.cfg_EffectsMask !== 0

            FitSlider {
                from: 0.0; to: 1.0; stepSize: 0.05
                value: root.cfg_EffectIntensity
                onMoved: root.cfg_EffectIntensity = value
            }

            QQC2.Label {
                Layout.minimumWidth: Kirigami.Units.gridUnit * 3
                horizontalAlignment: Text.AlignRight
                text: Math.round(root.cfg_EffectIntensity * 100) + "%"
            }
        }

        FitRow {
            Kirigami.FormData.label: "3D-паралакс миші:"

            FitSlider {
                from: 0.0; to: 1.0; stepSize: 0.05
                value: root.cfg_MouseParallax
                onMoved: root.cfg_MouseParallax = value
            }

            QQC2.Label {
                Layout.minimumWidth: Kirigami.Units.gridUnit * 3
                horizontalAlignment: Text.AlignRight
                text: Math.round(root.cfg_MouseParallax * 100) + "%"
            }
        }

        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: "Розмиття фону та віньєтка"
        }

        FitComboBox {
            Kirigami.FormData.label: "Розмиття фону:"
            model: root.blurModeOptions
            textRole: "label"
            currentIndex: root.optionIndex(root.blurModeOptions, root.cfg_BlurMode)
            onActivated: root.cfg_BlurMode = root.blurModeOptions[currentIndex].value
        }

        FitRow {
            Kirigami.FormData.label: "Сила розмиття:"
            visible: root.cfg_BlurMode > 0

            FitSlider { from: 0.05; to: 1.0; stepSize: 0.05; value: root.cfg_BlurStrength; onMoved: root.cfg_BlurStrength = value }
            QQC2.Label { Layout.minimumWidth: Kirigami.Units.gridUnit * 3; horizontalAlignment: Text.AlignRight; text: Math.round(root.cfg_BlurStrength * 100) + "%" }
        }

        FitRow {
            Kirigami.FormData.label: "Радіус розмиття:"
            visible: root.cfg_BlurMode > 0

            FitSlider { from: 0.4; to: 3.0; stepSize: 0.1; value: root.cfg_BlurRadius; onMoved: root.cfg_BlurRadius = value }
            QQC2.Label { Layout.minimumWidth: Kirigami.Units.gridUnit * 3; horizontalAlignment: Text.AlignRight; text: root.cfg_BlurRadius.toFixed(1) + "×" }
        }

        WrapCheckBox {
            Kirigami.FormData.label: "Віньєтка:"
            text: "Увімкнути затемнення/рамку по краях екрана (віньєтку)"
            checked: root.cfg_VignetteEnabled
            onToggled: root.cfg_VignetteEnabled = checked
        }

        FitComboBox {
            Kirigami.FormData.label: "Форма віньєтки:"
            visible: root.cfg_VignetteEnabled
            model: root.vignetteModeOptions
            textRole: "label"
            currentIndex: root.optionIndex(root.vignetteModeOptions, root.cfg_VignetteMode)
            onActivated: root.cfg_VignetteMode = root.vignetteModeOptions[currentIndex].value
        }

        FitRow {
            Kirigami.FormData.label: "Сила віньєтки:"
            visible: root.cfg_VignetteEnabled

            FitSlider { from: 0.05; to: 1.0; stepSize: 0.05; value: root.cfg_VignetteStrength; onMoved: root.cfg_VignetteStrength = value }
            QQC2.Label { Layout.minimumWidth: Kirigami.Units.gridUnit * 3; horizontalAlignment: Text.AlignRight; text: Math.round(root.cfg_VignetteStrength * 100) + "%" }
        }

        FitRow {
            Kirigami.FormData.label: "Радіус світлої зони:"
            visible: root.cfg_VignetteEnabled

            FitSlider { from: 0.15; to: 1.15; stepSize: 0.05; value: root.cfg_VignetteRadius; onMoved: root.cfg_VignetteRadius = value }
            QQC2.Label { Layout.minimumWidth: Kirigami.Units.gridUnit * 3; horizontalAlignment: Text.AlignRight; text: Math.round(root.cfg_VignetteRadius * 100) + "%" }
        }

        FitRow {
            Kirigami.FormData.label: "М'якість переходу:"
            visible: root.cfg_VignetteEnabled

            FitSlider { from: 0.05; to: 1.0; stepSize: 0.05; value: root.cfg_VignetteSoftness; onMoved: root.cfg_VignetteSoftness = value }
            QQC2.Label { Layout.minimumWidth: Kirigami.Units.gridUnit * 3; horizontalAlignment: Text.AlignRight; text: Math.round(root.cfg_VignetteSoftness * 100) + "%" }
        }

        FitRow {
            Kirigami.FormData.label: "Колір віньєтки:"
            visible: root.cfg_VignetteEnabled

            Rectangle { width: 24; height: 24; radius: 4; color: root.cfg_VignetteColor; border.width: 1; border.color: Kirigami.Theme.disabledTextColor }
            FitTextField { text: root.cfg_VignetteColor; onEditingFinished: root.cfg_VignetteColor = text }
            QQC2.Button { text: "Палітра…"; onClicked: root.openColorPicker("vignette", root.cfg_VignetteColor) }
        }

        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: "🎵 Реакція GPU-ефектів на музику (Кік / Бас)"
        }

        WrapCheckBox {
            Kirigami.FormData.label: "Аудіо-реакція:"
            text: "Слухати музику через PipeWire (0% CPU/GPU у тиші)"
            checked: root.cfg_AudioReactive
            onToggled: root.cfg_AudioReactive = checked
        }

        FitRow {
            Kirigami.FormData.label: "Сила реакції ефектів:"
            enabled: root.cfg_AudioReactive

            FitSlider {
                from: 0.0; to: 2.0; stepSize: 0.05
                value: root.cfg_FxAudioStrength
                onMoved: root.cfg_FxAudioStrength = value
            }

            QQC2.Label {
                Layout.minimumWidth: Kirigami.Units.gridUnit * 3.5
                horizontalAlignment: Text.AlignRight
                text: Math.round(root.cfg_FxAudioStrength * 100) + "%"
            }
        }

        Flow {
            Kirigami.FormData.label: "Які ефекти реагують:"
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            Layout.preferredWidth: 0
            spacing: Kirigami.Units.smallSpacing
            enabled: root.cfg_AudioReactive

            QQC2.Button {
                text: "Усі 15"
                checked: root.cfg_FxAudioMask === 81919
                onClicked: root.cfg_FxAudioMask = 81919
            }
            QQC2.Button {
                text: "Світло (Неон + Сяйво + Бліки)"
                checked: root.cfg_FxAudioMask === 65824
                onClicked: root.cfg_FxAudioMask = 65824
            }
            QQC2.Button {
                text: "Клуб (Неон + Сяйво + Глітч + 3D)"
                checked: root.cfg_FxAudioMask === 298
                onClicked: root.cfg_FxAudioMask = 298
            }
            QQC2.Button {
                text: "Жодного"
                checked: root.cfg_FxAudioMask === 0
                onClicked: root.cfg_FxAudioMask = 0
            }
        }

        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: "Ефект-накладання з файлу (GIF / Відео / PNG)"
        }

        FitRow {
            Kirigami.FormData.label: "Файл ефекту:"

            FitTextField {
                text: root.cfg_OverlaySource
                placeholderText: "Сніг, іскри, дощ, плівка… (GIF, WebP, MP4, WebM, PNG)"
                onEditingFinished: root.cfg_OverlaySource = text
            }
            QQC2.Button { text: "Обрати…"; onClicked: overlayFileDialog.open() }
            QQC2.Button { text: "✕"; enabled: root.cfg_OverlaySource.length > 0; onClicked: root.cfg_OverlaySource = "" }
        }

        FitComboBox {
            Kirigami.FormData.label: "Режим накладання:"
            enabled: root.cfg_OverlaySource.length > 0
            model: root.blendModes
            textRole: "label"
            currentIndex: root.optionIndex(root.blendModes, root.cfg_OverlayBlend)
            onActivated: root.cfg_OverlayBlend = root.blendModes[currentIndex].value
        }

        FitRow {
            Kirigami.FormData.label: "Прозорість ефекту:"
            enabled: root.cfg_OverlaySource.length > 0

            FitSlider {
                from: 0.0; to: 1.0; stepSize: 0.05
                value: root.cfg_OverlayOpacity
                onMoved: root.cfg_OverlayOpacity = value
            }
            QQC2.Label {
                Layout.minimumWidth: Kirigami.Units.gridUnit * 3
                horizontalAlignment: Text.AlignRight
                text: Math.round(root.cfg_OverlayOpacity * 100) + "%"
            }
        }

        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: "Користувацькі скрипти-шейдери (GLSL / ShaderToy)"
        }

        FitRow {
            Kirigami.FormData.label: "Скрипт із папки:"

            FitComboBox {
                model: root.shaderDropdownModel()
                currentIndex: root.shaderDropdownIndex()
                onActivated: {
                    if (currentIndex === 0) {
                        root.selectUserShaderPath("")
                    } else if (currentIndex - 1 < root.userShadersList.length) {
                        root.selectUserShaderPath(root.userShadersList[currentIndex - 1].path)
                    }
                }
            }
            QQC2.Button {
                text: "✕"
                enabled: root.cfg_CustomShader.length > 0
                onClicked: root.selectUserShaderPath("")
                QQC2.ToolTip.visible: hovered
                QQC2.ToolTip.text: "Повернутися до вбудованого шейдера RWall"
            }
        }

        FitRow {
            Kirigami.FormData.label: "Файл (.glsl/.frag/.qsb):"

            FitTextField {
                text: root.cfg_CustomShader
                placeholderText: "Порожньо = вбудований (~/.config/rwall/shaders/*.glsl)"
                onEditingFinished: root.selectUserShaderPath(text)
            }
            QQC2.Button { text: "Обрати…"; onClicked: shaderFileDialog.open() }
        }

        Flow {
            Kirigami.FormData.label: "Скрипти:"
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            Layout.preferredWidth: 0
            spacing: Kirigami.Units.smallSpacing

            QQC2.Button {
                text: "Встановити приклади"
                onClicked: root.installStarterScripts()
            }
            QQC2.Button {
                text: "Папка shaders/"
                onClicked: rwallTools.openFolderInFileManager(rwallTools.userShadersDir())
            }
            QQC2.Button {
                text: "Оновити список"
                onClicked: root.reloadUserScripts()
            }
        }

        QQC2.Label {
            Kirigami.FormData.label: ""
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            wrapMode: Text.WordWrap
            visible: root.scriptStatusMsg.length > 0
            font.pixelSize: Math.max(10, Kirigami.Theme.smallFont.pixelSize)
            color: Kirigami.Theme.positiveTextColor
            text: root.scriptStatusMsg
        }

        QQC2.Label {
            Kirigami.FormData.label: ""
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            wrapMode: Text.WordWrap
            visible: root.cfg_CustomShader.length > 0 && root.activeShaderMeta.description && root.activeShaderMeta.description.length > 0
            opacity: 0.80
            font.pixelSize: Math.max(10, Kirigami.Theme.smallFont.pixelSize)
            text: root.activeShaderMeta.description || ""
        }

        ColumnLayout {
            Kirigami.FormData.label: "Параметри скрипта:"
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            Layout.preferredWidth: 0
            spacing: Kirigami.Units.smallSpacing
            visible: root.cfg_CustomShader.length > 0 && root.activeShaderMeta.params && root.activeShaderMeta.params.length > 0

            Repeater {
                model: root.activeShaderMeta.params || []

                RowLayout {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    spacing: Kirigami.Units.smallSpacing

                    QQC2.Label {
                        Layout.preferredWidth: Kirigami.Units.gridUnit * 8
                        elide: Text.ElideRight
                        text: modelData.label + ":"
                    }

                    FitSlider {
                        from: Number(modelData.min)
                        to: Number(modelData.max)
                        stepSize: Math.max(0.01, (Number(modelData.max) - Number(modelData.min)) / 100.0)
                        value: root.activeShaderParamValues[index] !== undefined
                            ? Number(root.activeShaderParamValues[index])
                            : Number(modelData.def)
                        onMoved: root.setCustomShaderParam(index, value)
                    }

                    QQC2.Label {
                        Layout.minimumWidth: 44
                        horizontalAlignment: Text.AlignRight
                        text: Number(
                            root.activeShaderParamValues[index] !== undefined
                                ? root.activeShaderParamValues[index]
                                : modelData.def
                        ).toFixed(2)
                    }
                }
            }

            QQC2.Button {
                flat: true
                text: "Скинути параметри скрипта за замовчуванням"
                onClicked: root.refreshActiveShaderMeta(true)
            }
        }

        QQC2.Label {
            Kirigami.FormData.label: ""
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            wrapMode: Text.WordWrap
            opacity: 0.72
            font.pixelSize: Math.max(10, Kirigami.Theme.smallFont.pixelSize)
            text: "Підказка: створіть .glsl файл із функцією vec3 rwallMain(vec2 uv, vec3 bg) та коментарями // @param — повзунки з'являться автоматично (див. SCRIPTING.md)."
        }
    }

    // =========================================================================
    // TAB 2: АУДІО ТА MPRIS
    // =========================================================================
    FitForm {
        visible: tabBar.currentIndex === 2

        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: "Атмосферний аудіо-трек (дощ, ліс, вогонь, фонові звуки)"
        }

        WrapCheckBox {
            Kirigami.FormData.label: "Атмосфера:"
            text: "Відтворювати зациклений фоновий трек атмосфери поверх робочого столу"
            checked: root.cfg_AmbientEnabled
            onToggled: root.cfg_AmbientEnabled = checked
        }

        FitRow {
            Kirigami.FormData.label: "Трек із папки:"
            visible: root.cfg_AmbientEnabled || root.cfg_AmbientSource.length > 0

            FitComboBox {
                model: root.ambientDropdownModel()
                currentIndex: root.ambientDropdownIndex()
                onActivated: {
                    if (currentIndex === 0) {
                        root.cfg_AmbientSource = ""
                    } else if (currentIndex - 1 < root.userAmbientTracksList.length) {
                        root.cfg_AmbientSource = root.userAmbientTracksList[currentIndex - 1].path
                        root.cfg_AmbientEnabled = true
                    }
                }
            }
            QQC2.Button {
                text: "✕"
                enabled: root.cfg_AmbientSource.length > 0
                onClicked: {
                    root.cfg_AmbientSource = ""
                    root.cfg_AmbientEnabled = false
                }
                QQC2.ToolTip.visible: hovered
                QQC2.ToolTip.text: "Прибрати атмосферний трек"
            }
        }

        FitRow {
            Kirigami.FormData.label: "Аудіофайл:"
            visible: root.cfg_AmbientEnabled || root.cfg_AmbientSource.length > 0

            FitTextField {
                text: root.cfg_AmbientSource
                placeholderText: "Оберіть .mp3 / .ogg / .opus / .flac / .wav (~/.config/rwall/ambient/)"
                onEditingFinished: root.cfg_AmbientSource = text
            }
            QQC2.Button {
                text: "Обрати…"
                onClicked: ambientFileDialog.open()
            }
        }

        Flow {
            Kirigami.FormData.label: "Керування:"
            visible: root.cfg_AmbientEnabled || root.cfg_AmbientSource.length > 0
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            Layout.preferredWidth: 0
            spacing: Kirigami.Units.smallSpacing

            QQC2.Button {
                text: "Папка ambient/"
                onClicked: rwallTools.openFolderInFileManager(rwallTools.userAmbientDir())
            }
            QQC2.Button {
                text: "Оновити список"
                onClicked: root.reloadUserScripts()
            }
        }

        FitRow {
            Kirigami.FormData.label: "Гучність:"
            visible: root.cfg_AmbientEnabled

            FitSlider {
                from: 0.0; to: 1.0; stepSize: 0.02
                value: root.cfg_AmbientVolume
                onMoved: root.cfg_AmbientVolume = value
            }
            QQC2.Label {
                Layout.minimumWidth: Kirigami.Units.gridUnit * 3
                horizontalAlignment: Text.AlignRight
                text: Math.round(root.cfg_AmbientVolume * 100) + "%"
            }
        }

        FitComboBox {
            Kirigami.FormData.label: "Під час музики / відео:"
            visible: root.cfg_AmbientEnabled
            model: root.ambientMediaBehaviorOptions
            textRole: "label"
            currentIndex: root.optionIndex(root.ambientMediaBehaviorOptions, root.cfg_AmbientMediaBehavior)
            onActivated: root.cfg_AmbientMediaBehavior = root.ambientMediaBehaviorOptions[currentIndex].value
        }

        WrapCheckBox {
            Kirigami.FormData.label: "Автопауза:"
            visible: root.cfg_AmbientEnabled
            text: "Ставити атмосферу на паузу разом зі шпалерами (ігри, повноекранний режим, блокування)"
            checked: root.cfg_AmbientPauseOnWallpaperPause
            onToggled: root.cfg_AmbientPauseOnWallpaperPause = checked
        }

        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: "Загальне захоплення звуку (PipeWire / PulseAudio / ALSA)"
        }

        WrapCheckBox {
            Kirigami.FormData.label: "Аудіо-реакція:"
            text: "Слухати системний звук (16-смуговий FFT + Auto-Gain)"
            checked: root.cfg_AudioReactive
            onToggled: root.cfg_AudioReactive = checked
        }

        WrapCheckBox {
            Kirigami.FormData.label: "ALSA архітектура:"
            text: "Використовувати окремий ланцюжок ALSA (arecord / snd-aloop / FIFO) замість PipeWire та PulseAudio"
            checked: root.cfg_AudioAlsaMode
            onToggled: root.cfg_AudioAlsaMode = checked
        }

        FitRow {
            Kirigami.FormData.label: "Пристрій ALSA / FIFO:"
            visible: root.cfg_AudioAlsaMode

            FitTextField {
                text: root.cfg_AudioAlsaDevice
                placeholderText: "Авто (Loopback → default), або plughw:Loopback,1,0 / /tmp/mpd.fifo"
                onEditingFinished: root.cfg_AudioAlsaDevice = text
            }

            QQC2.Button {
                text: "Loopback"
                onClicked: root.cfg_AudioAlsaDevice = "plughw:Loopback,1,0"
                QQC2.ToolTip.visible: hovered
                QQC2.ToolTip.text: "Ядерний ALSA loopback (modprobe snd-aloop)"
            }

            QQC2.Button {
                text: "✕"
                enabled: root.cfg_AudioAlsaDevice.length > 0
                onClicked: root.cfg_AudioAlsaDevice = ""
            }
        }

        FitRow {
            Kirigami.FormData.label: "Чутливість аудіо:"
            enabled: root.cfg_AudioReactive

            FitSlider {
                from: 0.2; to: 4.0; stepSize: 0.1
                value: root.cfg_AudioSensitivity
                onMoved: root.cfg_AudioSensitivity = value
            }
            QQC2.Label {
                Layout.minimumWidth: Kirigami.Units.gridUnit * 3
                horizontalAlignment: Text.AlignRight
                text: root.cfg_AudioSensitivity.toFixed(1) + "x"
            }
        }

        WrapCheckBox {
            Kirigami.FormData.label: "Ефекти на візуалізатор:"
            text: "Накладати GPU-ефекти (глітч, 3D-стерео, bloom, CRT…) на еквалайзер і круг"
            enabled: root.hasEffect(16384) || root.hasEffect(32768)
            checked: root.cfg_VizApplyEffects
            onToggled: root.cfg_VizApplyEffects = checked
        }

        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: "Нижній еквалайзер (13 стилів)"
        }

        WrapCheckBox {
            Kirigami.FormData.label: "Увімкнути:"
            text: "Показувати еквалайзер по нижній кромці екрана при музиці"
            checked: root.hasEffect(16384)
            onToggled: {
                root.toggleEffect(16384)
                if (root.hasEffect(16384)) root.cfg_AudioReactive = true
            }
        }

        FitComboBox {
            Kirigami.FormData.label: "Стиль еквалайзера:"
            enabled: root.hasEffect(16384)
            model: root.eqStyles
            textRole: "label"
            currentIndex: root.optionIndex(root.eqStyles, root.cfg_EqStyle)
            onActivated: root.cfg_EqStyle = root.eqStyles[currentIndex].value
        }

        FitComboBox {
            Kirigami.FormData.label: "Колір еквалайзера:"
            enabled: root.hasEffect(16384)
            model: root.vizColorModes
            textRole: "label"
            currentIndex: root.optionIndex(root.vizColorModes, root.cfg_EqColorMode)
            onActivated: root.cfg_EqColorMode = root.vizColorModes[currentIndex].value
        }

        FitRow {
            Kirigami.FormData.label: "Колір EQ (#HEX):"
            visible: root.hasEffect(16384) && root.cfg_EqColorMode === "custom"

            Rectangle { width: 24; height: 24; radius: 4; color: root.cfg_EqCustomColor; border.width: 1; border.color: Kirigami.Theme.disabledTextColor }
            FitTextField { text: root.cfg_EqCustomColor; placeholderText: "#59D9FF"; onEditingFinished: root.cfg_EqCustomColor = text }
            QQC2.Button { text: "Палітра…"; onClicked: root.openColorPicker("eq", root.cfg_EqCustomColor) }
        }

        FitRow {
            Kirigami.FormData.label: "Висота:"
            enabled: root.hasEffect(16384)

            FitSlider { from: 0.3; to: 3.0; stepSize: 0.1; value: root.cfg_EqScale; onMoved: root.cfg_EqScale = value }
            QQC2.Label { Layout.minimumWidth: Kirigami.Units.gridUnit * 3; horizontalAlignment: Text.AlignRight; text: Math.round(root.cfg_EqScale * 100) + "%" }
        }

        FitRow {
            Kirigami.FormData.label: "Прозорість:"
            enabled: root.hasEffect(16384)

            FitSlider { from: 0.0; to: 1.0; stepSize: 0.05; value: root.cfg_EqOpacity; onMoved: root.cfg_EqOpacity = value }
            QQC2.Label { Layout.minimumWidth: Kirigami.Units.gridUnit * 3; horizontalAlignment: Text.AlignRight; text: Math.round(root.cfg_EqOpacity * 100) + "%" }
        }

        FitRow {
            Kirigami.FormData.label: "Відступ знизу:"
            enabled: root.hasEffect(16384)

            FitSlider { from: 0; to: 120; stepSize: 2; value: root.cfg_EqOffsetY; onMoved: root.cfg_EqOffsetY = value }
            QQC2.Label { Layout.minimumWidth: Kirigami.Units.gridUnit * 3; horizontalAlignment: Text.AlignRight; text: Math.round(root.cfg_EqOffsetY) + " px" }
            QQC2.Button { text: "Над панеллю"; onClicked: root.cfg_EqOffsetY = 46 }
        }

        WrapCheckBox {
            Kirigami.FormData.label: "Дзеркало:"
            text: "Симетрично від центру (баси в центрі, баланс по краях)"
            enabled: root.hasEffect(16384)
            checked: root.cfg_EqMirror
            onToggled: root.cfg_EqMirror = checked
        }

        FitRow {
            Kirigami.FormData.label: "Щільність смуг:"
            enabled: root.hasEffect(16384)

            FitSlider { from: 0.5; to: 2.0; stepSize: 0.1; value: root.cfg_EqDensity; onMoved: root.cfg_EqDensity = value }
            QQC2.Label { Layout.minimumWidth: Kirigami.Units.gridUnit * 3; horizontalAlignment: Text.AlignRight; text: Math.round(root.cfg_EqDensity * 100) + "%" }
        }

        FitRow {
            Kirigami.FormData.label: "Товщина стовпчиків:"
            enabled: root.hasEffect(16384)

            FitSlider { from: 0.4; to: 1.8; stepSize: 0.05; value: root.cfg_EqBarWidth; onMoved: root.cfg_EqBarWidth = value }
            QQC2.Label { Layout.minimumWidth: Kirigami.Units.gridUnit * 3; horizontalAlignment: Text.AlignRight; text: Math.round(root.cfg_EqBarWidth * 100) + "%" }
        }

        FitRow {
            Kirigami.FormData.label: "Світіння (Glow):"
            enabled: root.hasEffect(16384)

            FitSlider { from: 0.0; to: 2.2; stepSize: 0.1; value: root.cfg_EqGlow; onMoved: root.cfg_EqGlow = value }
            QQC2.Label { Layout.minimumWidth: Kirigami.Units.gridUnit * 3; horizontalAlignment: Text.AlignRight; text: Math.round(root.cfg_EqGlow * 100) + "%" }
        }

        WrapCheckBox {
            Kirigami.FormData.label: "Падаючі піки:"
            text: "Показувати верхні індикатори піків (Peak Hold)"
            enabled: root.hasEffect(16384)
            checked: root.cfg_EqShowPeaks
            onToggled: root.cfg_EqShowPeaks = checked
        }

        // ─── Live Equalizer Shape Constructor + Presets ───
        QQC2.Frame {
            Kirigami.FormData.label: "Форма еквалайзера:"
            enabled: root.hasEffect(16384)
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            Layout.preferredWidth: 0
            padding: 8

            ColumnLayout {
                anchors.fill: parent
                spacing: 6

                // Live miniature curve preview
                Rectangle {
                    Layout.fillWidth: true
                    height: 54
                    radius: 6
                    color: Qt.rgba(0.05, 0.07, 0.12, 0.65)
                    border.width: 1
                    border.color: Qt.rgba(1, 1, 1, 0.14)

                    Canvas {
                        id: eqShapePreview
                        anchors.fill: parent
                        anchors.margins: 4
                        property int pMode: root.cfg_EqShapeMode
                        property double pCurve: root.cfg_EqCurve
                        property double pTilt: root.cfg_EqTilt
                        property double pWidth: root.cfg_EqWidth
                        property double pOffX: root.cfg_EqOffsetX
                        onPModeChanged: requestPaint()
                        onPCurveChanged: requestPaint()
                        onPTiltChanged: requestPaint()
                        onPWidthChanged: requestPaint()
                        onPOffXChanged: requestPaint()
                        Component.onCompleted: requestPaint()

                        onPaint: {
                            const ctx = getContext("2d")
                            ctx.clearRect(0, 0, width, height)
                            const n = 26
                            const tiltRad = pTilt * Math.PI / 180.0
                            const ct = Math.cos(tiltRad), st = Math.sin(tiltRad)
                            const cx = width * (0.5 + pOffX * 0.75)
                            const cy = height * 0.72
                            const span = width * 0.84 * pWidth

                            ctx.lineWidth = 2
                            for (let i = 0; i < n; ++i) {
                                const nx = (i + 0.5) / n
                                const u = nx * 2.0 - 1.0
                                let lift = 0.0
                                let pScale = 1.0
                                if (pMode === 0) lift = (1.0 - u * u) * pCurve * 16.0
                                else if (pMode === 1) lift = (1.0 - Math.abs(u)) * pCurve * 18.0
                                else if (pMode === 2) lift = Math.sin(u * Math.PI) * pCurve * 11.0
                                else if (pMode === 3) {
                                    const z = Math.max(0.35, Math.min(2.2, 1.0 + u * pCurve * 0.55))
                                    pScale = 1.0 / z
                                    lift = (1.0 - z) * 6.0
                                } else {
                                    const zt = Math.abs(((nx * 3.0) % 1.0) * 2.0 - 1.0)
                                    lift = (zt - 0.5) * pCurve * 14.0
                                }
                                const lx = u * span * 0.5
                                const ly = -lift
                                const rx = cx + lx * ct - ly * st
                                const ry = cy + lx * st + ly * ct
                                const barH = (7.0 + Math.abs(Math.sin(i * 0.85)) * 13.0) * Math.min(1.5, pScale)
                                ctx.strokeStyle = Qt.hsla(0.54 + nx * 0.16, 0.85, 0.65, 0.9)
                                ctx.beginPath()
                                ctx.moveTo(rx, ry)
                                ctx.lineTo(rx - st * (-barH), ry + ct * (-barH))
                                ctx.stroke()
                            }
                        }
                    }
                }

                // Built-in standard presets (cannot be deleted in GUI)
                Flow {
                    Layout.fillWidth: true
                    spacing: 4
                    Repeater {
                        model: root.builtinEqShapePresets
                        QQC2.Button {
                            text: modelData.name
                            font.pixelSize: Math.max(10, Kirigami.Theme.smallFont.pixelSize)
                            topPadding: 3; bottomPadding: 3; leftPadding: 8; rightPadding: 8
                            onClicked: root.applyEqShapePreset(modelData.data)
                        }
                    }
                }

                // User custom presets (each has a delete '✕' button)
                Flow {
                    Layout.fillWidth: true
                    spacing: 4
                    visible: root.userEqShapePresets.length > 0
                    Repeater {
                        model: root.userEqShapePresets
                        RowLayout {
                            spacing: 1
                            QQC2.Button {
                                text: "★ " + modelData.name
                                font.pixelSize: Math.max(10, Kirigami.Theme.smallFont.pixelSize)
                                topPadding: 3; bottomPadding: 3; leftPadding: 8; rightPadding: 6
                                onClicked: root.applyEqShapePreset(modelData.data)
                            }
                            QQC2.Button {
                                text: "✕"
                                font.pixelSize: Math.max(9, Kirigami.Theme.smallFont.pixelSize - 1)
                                topPadding: 3; bottomPadding: 3; leftPadding: 5; rightPadding: 5
                                onClicked: root.deleteUserEqShapePreset(modelData.name)
                                QQC2.ToolTip.visible: hovered
                                QQC2.ToolTip.text: "Видалити власний пресет «" + modelData.name + "»"
                            }
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 4
                    FitTextField {
                        id: newEqPresetName
                        placeholderText: "Назва власного пресету форми…"
                    }
                    QQC2.Button {
                        text: "+ Зберегти"
                        enabled: newEqPresetName.text.trim().length > 0
                        onClicked: {
                            if (root.saveCurrentEqShapePreset(newEqPresetName.text)) {
                                newEqPresetName.text = ""
                            }
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    QQC2.Label { Layout.preferredWidth: Kirigami.Units.gridUnit * 6; text: "Викривлення:" }
                    FitComboBox {
                        model: root.eqShapeModeOptions
                        textRole: "label"
                        currentIndex: root.optionIndex(root.eqShapeModeOptions, root.cfg_EqShapeMode)
                        onActivated: root.cfg_EqShapeMode = root.eqShapeModeOptions[currentIndex].value
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    QQC2.Label { Layout.preferredWidth: Kirigami.Units.gridUnit * 6; text: "Сила вигину:" }
                    FitSlider { from: -1.0; to: 1.0; stepSize: 0.05; value: root.cfg_EqCurve; onMoved: root.cfg_EqCurve = value }
                    QQC2.Label { Layout.minimumWidth: 42; horizontalAlignment: Text.AlignRight; text: (root.cfg_EqCurve >= 0 ? "+" : "") + Math.round(root.cfg_EqCurve * 100) + "%" }
                    QQC2.Button { text: "0"; topPadding: 2; bottomPadding: 2; onClicked: root.cfg_EqCurve = 0.0 }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    QQC2.Label { Layout.preferredWidth: Kirigami.Units.gridUnit * 6; text: "Кут нахилу:" }
                    FitSlider { from: -45; to: 45; stepSize: 1; value: root.cfg_EqTilt; onMoved: root.cfg_EqTilt = Math.round(value) }
                    QQC2.Label { Layout.minimumWidth: 42; horizontalAlignment: Text.AlignRight; text: (root.cfg_EqTilt >= 0 ? "+" : "") + Math.round(root.cfg_EqTilt) + "°" }
                    QQC2.Button { text: "0°"; topPadding: 2; bottomPadding: 2; onClicked: root.cfg_EqTilt = 0.0 }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    QQC2.Label { Layout.preferredWidth: Kirigami.Units.gridUnit * 6; text: "Ширина:" }
                    FitSlider { from: 0.25; to: 1.0; stepSize: 0.02; value: root.cfg_EqWidth; onMoved: root.cfg_EqWidth = value }
                    QQC2.Label { Layout.minimumWidth: 42; horizontalAlignment: Text.AlignRight; text: Math.round(root.cfg_EqWidth * 100) + "%" }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    QQC2.Label { Layout.preferredWidth: Kirigami.Units.gridUnit * 6; text: "Зсув по X:" }
                    FitSlider { from: -0.45; to: 0.45; stepSize: 0.01; value: root.cfg_EqOffsetX; onMoved: root.cfg_EqOffsetX = value }
                    QQC2.Label { Layout.minimumWidth: 42; horizontalAlignment: Text.AlignRight; text: (root.cfg_EqOffsetX >= 0 ? "+" : "") + Math.round(root.cfg_EqOffsetX * 100) + "%" }
                    QQC2.Button { text: "0"; topPadding: 2; bottomPadding: 2; onClicked: root.cfg_EqOffsetX = 0.0 }
                }
            }
        }

        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: "Аудіо-круг (12 стилів)"
        }

        WrapCheckBox {
            Kirigami.FormData.label: "Увімкнути:"
            text: "Показувати пульсуючий аудіо-круг при музиці"
            checked: root.hasEffect(32768)
            onToggled: {
                root.toggleEffect(32768)
                if (root.hasEffect(32768)) root.cfg_AudioReactive = true
            }
        }

        FitComboBox {
            Kirigami.FormData.label: "Стиль круга:"
            enabled: root.hasEffect(32768)
            model: root.circleStyles
            textRole: "label"
            currentIndex: root.optionIndex(root.circleStyles, root.cfg_CircleStyle)
            onActivated: root.cfg_CircleStyle = root.circleStyles[currentIndex].value
        }

        FitComboBox {
            Kirigami.FormData.label: "Колір круга:"
            enabled: root.hasEffect(32768)
            model: root.vizColorModes
            textRole: "label"
            currentIndex: root.optionIndex(root.vizColorModes, root.cfg_VizColorMode)
            onActivated: root.cfg_VizColorMode = root.vizColorModes[currentIndex].value
        }

        FitRow {
            Kirigami.FormData.label: "Колір круга (#HEX):"
            visible: root.hasEffect(32768) && root.cfg_VizColorMode === "custom"

            Rectangle { width: 24; height: 24; radius: 4; color: root.cfg_VizCustomColor; border.width: 1; border.color: Kirigami.Theme.disabledTextColor }
            FitTextField { text: root.cfg_VizCustomColor; placeholderText: "#59D9FF"; onEditingFinished: root.cfg_VizCustomColor = text }
            QQC2.Button { text: "Палітра…"; onClicked: root.openColorPicker("circle", root.cfg_VizCustomColor) }
        }

        FitRow {
            Kirigami.FormData.label: "Розмір:"
            enabled: root.hasEffect(32768)

            FitSlider { from: 0.45; to: 1.80; stepSize: 0.05; value: root.cfg_CircleScale; onMoved: root.cfg_CircleScale = value }
            QQC2.Label { Layout.minimumWidth: Kirigami.Units.gridUnit * 3; horizontalAlignment: Text.AlignRight; text: Math.round(root.cfg_CircleScale * 100) + "%" }
        }

        FitRow {
            Kirigami.FormData.label: "Прозорість:"
            enabled: root.hasEffect(32768)

            FitSlider { from: 0.0; to: 1.0; stepSize: 0.05; value: root.cfg_CircleOpacity; onMoved: root.cfg_CircleOpacity = value }
            QQC2.Label { Layout.minimumWidth: Kirigami.Units.gridUnit * 3; horizontalAlignment: Text.AlignRight; text: Math.round(root.cfg_CircleOpacity * 100) + "%" }
        }

        FitRow {
            Kirigami.FormData.label: "Позиція (X / Y):"
            enabled: root.hasEffect(32768)

            FitSlider { from: 0.10; to: 0.90; stepSize: 0.02; value: root.cfg_CircleX; onMoved: root.cfg_CircleX = value }
            FitSlider { from: 0.10; to: 0.90; stepSize: 0.02; value: root.cfg_CircleY; onMoved: root.cfg_CircleY = value }
            QQC2.Button { text: "Центр"; onClicked: { root.cfg_CircleX = 0.5; root.cfg_CircleY = 0.5 } }
        }

        FitRow {
            Kirigami.FormData.label: "Сила деформації / хвиль:"
            enabled: root.hasEffect(32768)

            FitSlider { from: 0.2; to: 2.5; stepSize: 0.05; value: root.cfg_CircleAmp; onMoved: root.cfg_CircleAmp = value }
            QQC2.Label { Layout.minimumWidth: Kirigami.Units.gridUnit * 3; horizontalAlignment: Text.AlignRight; text: Math.round(root.cfg_CircleAmp * 100) + "%" }
        }

        FitRow {
            Kirigami.FormData.label: "Швидкість обертання:"
            enabled: root.hasEffect(32768)

            FitSlider { from: -2.0; to: 2.0; stepSize: 0.05; value: root.cfg_CircleRotSpeed; onMoved: root.cfg_CircleRotSpeed = value }
            QQC2.Label {
                Layout.minimumWidth: Kirigami.Units.gridUnit * 3
                horizontalAlignment: Text.AlignRight
                text: (root.cfg_CircleRotSpeed >= 0 ? "+" : "") + root.cfg_CircleRotSpeed.toFixed(2) + "x"
            }
            QQC2.Button { text: "0"; onClicked: root.cfg_CircleRotSpeed = 0.0 }
        }

        FitRow {
            Kirigami.FormData.label: "Товщина ліній / променів:"
            enabled: root.hasEffect(32768)

            FitSlider { from: 0.4; to: 2.2; stepSize: 0.05; value: root.cfg_CircleThickness; onMoved: root.cfg_CircleThickness = value }
            QQC2.Label { Layout.minimumWidth: Kirigami.Units.gridUnit * 3; horizontalAlignment: Text.AlignRight; text: Math.round(root.cfg_CircleThickness * 100) + "%" }
        }

        FitRow {
            Kirigami.FormData.label: "Світіння (Glow):"
            enabled: root.hasEffect(32768)

            FitSlider { from: 0.0; to: 2.2; stepSize: 0.1; value: root.cfg_CircleGlow; onMoved: root.cfg_CircleGlow = value }
            QQC2.Label { Layout.minimumWidth: Kirigami.Units.gridUnit * 3; horizontalAlignment: Text.AlignRight; text: Math.round(root.cfg_CircleGlow * 100) + "%" }
        }

        // ─── Live Circle Shape Constructor (Polygon / Star / Oval Morphing) + Presets ───
        QQC2.Frame {
            Kirigami.FormData.label: "Форма кола:"
            enabled: root.hasEffect(32768)
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            Layout.preferredWidth: 0
            padding: 8

            ColumnLayout {
                anchors.fill: parent
                spacing: 6

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    // Live miniature shape contour preview
                    Rectangle {
                        Layout.preferredWidth: 74
                        Layout.preferredHeight: 74
                        radius: 8
                        color: Qt.rgba(0.05, 0.07, 0.12, 0.65)
                        border.width: 1
                        border.color: Qt.rgba(1, 1, 1, 0.14)

                        Canvas {
                            id: circleShapePreview
                            anchors.fill: parent
                            anchors.margins: 4
                            property int pSides: root.cfg_CircleSides
                            property double pMorph: root.cfg_CircleMorph
                            property double pAspect: root.cfg_CircleAspect
                            property double pAngle: root.cfg_CircleAngle
                            onPSidesChanged: requestPaint()
                            onPMorphChanged: requestPaint()
                            onPAspectChanged: requestPaint()
                            onPAngleChanged: requestPaint()
                            Component.onCompleted: requestPaint()

                            onPaint: {
                                const ctx = getContext("2d")
                                ctx.clearRect(0, 0, width, height)
                                const cx = width * 0.5
                                const cy = height * 0.5
                                const baseR = Math.min(width, height) * 0.34
                                const sides = Math.max(3, Math.min(12, pSides))
                                const sector = (2.0 * Math.PI) / sides
                                const cosHalf = Math.cos(sector * 0.5)
                                const rotRad = pAngle * Math.PI / 180.0
                                const ca = Math.cos(rotRad), sa = Math.sin(rotRad)
                                const asp = Math.max(0.4, Math.min(2.2, pAspect))
                                const normAsp = asp > 1.0 ? (1.0 / Math.sqrt(asp)) : Math.sqrt(asp)

                                ctx.beginPath()
                                const steps = 96
                                for (let i = 0; i <= steps; ++i) {
                                    const a = (i / steps) * 2.0 * Math.PI
                                    let la = ((a + Math.PI * 0.5) % sector + sector) % sector - sector * 0.5
                                    let r = baseR
                                    if (pMorph > 0.002) {
                                        const polyFactor = (Math.cos(la) / Math.max(cosHalf, 0.15)) * (1.0 - 0.40 + 0.40 * cosHalf)
                                        const sf = 1.0 + (polyFactor - 1.0) * pMorph
                                        r = baseR / Math.max(0.25, sf)
                                    } else if (pMorph < -0.002) {
                                        const t = Math.abs(la) / (sector * 0.5)
                                        const starR = 0.50 + 0.82 * Math.pow(t, 1.65)
                                        const sf = 1.0 + ((1.0 / starR) - 1.0) * (-pMorph)
                                        r = baseR / Math.max(0.25, sf)
                                    }
                                    const lx = Math.cos(a) * r * asp * normAsp
                                    const ly = Math.sin(a) * r * normAsp
                                    const px = cx + lx * ca - ly * sa
                                    const py = cy + lx * sa + ly * ca
                                    if (i === 0) ctx.moveTo(px, py)
                                    else ctx.lineTo(px, py)
                                }
                                ctx.closePath()
                                ctx.fillStyle = Qt.rgba(0.35, 0.85, 1.0, 0.14)
                                ctx.fill()
                                ctx.lineWidth = 2.0
                                ctx.strokeStyle = "#59D9FF"
                                ctx.stroke()
                            }
                        }
                    }

                    // Built-in standard presets (cannot be deleted in GUI)
                    Flow {
                        Layout.fillWidth: true
                        spacing: 4
                        Repeater {
                            model: root.builtinCircleShapePresets
                            QQC2.Button {
                                text: modelData.name
                                font.pixelSize: Math.max(10, Kirigami.Theme.smallFont.pixelSize)
                                topPadding: 3; bottomPadding: 3; leftPadding: 8; rightPadding: 8
                                onClicked: root.applyCircleShapePreset(modelData.data)
                            }
                        }
                    }
                }

                // User custom presets (each has a delete '✕' button)
                Flow {
                    Layout.fillWidth: true
                    spacing: 4
                    visible: root.userCircleShapePresets.length > 0
                    Repeater {
                        model: root.userCircleShapePresets
                        RowLayout {
                            spacing: 1
                            QQC2.Button {
                                text: "★ " + modelData.name
                                font.pixelSize: Math.max(10, Kirigami.Theme.smallFont.pixelSize)
                                topPadding: 3; bottomPadding: 3; leftPadding: 8; rightPadding: 6
                                onClicked: root.applyCircleShapePreset(modelData.data)
                            }
                            QQC2.Button {
                                text: "✕"
                                font.pixelSize: Math.max(9, Kirigami.Theme.smallFont.pixelSize - 1)
                                topPadding: 3; bottomPadding: 3; leftPadding: 5; rightPadding: 5
                                onClicked: root.deleteUserCircleShapePreset(modelData.name)
                                QQC2.ToolTip.visible: hovered
                                QQC2.ToolTip.text: "Видалити власний пресет «" + modelData.name + "»"
                            }
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 4
                    FitTextField {
                        id: newCirclePresetName
                        placeholderText: "Назва власного пресету форми…"
                    }
                    QQC2.Button {
                        text: "+ Зберегти"
                        enabled: newCirclePresetName.text.trim().length > 0
                        onClicked: {
                            if (root.saveCurrentCircleShapePreset(newCirclePresetName.text)) {
                                newCirclePresetName.text = ""
                            }
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    QQC2.Label { Layout.preferredWidth: Kirigami.Units.gridUnit * 6; text: "Вершини:" }
                    FitSlider { from: 3; to: 12; stepSize: 1; value: root.cfg_CircleSides; onMoved: root.cfg_CircleSides = Math.round(value) }
                    QQC2.Label { Layout.minimumWidth: 42; horizontalAlignment: Text.AlignRight; text: String(root.cfg_CircleSides) }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    QQC2.Label { Layout.preferredWidth: Kirigami.Units.gridUnit * 6; text: "Морфінг:" }
                    FitSlider { from: -1.0; to: 1.0; stepSize: 0.05; value: root.cfg_CircleMorph; onMoved: root.cfg_CircleMorph = value }
                    QQC2.Label {
                        Layout.minimumWidth: 52
                        horizontalAlignment: Text.AlignRight
                        text: root.cfg_CircleMorph > 0.02
                            ? ("+" + Math.round(root.cfg_CircleMorph * 100) + "%")
                            : (root.cfg_CircleMorph < -0.02 ? (Math.round(root.cfg_CircleMorph * 100) + "%") : "Коло")
                    }
                    QQC2.Button { text: "Коло"; topPadding: 2; bottomPadding: 2; onClicked: root.cfg_CircleMorph = 0.0 }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    QQC2.Label { Layout.preferredWidth: Kirigami.Units.gridUnit * 6; text: "Пропорції:" }
                    FitSlider { from: 0.4; to: 2.2; stepSize: 0.05; value: root.cfg_CircleAspect; onMoved: root.cfg_CircleAspect = value }
                    QQC2.Label { Layout.minimumWidth: 42; horizontalAlignment: Text.AlignRight; text: Math.round(root.cfg_CircleAspect * 100) + "%" }
                    QQC2.Button { text: "1:1"; topPadding: 2; bottomPadding: 2; onClicked: root.cfg_CircleAspect = 1.0 }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    QQC2.Label { Layout.preferredWidth: Kirigami.Units.gridUnit * 6; text: "Поворот:" }
                    FitSlider { from: -180; to: 180; stepSize: 5; value: root.cfg_CircleAngle; onMoved: root.cfg_CircleAngle = Math.round(value) }
                    QQC2.Label { Layout.minimumWidth: 42; horizontalAlignment: Text.AlignRight; text: Math.round(root.cfg_CircleAngle) + "°" }
                    QQC2.Button { text: "0°"; topPadding: 2; bottomPadding: 2; onClicked: root.cfg_CircleAngle = 0.0 }
                }
            }
        }

        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: "Медіаплеєр (MPRIS)"
        }

        WrapCheckBox { Kirigami.FormData.label: "Обкладинка:"; text: "Показувати обкладинку треку всередині аудіо-круга"; checked: root.cfg_ShowMprisArt; onToggled: root.cfg_ShowMprisArt = checked }
        WrapCheckBox { Kirigami.FormData.label: "Назва треку:"; text: "Показувати назву та виконавця під аудіо-кругом"; checked: root.cfg_ShowMprisTrack; onToggled: root.cfg_ShowMprisTrack = checked }
        WrapCheckBox { Kirigami.FormData.label: "Ефект вінілу:"; text: "Плавне обертання обкладинки треку як платівки"; enabled: root.cfg_ShowMprisArt; checked: root.cfg_MprisVinylSpin; onToggled: root.cfg_MprisVinylSpin = checked }
        WrapCheckBox { Kirigami.FormData.label: "Колір з обкладинки:"; text: "У режимі «Авто» брати акцент із обкладинки треку, коли грає музика"; checked: root.cfg_MprisArtColor; onToggled: root.cfg_MprisArtColor = checked }
    }

    // =========================================================================
    // TAB 3: ВІДЖЕТИ (Годинник, Системний монітор, Жива погода Open-Meteo)
    // =========================================================================
    FitForm {
        visible: tabBar.currentIndex === 3

        // ─── Годинник ─────────────────────────────────────────────────────────
        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: "Годинник поверх шпалер (позаду іконок)"
        }

        WrapCheckBox {
            Kirigami.FormData.label: "Годинник:"
            text: "Показувати годинник поверх шпалери"
            checked: root.cfg_ClockEnabled
            onToggled: root.cfg_ClockEnabled = checked
        }

        FitComboBox {
            Kirigami.FormData.label: "Стиль:"
            enabled: root.cfg_ClockEnabled
            model: root.clockStyles; textRole: "label"
            currentIndex: root.optionIndex(root.clockStyles, root.cfg_ClockStyle)
            onActivated: root.cfg_ClockStyle = root.clockStyles[currentIndex].value
        }

        FitComboBox {
            Kirigami.FormData.label: "Секунди:"
            enabled: root.cfg_ClockEnabled
            model: ["Без секунд (ЧЧ:ХХ)", "Із секундами (ЧЧ:ХХ:СС)"]
            currentIndex: root.cfg_ClockShowSeconds ? 1 : 0
            onActivated: root.cfg_ClockShowSeconds = (currentIndex === 1)
        }

        FitComboBox {
            Kirigami.FormData.label: "Ефект годинника:"
            enabled: root.cfg_ClockEnabled
            model: root.clockEffects; textRole: "label"
            currentIndex: root.optionIndex(root.clockEffects, root.cfg_ClockEffect)
            onActivated: root.cfg_ClockEffect = root.clockEffects[currentIndex].value
        }

        FitRow {
            Kirigami.FormData.label: "Шрифт:"
            enabled: root.cfg_ClockEnabled

            FitComboBox {
                model: root.quickClockFonts
                textRole: "label"
                currentIndex: root.optionIndex(root.quickClockFonts, root.cfg_ClockFont)
                onActivated: root.cfg_ClockFont = root.quickClockFonts[currentIndex].value
            }

            QQC2.Button {
                text: "Шрифти…"
                onClicked: {
                    clockFontDialog.targetKey = "clock"
                    clockFontDialog.selectedFont = Qt.font({ family: root.cfg_ClockFont || "sans-serif", pointSize: 16 })
                    clockFontDialog.open()
                }
            }

            QQC2.Label {
                text: root.cfg_ClockShowSeconds ? "12:45:30" : "12:45"
                font.family: root.cfg_ClockFont
                font.pixelSize: 16
                font.bold: root.cfg_ClockFontWeight === "bold" || root.cfg_ClockFontWeight === "demibold"
                opacity: 0.9
            }
        }

        FitComboBox {
            Kirigami.FormData.label: "Товщина шрифту:"
            enabled: root.cfg_ClockEnabled
            model: root.clockFontWeights; textRole: "label"
            currentIndex: root.optionIndex(root.clockFontWeights, root.cfg_ClockFontWeight)
            onActivated: root.cfg_ClockFontWeight = root.clockFontWeights[currentIndex].value
        }

        FitComboBox {
            Kirigami.FormData.label: "Позиція:"
            enabled: root.cfg_ClockEnabled
            model: root.widgetPositions; textRole: "label"
            currentIndex: root.optionIndex(root.widgetPositions, root.cfg_ClockPosition)
            onActivated: root.cfg_ClockPosition = root.widgetPositions[currentIndex].value
        }

        FitRow {
            Kirigami.FormData.label: "Масштаб годинника:"
            enabled: root.cfg_ClockEnabled

            FitSlider { from: 0.5; to: 2.0; stepSize: 0.05; value: root.cfg_ClockScale; onMoved: root.cfg_ClockScale = value }
            QQC2.Label { Layout.minimumWidth: Kirigami.Units.gridUnit * 3; horizontalAlignment: Text.AlignRight; text: Math.round(root.cfg_ClockScale * 100) + "%" }
        }

        FitRow {
            Kirigami.FormData.label: "Прозорість годинника:"
            enabled: root.cfg_ClockEnabled

            FitSlider { from: 0.05; to: 1.0; stepSize: 0.05; value: root.cfg_ClockOpacity; onMoved: root.cfg_ClockOpacity = value }
            QQC2.Label { Layout.minimumWidth: Kirigami.Units.gridUnit * 3; horizontalAlignment: Text.AlignRight; text: Math.round(root.cfg_ClockOpacity * 100) + "%" }
        }

        FitComboBox {
            Kirigami.FormData.label: "Колір годинника:"
            enabled: root.cfg_ClockEnabled
            model: root.widgetColorModes; textRole: "label"
            currentIndex: root.optionIndex(root.widgetColorModes, root.cfg_ClockColorMode)
            onActivated: root.cfg_ClockColorMode = root.widgetColorModes[currentIndex].value
        }

        FitRow {
            Kirigami.FormData.label: "Колір (#HEX):"
            visible: root.cfg_ClockEnabled && root.cfg_ClockColorMode === "custom"

            Rectangle { width: 24; height: 24; radius: 4; color: root.cfg_ClockCustomColor; border.width: 1; border.color: Kirigami.Theme.disabledTextColor }
            FitTextField { text: root.cfg_ClockCustomColor; onEditingFinished: root.cfg_ClockCustomColor = text }
            QQC2.Button { text: "Палітра…"; onClicked: root.openColorPicker("clock", root.cfg_ClockCustomColor) }
        }

        Flow {
            Kirigami.FormData.label: "Формат:"
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            Layout.preferredWidth: 0
            enabled: root.cfg_ClockEnabled
            spacing: Kirigami.Units.largeSpacing

            QQC2.CheckBox { text: "24-год";  checked: root.cfg_Clock24Hour;      onToggled: root.cfg_Clock24Hour = checked }
            QQC2.CheckBox { text: "Секунди"; checked: root.cfg_ClockShowSeconds; onToggled: root.cfg_ClockShowSeconds = checked }
            QQC2.CheckBox { text: "Дата";    checked: root.cfg_ClockShowDate;    onToggled: root.cfg_ClockShowDate = checked }
        }

        WrapCheckBox {
            Kirigami.FormData.label: "🎵 Реакція на музику:"
            enabled: root.cfg_ClockEnabled
            text: "Пульсація та неонове світіння годинника в такт кіку (незалежно від ефектів)"
            checked: root.cfg_ClockAudioReact
            onToggled: {
                root.cfg_ClockAudioReact = checked
                if (checked && !root.cfg_AudioReactive) root.cfg_AudioReactive = true
            }
        }

        FitRow {
            Kirigami.FormData.label: "Сила реакції годинника:"
            visible: root.cfg_ClockEnabled && root.cfg_ClockAudioReact

            FitSlider { from: 0.1; to: 2.0; stepSize: 0.05; value: root.cfg_ClockAudioStrength; onMoved: root.cfg_ClockAudioStrength = value }
            QQC2.Label { Layout.minimumWidth: Kirigami.Units.gridUnit * 3.5; horizontalAlignment: Text.AlignRight; text: Math.round(root.cfg_ClockAudioStrength * 100) + "%" }
        }

        QQC2.Button {
            Kirigami.FormData.label: ""
            visible: root.cfg_ClockEnabled
            flat: true
            text: (root.clockAdvOpen ? "▾ " : "▸ ") + "Розширена кастомізація годинника (зсув X/Y, фон, кути, рамка, інтервал)"
            onClicked: root.clockAdvOpen = !root.clockAdvOpen
        }

        FitRow {
            Kirigami.FormData.label: "Зсув по горизонталі (X):"
            visible: root.cfg_ClockEnabled && root.clockAdvOpen
            FitSlider { from: -0.45; to: 0.45; stepSize: 0.01; value: root.cfg_ClockOffsetX; onMoved: root.cfg_ClockOffsetX = value }
            QQC2.Label { Layout.minimumWidth: Kirigami.Units.gridUnit * 3.5; horizontalAlignment: Text.AlignRight; text: (root.cfg_ClockOffsetX >= 0 ? "+" : "") + Math.round(root.cfg_ClockOffsetX * 100) + "%" }
        }

        FitRow {
            Kirigami.FormData.label: "Зсув по вертикалі (Y):"
            visible: root.cfg_ClockEnabled && root.clockAdvOpen
            FitSlider { from: -0.45; to: 0.45; stepSize: 0.01; value: root.cfg_ClockOffsetY; onMoved: root.cfg_ClockOffsetY = value }
            QQC2.Label { Layout.minimumWidth: Kirigami.Units.gridUnit * 3.5; horizontalAlignment: Text.AlignRight; text: (root.cfg_ClockOffsetY >= 0 ? "+" : "") + Math.round(root.cfg_ClockOffsetY * 100) + "%" }
        }

        FitRow {
            Kirigami.FormData.label: "Міжлітерний інтервал:"
            visible: root.cfg_ClockEnabled && root.clockAdvOpen
            FitSlider { from: -2.0; to: 14.0; stepSize: 0.5; value: root.cfg_ClockLetterSpacing; onMoved: root.cfg_ClockLetterSpacing = value }
            QQC2.Label { Layout.minimumWidth: Kirigami.Units.gridUnit * 3.5; horizontalAlignment: Text.AlignRight; text: (root.cfg_ClockLetterSpacing >= 0 ? "+" : "") + root.cfg_ClockLetterSpacing.toFixed(1) + " px" }
        }

        FitRow {
            Kirigami.FormData.label: "Фон картки (прозорість):"
            visible: root.cfg_ClockEnabled && root.clockAdvOpen
            FitSlider { from: -0.05; to: 1.0; stepSize: 0.05; value: root.cfg_ClockBgOpacity < 0 ? -0.05 : root.cfg_ClockBgOpacity; onMoved: root.cfg_ClockBgOpacity = value < 0 ? -1.0 : value }
            QQC2.Label { Layout.minimumWidth: Kirigami.Units.gridUnit * 3.5; horizontalAlignment: Text.AlignRight; text: root.cfg_ClockBgOpacity < 0 ? "Авто" : Math.round(root.cfg_ClockBgOpacity * 100) + "%" }
        }

        FitRow {
            Kirigami.FormData.label: "Колір фону картки:"
            visible: root.cfg_ClockEnabled && root.clockAdvOpen && root.cfg_ClockBgOpacity >= 0
            Rectangle { width: 24; height: 24; radius: 4; color: root.cfg_ClockBgColor; border.width: 1; border.color: Kirigami.Theme.disabledTextColor }
            FitTextField { text: root.cfg_ClockBgColor; onEditingFinished: root.cfg_ClockBgColor = text }
            QQC2.Button { text: "Палітра…"; onClicked: root.openColorPicker("clockBg", root.cfg_ClockBgColor) }
        }

        FitRow {
            Kirigami.FormData.label: "Заокруглення кутів:"
            visible: root.cfg_ClockEnabled && root.clockAdvOpen
            FitSlider { from: -1; to: 44; stepSize: 1; value: root.cfg_ClockRadius; onMoved: root.cfg_ClockRadius = Math.round(value) }
            QQC2.Label { Layout.minimumWidth: Kirigami.Units.gridUnit * 3.5; horizontalAlignment: Text.AlignRight; text: root.cfg_ClockRadius < 0 ? "Авто" : root.cfg_ClockRadius + " px" }
        }

        FitRow {
            Kirigami.FormData.label: "Товщина рамки:"
            visible: root.cfg_ClockEnabled && root.clockAdvOpen
            FitSlider { from: -1; to: 5; stepSize: 1; value: root.cfg_ClockBorderWidth; onMoved: root.cfg_ClockBorderWidth = Math.round(value) }
            QQC2.Label { Layout.minimumWidth: Kirigami.Units.gridUnit * 3.5; horizontalAlignment: Text.AlignRight; text: root.cfg_ClockBorderWidth < 0 ? "Авто" : root.cfg_ClockBorderWidth + " px" }
        }

        QQC2.Button {
            Kirigami.FormData.label: ""
            visible: root.cfg_ClockEnabled && root.clockAdvOpen
            text: "Скинути розширені налаштування годинника"
            onClicked: {
                root.cfg_ClockOffsetX = 0.0; root.cfg_ClockOffsetY = 0.0
                root.cfg_ClockBgOpacity = -1.0; root.cfg_ClockBgColor = "#0D1018"
                root.cfg_ClockRadius = -1; root.cfg_ClockBorderWidth = -1
                root.cfg_ClockLetterSpacing = 0.0
            }
        }

        // ─── Системний монітор ────────────────────────────────────────────────
        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: "Системний монітор (CPU / RAM / GPU / Температура)"
        }

        WrapCheckBox {
            Kirigami.FormData.label: "Системний монітор:"
            text: "Показувати завантаження CPU, RAM, GPU, VRAM та температури"
            checked: root.cfg_SysMonEnabled
            onToggled: root.cfg_SysMonEnabled = checked
        }

        FitComboBox {
            Kirigami.FormData.label: "Стиль:"
            enabled: root.cfg_SysMonEnabled
            model: root.widgetStyles; textRole: "label"
            currentIndex: root.optionIndex(root.widgetStyles, root.cfg_SysMonStyle)
            onActivated: root.cfg_SysMonStyle = root.widgetStyles[currentIndex].value
        }

        FitComboBox {
            Kirigami.FormData.label: "Позиція:"
            enabled: root.cfg_SysMonEnabled
            model: root.widgetPositions; textRole: "label"
            currentIndex: root.optionIndex(root.widgetPositions, root.cfg_SysMonPosition)
            onActivated: root.cfg_SysMonPosition = root.widgetPositions[currentIndex].value
        }

        FitRow {
            Kirigami.FormData.label: "Масштаб монітора:"
            enabled: root.cfg_SysMonEnabled

            FitSlider { from: 0.6; to: 1.8; stepSize: 0.05; value: root.cfg_SysMonScale; onMoved: root.cfg_SysMonScale = value }
            QQC2.Label { Layout.minimumWidth: Kirigami.Units.gridUnit * 3; horizontalAlignment: Text.AlignRight; text: Math.round(root.cfg_SysMonScale * 100) + "%" }
        }

        FitRow {
            Kirigami.FormData.label: "Прозорість монітора:"
            enabled: root.cfg_SysMonEnabled

            FitSlider { from: 0.05; to: 1.0; stepSize: 0.05; value: root.cfg_SysMonOpacity; onMoved: root.cfg_SysMonOpacity = value }
            QQC2.Label { Layout.minimumWidth: Kirigami.Units.gridUnit * 3; horizontalAlignment: Text.AlignRight; text: Math.round(root.cfg_SysMonOpacity * 100) + "%" }
        }

        FitComboBox {
            Kirigami.FormData.label: "Колір:"
            enabled: root.cfg_SysMonEnabled
            model: root.widgetColorModes; textRole: "label"
            currentIndex: root.optionIndex(root.widgetColorModes, root.cfg_SysMonColorMode)
            onActivated: root.cfg_SysMonColorMode = root.widgetColorModes[currentIndex].value
        }

        FitRow {
            Kirigami.FormData.label: "Колір (#HEX):"
            visible: root.cfg_SysMonEnabled && root.cfg_SysMonColorMode === "custom"

            Rectangle { width: 24; height: 24; radius: 4; color: root.cfg_SysMonCustomColor; border.width: 1; border.color: Kirigami.Theme.disabledTextColor }
            FitTextField { text: root.cfg_SysMonCustomColor; onEditingFinished: root.cfg_SysMonCustomColor = text }
            QQC2.Button { text: "Палітра…"; onClicked: root.openColorPicker("sysmon", root.cfg_SysMonCustomColor) }
        }

        Flow {
            Kirigami.FormData.label: "Метрики:"
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            Layout.preferredWidth: 0
            enabled: root.cfg_SysMonEnabled
            spacing: Kirigami.Units.largeSpacing

            QQC2.CheckBox { text: "CPU";            checked: root.cfg_SysMonShowCpu;  onToggled: root.cfg_SysMonShowCpu = checked }
            QQC2.CheckBox { text: "RAM";            checked: root.cfg_SysMonShowRam;  onToggled: root.cfg_SysMonShowRam = checked }
            QQC2.CheckBox { text: "GPU";            checked: root.cfg_SysMonShowGpu;  onToggled: root.cfg_SysMonShowGpu = checked }
            QQC2.CheckBox { text: "VRAM";           checked: root.cfg_SysMonShowVram;  onToggled: root.cfg_SysMonShowVram = checked }
            QQC2.CheckBox { text: "Температура °C"; checked: root.cfg_SysMonShowTemp;  onToggled: root.cfg_SysMonShowTemp = checked }
            QQC2.CheckBox { text: "Диски (Storage)"; checked: root.cfg_SysMonShowDisks; onToggled: root.cfg_SysMonShowDisks = checked }
            QQC2.CheckBox { text: "Смужки (бари)";  checked: root.cfg_SysMonShowBars;  onToggled: root.cfg_SysMonShowBars = checked }
        }

        FitTextField {
            Kirigami.FormData.label: "Шляхи дисків:"
            visible: root.cfg_SysMonEnabled && root.cfg_SysMonShowDisks
            text: root.cfg_SysMonDiskPaths
            placeholderText: "Порожньо = авто (/, /home, диски, GoogleDrive) або через кому: /, ~/GoogleDrive"
            onEditingFinished: root.cfg_SysMonDiskPaths = text
        }

        WrapCheckBox {
            Kirigami.FormData.label: "🎵 Реакція на музику:"
            enabled: root.cfg_SysMonEnabled
            text: "Пульсація та неонове світіння монітора в такт кіку (незалежно від ефектів)"
            checked: root.cfg_SysMonAudioReact
            onToggled: {
                root.cfg_SysMonAudioReact = checked
                if (checked && !root.cfg_AudioReactive) root.cfg_AudioReactive = true
            }
        }

        FitRow {
            Kirigami.FormData.label: "Сила реакції монітора:"
            visible: root.cfg_SysMonEnabled && root.cfg_SysMonAudioReact

            FitSlider { from: 0.1; to: 2.0; stepSize: 0.05; value: root.cfg_SysMonAudioStrength; onMoved: root.cfg_SysMonAudioStrength = value }
            QQC2.Label { Layout.minimumWidth: Kirigami.Units.gridUnit * 3.5; horizontalAlignment: Text.AlignRight; text: Math.round(root.cfg_SysMonAudioStrength * 100) + "%" }
        }

        QQC2.Button {
            Kirigami.FormData.label: ""
            visible: root.cfg_SysMonEnabled
            flat: true
            text: (root.sysMonAdvOpen ? "▾ " : "▸ ") + "Розширена кастомізація монітора (шрифт, зсув X/Y, фон, кути, інтервал)"
            onClicked: root.sysMonAdvOpen = !root.sysMonAdvOpen
        }

        FitRow {
            Kirigami.FormData.label: "Шрифт монітора:"
            visible: root.cfg_SysMonEnabled && root.sysMonAdvOpen
            FitComboBox {
                model: root.quickClockFonts; textRole: "label"
                currentIndex: root.optionIndex(root.quickClockFonts, root.cfg_SysMonFont)
                onActivated: root.cfg_SysMonFont = root.quickClockFonts[currentIndex].value
            }
            QQC2.Button {
                text: "Шрифти…"
                onClicked: {
                    clockFontDialog.targetKey = "sysmon"
                    clockFontDialog.selectedFont = Qt.font({ family: root.cfg_SysMonFont || "monospace", pointSize: 14 })
                    clockFontDialog.open()
                }
            }
        }

        FitComboBox {
            Kirigami.FormData.label: "Інтервал оновлення:"
            visible: root.cfg_SysMonEnabled && root.sysMonAdvOpen
            model: root.sysMonIntervals; textRole: "label"
            currentIndex: root.optionIndex(root.sysMonIntervals, root.cfg_SysMonIntervalMs)
            onActivated: root.cfg_SysMonIntervalMs = root.sysMonIntervals[currentIndex].value
        }

        FitRow {
            Kirigami.FormData.label: "Зсув по горизонталі (X):"
            visible: root.cfg_SysMonEnabled && root.sysMonAdvOpen
            FitSlider { from: -0.45; to: 0.45; stepSize: 0.01; value: root.cfg_SysMonOffsetX; onMoved: root.cfg_SysMonOffsetX = value }
            QQC2.Label { Layout.minimumWidth: Kirigami.Units.gridUnit * 3.5; horizontalAlignment: Text.AlignRight; text: (root.cfg_SysMonOffsetX >= 0 ? "+" : "") + Math.round(root.cfg_SysMonOffsetX * 100) + "%" }
        }

        FitRow {
            Kirigami.FormData.label: "Зсув по вертикалі (Y):"
            visible: root.cfg_SysMonEnabled && root.sysMonAdvOpen
            FitSlider { from: -0.45; to: 0.45; stepSize: 0.01; value: root.cfg_SysMonOffsetY; onMoved: root.cfg_SysMonOffsetY = value }
            QQC2.Label { Layout.minimumWidth: Kirigami.Units.gridUnit * 3.5; horizontalAlignment: Text.AlignRight; text: (root.cfg_SysMonOffsetY >= 0 ? "+" : "") + Math.round(root.cfg_SysMonOffsetY * 100) + "%" }
        }

        FitRow {
            Kirigami.FormData.label: "Фон картки (прозорість):"
            visible: root.cfg_SysMonEnabled && root.sysMonAdvOpen
            FitSlider { from: -0.05; to: 1.0; stepSize: 0.05; value: root.cfg_SysMonBgOpacity < 0 ? -0.05 : root.cfg_SysMonBgOpacity; onMoved: root.cfg_SysMonBgOpacity = value < 0 ? -1.0 : value }
            QQC2.Label { Layout.minimumWidth: Kirigami.Units.gridUnit * 3.5; horizontalAlignment: Text.AlignRight; text: root.cfg_SysMonBgOpacity < 0 ? "Авто" : Math.round(root.cfg_SysMonBgOpacity * 100) + "%" }
        }

        FitRow {
            Kirigami.FormData.label: "Колір фону картки:"
            visible: root.cfg_SysMonEnabled && root.sysMonAdvOpen && root.cfg_SysMonBgOpacity >= 0
            Rectangle { width: 24; height: 24; radius: 4; color: root.cfg_SysMonBgColor; border.width: 1; border.color: Kirigami.Theme.disabledTextColor }
            FitTextField { text: root.cfg_SysMonBgColor; onEditingFinished: root.cfg_SysMonBgColor = text }
            QQC2.Button { text: "Палітра…"; onClicked: root.openColorPicker("sysmonBg", root.cfg_SysMonBgColor) }
        }

        FitRow {
            Kirigami.FormData.label: "Заокруглення кутів:"
            visible: root.cfg_SysMonEnabled && root.sysMonAdvOpen
            FitSlider { from: -1; to: 40; stepSize: 1; value: root.cfg_SysMonRadius; onMoved: root.cfg_SysMonRadius = Math.round(value) }
            QQC2.Label { Layout.minimumWidth: Kirigami.Units.gridUnit * 3.5; horizontalAlignment: Text.AlignRight; text: root.cfg_SysMonRadius < 0 ? "Авто" : root.cfg_SysMonRadius + " px" }
        }

        FitRow {
            Kirigami.FormData.label: "Товщина рамки:"
            visible: root.cfg_SysMonEnabled && root.sysMonAdvOpen
            FitSlider { from: -1; to: 5; stepSize: 1; value: root.cfg_SysMonBorderWidth; onMoved: root.cfg_SysMonBorderWidth = Math.round(value) }
            QQC2.Label { Layout.minimumWidth: Kirigami.Units.gridUnit * 3.5; horizontalAlignment: Text.AlignRight; text: root.cfg_SysMonBorderWidth < 0 ? "Авто" : root.cfg_SysMonBorderWidth + " px" }
        }

        QQC2.Button {
            Kirigami.FormData.label: ""
            visible: root.cfg_SysMonEnabled && root.sysMonAdvOpen
            text: "Скинути розширені налаштування монітора"
            onClicked: {
                root.cfg_SysMonFont = ""
                root.cfg_SysMonOffsetX = 0.0; root.cfg_SysMonOffsetY = 0.0
                root.cfg_SysMonBgOpacity = -1.0; root.cfg_SysMonBgColor = "#0D1018"
                root.cfg_SysMonRadius = -1; root.cfg_SysMonBorderWidth = -1
                root.cfg_SysMonIntervalMs = 2000
            }
        }

        // ─── Жива погода (Open-Meteo) ─────────────────────────────────────────
        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: "Жива погода (Open-Meteo, без API-ключів)"
        }

        WrapCheckBox {
            Kirigami.FormData.label: "Віджет погоди:"
            text: "Показувати поточну температуру, вітер і вологість на шпалері"
            checked: root.cfg_WeatherEnabled
            onToggled: root.cfg_WeatherEnabled = checked
        }

        FitTextField {
            Kirigami.FormData.label: "Місто (або lat, lon):"
            enabled: root.cfg_WeatherEnabled || root.cfg_WeatherEffectMode === "auto" || root.cfg_WeatherAutoRain || root.cfg_WeatherNightDim
            text: root.cfg_WeatherCity
            placeholderText: "Kyiv, Lviv, Odesa або 50.45, 30.52"
            onTextEdited: root.cfg_WeatherCity = text
        }

        FitComboBox {
            Kirigami.FormData.label: "Стиль віджета:"
            enabled: root.cfg_WeatherEnabled
            model: root.weatherWidgetStyles; textRole: "label"
            currentIndex: root.optionIndex(root.weatherWidgetStyles, root.cfg_WeatherStyle)
            onActivated: root.cfg_WeatherStyle = root.weatherWidgetStyles[currentIndex].value
        }

        FitComboBox {
            Kirigami.FormData.label: "Позиція віджета:"
            enabled: root.cfg_WeatherEnabled
            model: root.widgetPositions; textRole: "label"
            currentIndex: root.optionIndex(root.widgetPositions, root.cfg_WeatherPosition)
            onActivated: root.cfg_WeatherPosition = root.widgetPositions[currentIndex].value
        }

        FitRow {
            Kirigami.FormData.label: "Масштаб віджета:"
            enabled: root.cfg_WeatherEnabled

            FitSlider { from: 0.6; to: 1.8; stepSize: 0.05; value: root.cfg_WeatherScale; onMoved: root.cfg_WeatherScale = value }
            QQC2.Label { Layout.minimumWidth: Kirigami.Units.gridUnit * 3; horizontalAlignment: Text.AlignRight; text: Math.round(root.cfg_WeatherScale * 100) + "%" }
        }

        FitRow {
            Kirigami.FormData.label: "Прозорість віджета:"
            enabled: root.cfg_WeatherEnabled

            FitSlider { from: 0.05; to: 1.0; stepSize: 0.05; value: root.cfg_WeatherOpacity; onMoved: root.cfg_WeatherOpacity = value }
            QQC2.Label { Layout.minimumWidth: Kirigami.Units.gridUnit * 3; horizontalAlignment: Text.AlignRight; text: Math.round(root.cfg_WeatherOpacity * 100) + "%" }
        }

        FitComboBox {
            Kirigami.FormData.label: "Колір віджета:"
            enabled: root.cfg_WeatherEnabled
            model: root.widgetColorModes; textRole: "label"
            currentIndex: root.optionIndex(root.widgetColorModes, root.cfg_WeatherColorMode)
            onActivated: root.cfg_WeatherColorMode = root.widgetColorModes[currentIndex].value
        }

        FitRow {
            Kirigami.FormData.label: "Колір (#HEX):"
            visible: root.cfg_WeatherEnabled && root.cfg_WeatherColorMode === "custom"

            Rectangle { width: 24; height: 24; radius: 4; color: root.cfg_WeatherCustomColor; border.width: 1; border.color: Kirigami.Theme.disabledTextColor }
            FitTextField { text: root.cfg_WeatherCustomColor; onEditingFinished: root.cfg_WeatherCustomColor = text }
            QQC2.Button { text: "Палітра…"; onClicked: root.openColorPicker("weather", root.cfg_WeatherCustomColor) }
        }

        WrapCheckBox {
            Kirigami.FormData.label: "🎵 Реакція на музику:"
            enabled: root.cfg_WeatherEnabled
            text: "Пульсація та неонове світіння погоди в такт кіку (незалежно від ефектів)"
            checked: root.cfg_WeatherAudioReact
            onToggled: {
                root.cfg_WeatherAudioReact = checked
                if (checked && !root.cfg_AudioReactive) root.cfg_AudioReactive = true
            }
        }

        FitRow {
            Kirigami.FormData.label: "Сила реакції погоди:"
            visible: root.cfg_WeatherEnabled && root.cfg_WeatherAudioReact

            FitSlider { from: 0.1; to: 2.0; stepSize: 0.05; value: root.cfg_WeatherAudioStrength; onMoved: root.cfg_WeatherAudioStrength = value }
            QQC2.Label { Layout.minimumWidth: Kirigami.Units.gridUnit * 3.5; horizontalAlignment: Text.AlignRight; text: Math.round(root.cfg_WeatherAudioStrength * 100) + "%" }
        }

        QQC2.Button {
            Kirigami.FormData.label: ""
            visible: root.cfg_WeatherEnabled
            flat: true
            text: (root.weatherAdvOpen ? "▾ " : "▸ ") + "Розширена кастомізація погоди (шрифт, °C/°F, зсув X/Y, фон, кути, поля)"
            onClicked: root.weatherAdvOpen = !root.weatherAdvOpen
        }

        FitRow {
            Kirigami.FormData.label: "Шрифт погоди:"
            visible: root.cfg_WeatherEnabled && root.weatherAdvOpen
            FitComboBox {
                model: root.quickClockFonts; textRole: "label"
                currentIndex: root.optionIndex(root.quickClockFonts, root.cfg_WeatherFont)
                onActivated: root.cfg_WeatherFont = root.quickClockFonts[currentIndex].value
            }
            QQC2.Button {
                text: "Шрифти…"
                onClicked: {
                    clockFontDialog.targetKey = "weather"
                    clockFontDialog.selectedFont = Qt.font({ family: root.cfg_WeatherFont || "sans-serif", pointSize: 16 })
                    clockFontDialog.open()
                }
            }
        }

        FitComboBox {
            Kirigami.FormData.label: "Одиниці температури:"
            visible: root.cfg_WeatherEnabled && root.weatherAdvOpen
            model: ["Цельсій (°C)", "Фаренгейт (°F)"]
            currentIndex: root.cfg_WeatherUseFahrenheit ? 1 : 0
            onActivated: root.cfg_WeatherUseFahrenheit = (currentIndex === 1)
        }

        Flow {
            Kirigami.FormData.label: "Деталі погоди:"
            visible: root.cfg_WeatherEnabled && root.weatherAdvOpen
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            Layout.preferredWidth: 0
            spacing: Kirigami.Units.largeSpacing

            QQC2.CheckBox { text: "Місто";      checked: root.cfg_WeatherShowCity;      onToggled: root.cfg_WeatherShowCity = checked }
            QQC2.CheckBox { text: "Опис";       checked: root.cfg_WeatherShowCondition; onToggled: root.cfg_WeatherShowCondition = checked }
            QQC2.CheckBox { text: "Вітер";      checked: root.cfg_WeatherShowWind;      onToggled: root.cfg_WeatherShowWind = checked }
            QQC2.CheckBox { text: "Вологість";  checked: root.cfg_WeatherShowHumidity;  onToggled: root.cfg_WeatherShowHumidity = checked }
        }

        FitRow {
            Kirigami.FormData.label: "Зсув по горизонталі (X):"
            visible: root.cfg_WeatherEnabled && root.weatherAdvOpen
            FitSlider { from: -0.45; to: 0.45; stepSize: 0.01; value: root.cfg_WeatherOffsetX; onMoved: root.cfg_WeatherOffsetX = value }
            QQC2.Label { Layout.minimumWidth: Kirigami.Units.gridUnit * 3.5; horizontalAlignment: Text.AlignRight; text: (root.cfg_WeatherOffsetX >= 0 ? "+" : "") + Math.round(root.cfg_WeatherOffsetX * 100) + "%" }
        }

        FitRow {
            Kirigami.FormData.label: "Зсув по вертикалі (Y):"
            visible: root.cfg_WeatherEnabled && root.weatherAdvOpen
            FitSlider { from: -0.45; to: 0.45; stepSize: 0.01; value: root.cfg_WeatherOffsetY; onMoved: root.cfg_WeatherOffsetY = value }
            QQC2.Label { Layout.minimumWidth: Kirigami.Units.gridUnit * 3.5; horizontalAlignment: Text.AlignRight; text: (root.cfg_WeatherOffsetY >= 0 ? "+" : "") + Math.round(root.cfg_WeatherOffsetY * 100) + "%" }
        }

        FitRow {
            Kirigami.FormData.label: "Фон картки (прозорість):"
            visible: root.cfg_WeatherEnabled && root.weatherAdvOpen
            FitSlider { from: -0.05; to: 1.0; stepSize: 0.05; value: root.cfg_WeatherBgOpacity < 0 ? -0.05 : root.cfg_WeatherBgOpacity; onMoved: root.cfg_WeatherBgOpacity = value < 0 ? -1.0 : value }
            QQC2.Label { Layout.minimumWidth: Kirigami.Units.gridUnit * 3.5; horizontalAlignment: Text.AlignRight; text: root.cfg_WeatherBgOpacity < 0 ? "Авто" : Math.round(root.cfg_WeatherBgOpacity * 100) + "%" }
        }

        FitRow {
            Kirigami.FormData.label: "Колір фону картки:"
            visible: root.cfg_WeatherEnabled && root.weatherAdvOpen && root.cfg_WeatherBgOpacity >= 0
            Rectangle { width: 24; height: 24; radius: 4; color: root.cfg_WeatherBgColor; border.width: 1; border.color: Kirigami.Theme.disabledTextColor }
            FitTextField { text: root.cfg_WeatherBgColor; onEditingFinished: root.cfg_WeatherBgColor = text }
            QQC2.Button { text: "Палітра…"; onClicked: root.openColorPicker("weatherBg", root.cfg_WeatherBgColor) }
        }

        FitRow {
            Kirigami.FormData.label: "Заокруглення кутів:"
            visible: root.cfg_WeatherEnabled && root.weatherAdvOpen
            FitSlider { from: -1; to: 40; stepSize: 1; value: root.cfg_WeatherRadius; onMoved: root.cfg_WeatherRadius = Math.round(value) }
            QQC2.Label { Layout.minimumWidth: Kirigami.Units.gridUnit * 3.5; horizontalAlignment: Text.AlignRight; text: root.cfg_WeatherRadius < 0 ? "Авто" : root.cfg_WeatherRadius + " px" }
        }

        FitRow {
            Kirigami.FormData.label: "Товщина рамки:"
            visible: root.cfg_WeatherEnabled && root.weatherAdvOpen
            FitSlider { from: -1; to: 5; stepSize: 1; value: root.cfg_WeatherBorderWidth; onMoved: root.cfg_WeatherBorderWidth = Math.round(value) }
            QQC2.Label { Layout.minimumWidth: Kirigami.Units.gridUnit * 3.5; horizontalAlignment: Text.AlignRight; text: root.cfg_WeatherBorderWidth < 0 ? "Авто" : root.cfg_WeatherBorderWidth + " px" }
        }

        QQC2.Button {
            Kirigami.FormData.label: ""
            visible: root.cfg_WeatherEnabled && root.weatherAdvOpen
            text: "Скинути розширені налаштування погоди"
            onClicked: {
                root.cfg_WeatherFont = ""
                root.cfg_WeatherOffsetX = 0.0; root.cfg_WeatherOffsetY = 0.0
                root.cfg_WeatherBgOpacity = -1.0; root.cfg_WeatherBgColor = "#0D1018"
                root.cfg_WeatherRadius = -1; root.cfg_WeatherBorderWidth = -1
                root.cfg_WeatherUseFahrenheit = false
            }
        }

        FitComboBox {
            Kirigami.FormData.label: "Погодні GPU-ефекти:"
            model: root.weatherEffectModes
            textRole: "label"
            currentIndex: root.optionIndex(root.weatherEffectModes, root.cfg_WeatherEffectMode)
            onActivated: root.cfg_WeatherEffectMode = root.weatherEffectModes[currentIndex].value
        }

        FitRow {
            Kirigami.FormData.label: "Інтенсивність / густота:"
            enabled: root.cfg_WeatherEffectMode !== "off"

            FitSlider {
                from: 0.05
                to: 1.00
                stepSize: 0.05
                value: root.cfg_WeatherEffectIntensity
                onMoved: root.cfg_WeatherEffectIntensity = value
            }

            QQC2.Label {
                Layout.minimumWidth: Kirigami.Units.gridUnit * 3
                horizontalAlignment: Text.AlignRight
                text: Math.round(root.cfg_WeatherEffectIntensity * 100) + "%"
            }
        }

        FitRow {
            Kirigami.FormData.label: "Прозорість ефекту:"
            enabled: root.cfg_WeatherEffectMode !== "off"

            FitSlider {
                from: 0.05
                to: 1.00
                stepSize: 0.05
                value: root.cfg_WeatherEffectOpacity
                onMoved: root.cfg_WeatherEffectOpacity = value
            }

            QQC2.Label {
                Layout.minimumWidth: Kirigami.Units.gridUnit * 3
                horizontalAlignment: Text.AlignRight
                text: Math.round(root.cfg_WeatherEffectOpacity * 100) + "%"
            }
        }

        WrapCheckBox {
            Kirigami.FormData.label: "Краплі на склі:"
            text: "Додавати ефект крапель дощу на склі під час дощу або грози"
            checked: root.cfg_WeatherAutoRain
            onToggled: root.cfg_WeatherAutoRain = checked
        }

        WrapCheckBox {
            Kirigami.FormData.label: "Нічне приглушення:"
            text: "М'яко приглушувати яскравість шпалери вночі (за даними Open-Meteo)"
            checked: root.cfg_WeatherNightDim
            onToggled: root.cfg_WeatherNightDim = checked
        }

        // ─── Мережевий монітор (Download ↓ / Upload ↑) ────────────────────────
        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: "Мережевий монітор (Швидкість Download ↓ / Upload ↑)"
        }

        WrapCheckBox {
            Kirigami.FormData.label: "Мережа:"
            text: "Показувати швидкість завантаження/віддачі та живий графік трафіку"
            checked: root.cfg_NetEnabled
            onToggled: root.cfg_NetEnabled = checked
        }

        FitComboBox {
            Kirigami.FormData.label: "Стиль:"
            enabled: root.cfg_NetEnabled
            model: root.widgetStyles; textRole: "label"
            currentIndex: root.optionIndex(root.widgetStyles, root.cfg_NetStyle)
            onActivated: root.cfg_NetStyle = root.widgetStyles[currentIndex].value
        }

        FitComboBox {
            Kirigami.FormData.label: "Позиція:"
            enabled: root.cfg_NetEnabled
            model: root.widgetPositions; textRole: "label"
            currentIndex: root.optionIndex(root.widgetPositions, root.cfg_NetPosition)
            onActivated: root.cfg_NetPosition = root.widgetPositions[currentIndex].value
        }

        FitRow {
            Kirigami.FormData.label: "Масштаб мережі:"
            enabled: root.cfg_NetEnabled
            FitSlider { from: 0.6; to: 1.8; stepSize: 0.05; value: root.cfg_NetScale; onMoved: root.cfg_NetScale = value }
            QQC2.Label { Layout.minimumWidth: Kirigami.Units.gridUnit * 3; horizontalAlignment: Text.AlignRight; text: Math.round(root.cfg_NetScale * 100) + "%" }
        }

        FitRow {
            Kirigami.FormData.label: "Прозорість мережі:"
            enabled: root.cfg_NetEnabled
            FitSlider { from: 0.05; to: 1.0; stepSize: 0.05; value: root.cfg_NetOpacity; onMoved: root.cfg_NetOpacity = value }
            QQC2.Label { Layout.minimumWidth: Kirigami.Units.gridUnit * 3; horizontalAlignment: Text.AlignRight; text: Math.round(root.cfg_NetOpacity * 100) + "%" }
        }

        FitComboBox {
            Kirigami.FormData.label: "Колір:"
            enabled: root.cfg_NetEnabled
            model: root.widgetColorModes; textRole: "label"
            currentIndex: root.optionIndex(root.widgetColorModes, root.cfg_NetColorMode)
            onActivated: root.cfg_NetColorMode = root.widgetColorModes[currentIndex].value
        }

        FitRow {
            Kirigami.FormData.label: "Колір (#HEX):"
            visible: root.cfg_NetEnabled && root.cfg_NetColorMode === "custom"
            Rectangle { width: 24; height: 24; radius: 4; color: root.cfg_NetCustomColor; border.width: 1; border.color: Kirigami.Theme.disabledTextColor }
            FitTextField { text: root.cfg_NetCustomColor; onEditingFinished: root.cfg_NetCustomColor = text }
            QQC2.Button { text: "Палітра…"; onClicked: root.openColorPicker("net", root.cfg_NetCustomColor) }
        }

        Flow {
            Kirigami.FormData.label: "Елементи:"
            enabled: root.cfg_NetEnabled
            Layout.fillWidth: true; Layout.minimumWidth: 0; Layout.preferredWidth: 0
            spacing: Kirigami.Units.largeSpacing

            QQC2.CheckBox { text: "Графік (Sparkline)"; checked: root.cfg_NetShowGraph;     onToggled: root.cfg_NetShowGraph = checked }
            QQC2.CheckBox { text: "Назва інтерфейсу";   checked: root.cfg_NetShowInterface; onToggled: root.cfg_NetShowInterface = checked }
            QQC2.CheckBox { text: "Трафік за сесію";    checked: root.cfg_NetShowTotal;     onToggled: root.cfg_NetShowTotal = checked }
        }

        WrapCheckBox {
            Kirigami.FormData.label: "🎵 Реакція на музику:"
            enabled: root.cfg_NetEnabled
            text: "Пульсація мережевого віджета в такт кіку"
            checked: root.cfg_NetAudioReact
            onToggled: {
                root.cfg_NetAudioReact = checked
                if (checked && !root.cfg_AudioReactive) root.cfg_AudioReactive = true
            }
        }

        FitRow {
            Kirigami.FormData.label: "Сила реакції:"
            visible: root.cfg_NetEnabled && root.cfg_NetAudioReact
            FitSlider { from: 0.1; to: 2.0; stepSize: 0.05; value: root.cfg_NetAudioStrength; onMoved: root.cfg_NetAudioStrength = value }
            QQC2.Label { Layout.minimumWidth: Kirigami.Units.gridUnit * 3.5; horizontalAlignment: Text.AlignRight; text: Math.round(root.cfg_NetAudioStrength * 100) + "%" }
        }

        QQC2.Button {
            Kirigami.FormData.label: ""
            visible: root.cfg_NetEnabled
            flat: true
            text: (root.netAdvOpen ? "▾ " : "▸ ") + "Розширена кастомізація мережі (інтерфейс, шрифт, зсув X/Y, фон, кути)"
            onClicked: root.netAdvOpen = !root.netAdvOpen
        }

        FitTextField {
            Kirigami.FormData.label: "Інтерфейс (порожньо=авто):"
            visible: root.cfg_NetEnabled && root.netAdvOpen
            text: root.cfg_NetInterface
            placeholderText: "enp3s0, wlan0 або залиш порожнім"
            onEditingFinished: root.cfg_NetInterface = text
        }

        FitRow {
            Kirigami.FormData.label: "Шрифт:"
            visible: root.cfg_NetEnabled && root.netAdvOpen
            FitComboBox {
                model: root.quickClockFonts; textRole: "label"
                currentIndex: root.optionIndex(root.quickClockFonts, root.cfg_NetFont)
                onActivated: root.cfg_NetFont = root.quickClockFonts[currentIndex].value
            }
            QQC2.Button {
                text: "Шрифти…"
                onClicked: {
                    clockFontDialog.targetKey = "net"
                    clockFontDialog.selectedFont = Qt.font({ family: root.cfg_NetFont || "monospace", pointSize: 14 })
                    clockFontDialog.open()
                }
            }
        }

        FitComboBox {
            Kirigami.FormData.label: "Оновлення:"
            visible: root.cfg_NetEnabled && root.netAdvOpen
            model: root.sysMonIntervals; textRole: "label"
            currentIndex: root.optionIndex(root.sysMonIntervals, root.cfg_NetIntervalMs)
            onActivated: root.cfg_NetIntervalMs = root.sysMonIntervals[currentIndex].value
        }

        FitRow {
            Kirigami.FormData.label: "Зсув X / Y:"
            visible: root.cfg_NetEnabled && root.netAdvOpen
            FitSlider { from: -0.45; to: 0.45; stepSize: 0.01; value: root.cfg_NetOffsetX; onMoved: root.cfg_NetOffsetX = value }
            QQC2.Label { Layout.minimumWidth: 40; horizontalAlignment: Text.AlignRight; text: (root.cfg_NetOffsetX >= 0 ? "+" : "") + Math.round(root.cfg_NetOffsetX * 100) + "%" }
        }
        FitRow {
            Kirigami.FormData.label: "Зсув Y:"
            visible: root.cfg_NetEnabled && root.netAdvOpen
            FitSlider { from: -0.45; to: 0.45; stepSize: 0.01; value: root.cfg_NetOffsetY; onMoved: root.cfg_NetOffsetY = value }
            QQC2.Label { Layout.minimumWidth: 40; horizontalAlignment: Text.AlignRight; text: (root.cfg_NetOffsetY >= 0 ? "+" : "") + Math.round(root.cfg_NetOffsetY * 100) + "%" }
        }

        FitRow {
            Kirigami.FormData.label: "Фон картки:"
            visible: root.cfg_NetEnabled && root.netAdvOpen
            FitSlider { from: -0.05; to: 1.0; stepSize: 0.05; value: root.cfg_NetBgOpacity < 0 ? -0.05 : root.cfg_NetBgOpacity; onMoved: root.cfg_NetBgOpacity = value < 0 ? -1.0 : value }
            QQC2.Label { Layout.minimumWidth: 44; horizontalAlignment: Text.AlignRight; text: root.cfg_NetBgOpacity < 0 ? "Авто" : Math.round(root.cfg_NetBgOpacity * 100) + "%" }
        }

        FitRow {
            Kirigami.FormData.label: "Колір фону:"
            visible: root.cfg_NetEnabled && root.netAdvOpen && root.cfg_NetBgOpacity >= 0
            Rectangle { width: 24; height: 24; radius: 4; color: root.cfg_NetBgColor; border.width: 1; border.color: Kirigami.Theme.disabledTextColor }
            FitTextField { text: root.cfg_NetBgColor; onEditingFinished: root.cfg_NetBgColor = text }
            QQC2.Button { text: "Палітра…"; onClicked: root.openColorPicker("netBg", root.cfg_NetBgColor) }
        }

        FitRow {
            Kirigami.FormData.label: "Заокруглення:"
            visible: root.cfg_NetEnabled && root.netAdvOpen
            FitSlider { from: -1; to: 40; stepSize: 1; value: root.cfg_NetRadius; onMoved: root.cfg_NetRadius = Math.round(value) }
            QQC2.Label { Layout.minimumWidth: 44; horizontalAlignment: Text.AlignRight; text: root.cfg_NetRadius < 0 ? "Авто" : root.cfg_NetRadius + " px" }
        }

        FitRow {
            Kirigami.FormData.label: "Товщина рамки:"
            visible: root.cfg_NetEnabled && root.netAdvOpen
            FitSlider { from: -1; to: 5; stepSize: 1; value: root.cfg_NetBorderWidth; onMoved: root.cfg_NetBorderWidth = Math.round(value) }
            QQC2.Label { Layout.minimumWidth: 44; horizontalAlignment: Text.AlignRight; text: root.cfg_NetBorderWidth < 0 ? "Авто" : root.cfg_NetBorderWidth + " px" }
        }

        // ─── Заряд пристроїв (Батарея / Bluetooth — UPower) ───────────────────
        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: "Заряд пристроїв (Ноутбук, Bluetooth-навушники, миша, геймпад)"
        }

        WrapCheckBox {
            Kirigami.FormData.label: "Заряд пристроїв:"
            text: "Показувати рівень заряду батареї та бездротових девайсів (UPower)"
            checked: root.cfg_DevEnabled
            onToggled: root.cfg_DevEnabled = checked
        }

        FitComboBox {
            Kirigami.FormData.label: "Стиль:"
            enabled: root.cfg_DevEnabled
            model: root.widgetStyles; textRole: "label"
            currentIndex: root.optionIndex(root.widgetStyles, root.cfg_DevStyle)
            onActivated: root.cfg_DevStyle = root.widgetStyles[currentIndex].value
        }

        FitComboBox {
            Kirigami.FormData.label: "Позиція:"
            enabled: root.cfg_DevEnabled
            model: root.widgetPositions; textRole: "label"
            currentIndex: root.optionIndex(root.widgetPositions, root.cfg_DevPosition)
            onActivated: root.cfg_DevPosition = root.widgetPositions[currentIndex].value
        }

        FitRow {
            Kirigami.FormData.label: "Масштаб:"
            enabled: root.cfg_DevEnabled
            FitSlider { from: 0.6; to: 1.8; stepSize: 0.05; value: root.cfg_DevScale; onMoved: root.cfg_DevScale = value }
            QQC2.Label { Layout.minimumWidth: Kirigami.Units.gridUnit * 3; horizontalAlignment: Text.AlignRight; text: Math.round(root.cfg_DevScale * 100) + "%" }
        }

        FitRow {
            Kirigami.FormData.label: "Прозорість:"
            enabled: root.cfg_DevEnabled
            FitSlider { from: 0.05; to: 1.0; stepSize: 0.05; value: root.cfg_DevOpacity; onMoved: root.cfg_DevOpacity = value }
            QQC2.Label { Layout.minimumWidth: Kirigami.Units.gridUnit * 3; horizontalAlignment: Text.AlignRight; text: Math.round(root.cfg_DevOpacity * 100) + "%" }
        }

        FitComboBox {
            Kirigami.FormData.label: "Колір:"
            enabled: root.cfg_DevEnabled
            model: root.widgetColorModes; textRole: "label"
            currentIndex: root.optionIndex(root.widgetColorModes, root.cfg_DevColorMode)
            onActivated: root.cfg_DevColorMode = root.widgetColorModes[currentIndex].value
        }

        FitRow {
            Kirigami.FormData.label: "Колір (#HEX):"
            visible: root.cfg_DevEnabled && root.cfg_DevColorMode === "custom"
            Rectangle { width: 24; height: 24; radius: 4; color: root.cfg_DevCustomColor; border.width: 1; border.color: Kirigami.Theme.disabledTextColor }
            FitTextField { text: root.cfg_DevCustomColor; onEditingFinished: root.cfg_DevCustomColor = text }
            QQC2.Button { text: "Палітра…"; onClicked: root.openColorPicker("dev", root.cfg_DevCustomColor) }
        }

        Flow {
            Kirigami.FormData.label: "Відображення:"
            enabled: root.cfg_DevEnabled
            Layout.fillWidth: true; Layout.minimumWidth: 0; Layout.preferredWidth: 0
            spacing: Kirigami.Units.largeSpacing

            QQC2.CheckBox { text: "Шкали заряду";         checked: root.cfg_DevShowBars;      onToggled: root.cfg_DevShowBars = checked }
            QQC2.CheckBox { text: "Залишок часу";         checked: root.cfg_DevShowTimeLeft;  onToggled: root.cfg_DevShowTimeLeft = checked }
            QQC2.CheckBox { text: "Показувати, якщо пусто"; checked: root.cfg_DevShowWhenEmpty; onToggled: root.cfg_DevShowWhenEmpty = checked }
        }

        WrapCheckBox {
            Kirigami.FormData.label: "🎵 Реакція на музику:"
            enabled: root.cfg_DevEnabled
            text: "Пульсація віджета заряду в такт кіку"
            checked: root.cfg_DevAudioReact
            onToggled: {
                root.cfg_DevAudioReact = checked
                if (checked && !root.cfg_AudioReactive) root.cfg_AudioReactive = true
            }
        }

        FitRow {
            Kirigami.FormData.label: "Сила реакції:"
            visible: root.cfg_DevEnabled && root.cfg_DevAudioReact
            FitSlider { from: 0.1; to: 2.0; stepSize: 0.05; value: root.cfg_DevAudioStrength; onMoved: root.cfg_DevAudioStrength = value }
            QQC2.Label { Layout.minimumWidth: Kirigami.Units.gridUnit * 3.5; horizontalAlignment: Text.AlignRight; text: Math.round(root.cfg_DevAudioStrength * 100) + "%" }
        }

        QQC2.Button {
            Kirigami.FormData.label: ""
            visible: root.cfg_DevEnabled
            flat: true
            text: (root.devAdvOpen ? "▾ " : "▸ ") + "Розширена кастомізація пристроїв (шрифт, зсув X/Y, фон, кути, рамка)"
            onClicked: root.devAdvOpen = !root.devAdvOpen
        }

        FitRow {
            Kirigami.FormData.label: "Шрифт:"
            visible: root.cfg_DevEnabled && root.devAdvOpen
            FitComboBox {
                model: root.quickClockFonts; textRole: "label"
                currentIndex: root.optionIndex(root.quickClockFonts, root.cfg_DevFont)
                onActivated: root.cfg_DevFont = root.quickClockFonts[currentIndex].value
            }
            QQC2.Button {
                text: "Шрифти…"
                onClicked: {
                    clockFontDialog.targetKey = "dev"
                    clockFontDialog.selectedFont = Qt.font({ family: root.cfg_DevFont || "sans-serif", pointSize: 14 })
                    clockFontDialog.open()
                }
            }
        }

        FitRow {
            Kirigami.FormData.label: "Зсув X:"
            visible: root.cfg_DevEnabled && root.devAdvOpen
            FitSlider { from: -0.45; to: 0.45; stepSize: 0.01; value: root.cfg_DevOffsetX; onMoved: root.cfg_DevOffsetX = value }
            QQC2.Label { Layout.minimumWidth: 40; horizontalAlignment: Text.AlignRight; text: (root.cfg_DevOffsetX >= 0 ? "+" : "") + Math.round(root.cfg_DevOffsetX * 100) + "%" }
        }
        FitRow {
            Kirigami.FormData.label: "Зсув Y:"
            visible: root.cfg_DevEnabled && root.devAdvOpen
            FitSlider { from: -0.45; to: 0.45; stepSize: 0.01; value: root.cfg_DevOffsetY; onMoved: root.cfg_DevOffsetY = value }
            QQC2.Label { Layout.minimumWidth: 40; horizontalAlignment: Text.AlignRight; text: (root.cfg_DevOffsetY >= 0 ? "+" : "") + Math.round(root.cfg_DevOffsetY * 100) + "%" }
        }

        FitRow {
            Kirigami.FormData.label: "Фон картки:"
            visible: root.cfg_DevEnabled && root.devAdvOpen
            FitSlider { from: -0.05; to: 1.0; stepSize: 0.05; value: root.cfg_DevBgOpacity < 0 ? -0.05 : root.cfg_DevBgOpacity; onMoved: root.cfg_DevBgOpacity = value < 0 ? -1.0 : value }
            QQC2.Label { Layout.minimumWidth: 44; horizontalAlignment: Text.AlignRight; text: root.cfg_DevBgOpacity < 0 ? "Авто" : Math.round(root.cfg_DevBgOpacity * 100) + "%" }
        }

        FitRow {
            Kirigami.FormData.label: "Колір фону:"
            visible: root.cfg_DevEnabled && root.devAdvOpen && root.cfg_DevBgOpacity >= 0
            Rectangle { width: 24; height: 24; radius: 4; color: root.cfg_DevBgColor; border.width: 1; border.color: Kirigami.Theme.disabledTextColor }
            FitTextField { text: root.cfg_DevBgColor; onEditingFinished: root.cfg_DevBgColor = text }
            QQC2.Button { text: "Палітра…"; onClicked: root.openColorPicker("devBg", root.cfg_DevBgColor) }
        }

        FitRow {
            Kirigami.FormData.label: "Заокруглення:"
            visible: root.cfg_DevEnabled && root.devAdvOpen
            FitSlider { from: -1; to: 40; stepSize: 1; value: root.cfg_DevRadius; onMoved: root.cfg_DevRadius = Math.round(value) }
            QQC2.Label { Layout.minimumWidth: 44; horizontalAlignment: Text.AlignRight; text: root.cfg_DevRadius < 0 ? "Авто" : root.cfg_DevRadius + " px" }
        }

        FitRow {
            Kirigami.FormData.label: "Товщина рамки:"
            visible: root.cfg_DevEnabled && root.devAdvOpen
            FitSlider { from: -1; to: 5; stepSize: 1; value: root.cfg_DevBorderWidth; onMoved: root.cfg_DevBorderWidth = Math.round(value) }
            QQC2.Label { Layout.minimumWidth: 44; horizontalAlignment: Text.AlignRight; text: root.cfg_DevBorderWidth < 0 ? "Авто" : root.cfg_DevBorderWidth + " px" }
        }

        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: "Користувацькі скрипти-віджети (QML / JS)"
        }

        WrapCheckBox {
            Kirigami.FormData.label: "Скрипти-віджети:"
            text: "Дозволити користувацькі QML/JS-віджети (~/.config/rwall/widgets/*.qml)"
            checked: root.cfg_CustomWidgetsEnabled
            onToggled: root.cfg_CustomWidgetsEnabled = checked
        }

        QQC2.Label {
            Kirigami.FormData.label: ""
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            wrapMode: Text.WordWrap
            opacity: 0.72
            font.pixelSize: Math.max(10, Kirigami.Theme.smallFont.pixelSize)
            text: "Безпека: вмикайте лише власні або перевірені QML-скрипти. Кожен скрипт отримує об'єкт rwall (audioBands, audioKick, accentColor, MPRIS, weather, paused) та працює у Plasma 6 і rwall-daemon."
        }

        Flow {
            Kirigami.FormData.label: "Керування:"
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            Layout.preferredWidth: 0
            spacing: Kirigami.Units.smallSpacing

            QQC2.Button {
                text: "Встановити приклади"
                onClicked: root.installStarterScripts()
            }
            QQC2.Button {
                text: "Папка widgets/"
                onClicked: rwallTools.openFolderInFileManager(rwallTools.userWidgetsDir())
            }
            QQC2.Button {
                text: "Оновити список"
                onClicked: root.reloadUserScripts()
            }
        }

        ColumnLayout {
            Kirigami.FormData.label: "Знайдені віджети:"
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            Layout.preferredWidth: 0
            spacing: 4

            Repeater {
                model: root.userWidgetsList

                WrapCheckBox {
                    enabled: root.cfg_CustomWidgetsEnabled
                    checked: root.isCustomWidgetEnabled(modelData.path)
                    text: modelData.name + (modelData.description ? (" — " + modelData.description) : (" (" + modelData.fileName + ")"))
                    onToggled: root.toggleCustomWidget(modelData.path, checked)
                }
            }

            QQC2.Label {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                wrapMode: Text.WordWrap
                visible: root.userWidgetsList.length === 0
                opacity: 0.65
                font.pixelSize: Math.max(10, Kirigami.Theme.smallFont.pixelSize)
                text: "Поки немає .qml скриптів у ~/.config/rwall/widgets/ — натисніть «Встановити приклади», щоб додати готовий Audio Greeting HUD."
            }
        }
    }

    // =========================================================================
    // TAB 4: ПРОФІЛІ ТА ТЕМИ (Профілі в UI, День/Ніч, .rwall Експорт / Імпорт)
    // =========================================================================
    FitForm {
        visible: tabBar.currentIndex === 4

        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: "Збережені профілі (шпалера + ефекти + аудіо + віджети)"
        }

        FitRow {
            Kirigami.FormData.label: "Новий профіль:"

            FitTextField {
                id: newProfileName
                placeholderText: "Наприклад: Робота, Музика, Ніч, Кіберпанк…"
            }

            QQC2.Button {
                text: "Зберегти"
                enabled: newProfileName.text.trim().length > 0
                onClicked: {
                    const nm = newProfileName.text.trim()
                    const ok = rwallTools.saveProfileJson(nm, JSON.stringify(root.buildProfileObject()))
                    if (ok) {
                        newProfileName.text = ""
                        root.reloadProfiles()
                        root.profileStatusMsg = "Профіль «" + nm + "» збережено"
                    } else {
                        root.profileStatusMsg = "Не вдалося зберегти профіль"
                    }
                }
            }
        }

        QQC2.Frame {
            Kirigami.FormData.label: "Список профілів:"
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            Layout.preferredWidth: 0
            Layout.preferredHeight: Kirigami.Units.gridUnit * 8
            padding: 2

            QQC2.ScrollView {
                anchors.fill: parent
                clip: true

                ListView {
                    id: profilesList
                    width: parent.width
                    model: root.profileNames
                    delegate: QQC2.ItemDelegate {
                        width: profilesList.width
                        contentItem: RowLayout {
                            spacing: Kirigami.Units.smallSpacing

                            QQC2.Label {
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                text: modelData
                                font.bold: true
                                elide: Text.ElideRight
                            }

                            QQC2.Button {
                                text: "Застосувати"
                                onClicked: {
                                    const p = root.profilesMap[modelData]
                                    root.applyProfileObjectToCfg(p, null)
                                    rwallTools.loadProfile(modelData, "")
                                    root.profileStatusMsg = "Застосовано профіль «" + modelData + "» (натисніть Застосувати внизу)"
                                }
                            }

                            QQC2.Button {
                                text: "Оновити"
                                onClicked: {
                                    if (rwallTools.saveProfileJson(modelData, JSON.stringify(root.buildProfileObject()))) {
                                        root.reloadProfiles()
                                        root.profileStatusMsg = "Профіль «" + modelData + "» оновлено"
                                    }
                                }
                            }

                            QQC2.Button {
                                text: "✕"
                                onClicked: {
                                    if (rwallTools.deleteProfile(modelData)) {
                                        root.reloadProfiles()
                                        root.profileStatusMsg = "Профіль «" + modelData + "» видалено"
                                    }
                                }
                            }
                        }
                    }
                }
            }

            QQC2.Label {
                anchors.centerIn: parent
                width: parent.width - 16
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                visible: root.profileNames.length === 0
                text: "Ще немає збережених профілів — створіть перший вище"
                opacity: 0.65
            }
        }

        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: "Автоматичний розклад «День / Ніч»"
        }

        WrapCheckBox {
            Kirigami.FormData.label: "Розклад:"
            text: "Автоматично перемикати профілі залежно від часу доби"
            checked: root.dnEnabled
            onToggled: {
                root.dnEnabled = checked
                root.saveDayNightSchedule()
            }
        }

        FitRow {
            Kirigami.FormData.label: "Ранок (з год):"
            enabled: root.dnEnabled

            QQC2.SpinBox { from: 0; to: 23; value: root.dnMorningHour; onValueModified: root.dnMorningHour = value }
            FitComboBox {
                model: root.profileSlotOptions()
                currentIndex: root.profileSlotIndex(root.dnMorning)
                onActivated: root.dnMorning = currentIndex === 0 ? "" : root.profileNames[currentIndex - 1]
            }
        }

        FitRow {
            Kirigami.FormData.label: "День (з год):"
            enabled: root.dnEnabled

            QQC2.SpinBox { from: 0; to: 23; value: root.dnDayHour; onValueModified: root.dnDayHour = value }
            FitComboBox {
                model: root.profileSlotOptions()
                currentIndex: root.profileSlotIndex(root.dnDay)
                onActivated: root.dnDay = currentIndex === 0 ? "" : root.profileNames[currentIndex - 1]
            }
        }

        FitRow {
            Kirigami.FormData.label: "Вечір (з год):"
            enabled: root.dnEnabled

            QQC2.SpinBox { from: 0; to: 23; value: root.dnEveningHour; onValueModified: root.dnEveningHour = value }
            FitComboBox {
                model: root.profileSlotOptions()
                currentIndex: root.profileSlotIndex(root.dnEvening)
                onActivated: root.dnEvening = currentIndex === 0 ? "" : root.profileNames[currentIndex - 1]
            }
        }

        FitRow {
            Kirigami.FormData.label: "Ніч (з год):"
            enabled: root.dnEnabled

            QQC2.SpinBox { from: 0; to: 23; value: root.dnNightHour; onValueModified: root.dnNightHour = value }
            FitComboBox {
                model: root.profileSlotOptions()
                currentIndex: root.profileSlotIndex(root.dnNight)
                onActivated: root.dnNight = currentIndex === 0 ? "" : root.profileNames[currentIndex - 1]
            }
        }

        QQC2.Button {
            Kirigami.FormData.label: ""
            text: "Зберегти розклад «День / Ніч»"
            onClicked: root.saveDayNightSchedule()
        }

        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: "Переносимі пакети тем (.rwall)"
        }

        Flow {
            Kirigami.FormData.label: "Пакет .rwall:"
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            Layout.preferredWidth: 0
            spacing: Kirigami.Units.smallSpacing

            QQC2.Button {
                text: "Експортувати (.rwall)…"
                onClicked: packExportDialog.open()
            }

            QQC2.Button {
                text: "Імпортувати (.rwall)…"
                onClicked: packImportDialog.open()
            }
        }

        QQC2.Label {
            visible: root.profileStatusMsg.length > 0
            text: root.profileStatusMsg
            font.bold: true
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            Layout.preferredWidth: 0
        }
    }

    // =========================================================================
    // TAB 5: ГРАФІКА, ЕНЕРГІЯ ТА CLI (FPS, AA, Постобробка, Освітлення, Відбиття, Автопауза)
    // =========================================================================
    FitForm {
        visible: tabBar.currentIndex === 5

        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: "Графіка та якість рендеру"
        }

        FitComboBox {
            Kirigami.FormData.label: "Ліміт FPS:"
            model: root.fpsLimitOptions
            textRole: "label"
            currentIndex: root.optionIndex(root.fpsLimitOptions, root.cfg_FpsLimit)
            onActivated: root.cfg_FpsLimit = root.fpsLimitOptions[currentIndex].value
        }

        FitComboBox {
            Kirigami.FormData.label: "Згладжування:"
            model: root.antiAliasingOptions
            textRole: "label"
            currentIndex: root.optionIndex(root.antiAliasingOptions, root.cfg_AntiAliasing)
            onActivated: root.cfg_AntiAliasing = root.antiAliasingOptions[currentIndex].value
        }

        FitComboBox {
            Kirigami.FormData.label: "Постобробка:"
            model: root.postProcessingOptions
            textRole: "label"
            currentIndex: root.optionIndex(root.postProcessingOptions, root.cfg_PostProcessing)
            onActivated: root.cfg_PostProcessing = root.postProcessingOptions[currentIndex].value
        }

        FitComboBox {
            Kirigami.FormData.label: "Освітлення:"
            model: root.lightingModeOptions
            textRole: "label"
            currentIndex: root.optionIndex(root.lightingModeOptions, root.cfg_LightingMode)
            onActivated: root.cfg_LightingMode = root.lightingModeOptions[currentIndex].value
        }

        FitComboBox {
            Kirigami.FormData.label: "Відбиття:"
            model: root.reflectionModeOptions
            textRole: "label"
            currentIndex: root.optionIndex(root.reflectionModeOptions, root.cfg_ReflectionMode)
            onActivated: root.cfg_ReflectionMode = root.reflectionModeOptions[currentIndex].value
        }

        FitRow {
            Kirigami.FormData.label: "Сила графіки:"
            visible: root.cfg_PostProcessing > 0 || root.cfg_LightingMode > 0 || root.cfg_ReflectionMode > 0

            FitSlider {
                from: 0.1
                to: 1.5
                stepSize: 0.05
                value: root.cfg_GraphicsStrength
                onMoved: root.cfg_GraphicsStrength = value
            }
            QQC2.Label {
                text: Math.round(root.cfg_GraphicsStrength * 100) + "%"
                Layout.minimumWidth: 44
                horizontalAlignment: Text.AlignRight
            }
        }

        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: "Продуктивність відео (VA-API / NVDEC)"
        }

        WrapCheckBox {
            Kirigami.FormData.label: "GPU-декодування:"
            text: "Апаратне GPU-декодування відео (VA-API / NVIDIA NVDEC; авто-fallback на CPU)"
            checked: root.cfg_HwAccel
            onToggled: {
                root.cfg_HwAccel = checked
                rwallTools.setHwAccel(checked)
            }
        }

        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: "Ігровий режим та енергозбереження (0% CPU / GPU)"
        }

        WrapCheckBox { Kirigami.FormData.label: "GameMode:";         text: "Автопауза при запуску ігор (Feral gamemoded / gamemoderun)"; checked: root.cfg_GameModeAutoPause; onToggled: root.cfg_GameModeAutoPause = checked }
        WrapCheckBox { Kirigami.FormData.label: "Повний екран:";     text: "Автопауза, коли відкрите повноекранне вікно"; checked: root.cfg_PauseOnFullscreen; onToggled: root.cfg_PauseOnFullscreen = checked }
        WrapCheckBox { Kirigami.FormData.label: "Розгорнуті вікна:"; text: "Автопауза, коли будь-яке вікно розгорнуте на весь екран"; checked: root.cfg_PauseOnMaximized; onToggled: root.cfg_PauseOnMaximized = checked }
        WrapCheckBox { Kirigami.FormData.label: "Блокування:";       text: "Автопауза робочого столу, коли екран заблоковано"; checked: root.cfg_PauseOnLockScreen; onToggled: root.cfg_PauseOnLockScreen = checked }
        WrapCheckBox { Kirigami.FormData.label: "Батарея (UPower):"; text: "Автопауза при роботі ноутбука від акумулятора"; checked: root.cfg_PauseOnBattery; onToggled: root.cfg_PauseOnBattery = checked }

        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: "Керування з терміналу (rwall CLI)"
        }

        QQC2.Label { Kirigami.FormData.label: "Шпалера:";     text: "rwall img <file> -t wave -d 0.8"; opacity: 0.8; font.family: "monospace"; wrapMode: Text.WrapAnywhere; Layout.fillWidth: true; Layout.minimumWidth: 0; Layout.preferredWidth: 0 }
        QQC2.Label { Kirigami.FormData.label: "Візуалізатор:"; text: "rwall viz --color auto --eq-color \"#FF00AA\" --eq-style led"; opacity: 0.8; font.family: "monospace"; wrapMode: Text.WrapAnywhere; Layout.fillWidth: true; Layout.minimumWidth: 0; Layout.preferredWidth: 0 }
        QQC2.Label { Kirigami.FormData.label: "Профілі:";     text: "rwall profile save chill | rwall day-night on"; opacity: 0.8; font.family: "monospace"; wrapMode: Text.WrapAnywhere; Layout.fillWidth: true; Layout.minimumWidth: 0; Layout.preferredWidth: 0 }
        QQC2.Label { Kirigami.FormData.label: "Теми .rwall:"; text: "rwall pack export mytheme.rwall | rwall pack import mytheme.rwall"; opacity: 0.8; font.family: "monospace"; wrapMode: Text.WrapAnywhere; Layout.fillWidth: true; Layout.minimumWidth: 0; Layout.preferredWidth: 0 }
    }

    // ─── Dialogs ───────────────────────────────────────────────────────────────
    FileDialog {
        id: fileDialog
        title: "Оберіть зображення, анімацію або відео для RWall"
        nameFilters: [
            "All supported (*.png *.jpg *.jpeg *.webp *.gif *.bmp *.qoi *.mp4 *.webm *.mkv *.mov *.m4v *.avi)",
            "Videos (*.mp4 *.webm *.mkv *.mov *.m4v *.avi)",
            "Images & GIFs (*.png *.jpg *.jpeg *.webp *.gif *.bmp *.qoi)",
            "All files (*)"
        ]
        onAccepted: root.cfg_Image = root.urlToLocalPath(selectedFile)
    }

    FolderDialog {
        id: galleryFolderDialog
        title: "Оберіть папку для галереї шпалер RWall"
        onAccepted: root.cfg_GalleryDir = root.urlToLocalPath(selectedFolder)
    }

    FolderDialog {
        id: folderDialog
        title: "Оберіть папку для плейлиста RWall"
        onAccepted: root.cfg_PlaylistDir = root.urlToLocalPath(selectedFolder)
    }

    FileDialog {
        id: overlayFileDialog
        title: "Оберіть GIF, відео або прозорий PNG як ефект-накладання"
        nameFilters: [
            "Overlay media (*.gif *.webp *.mp4 *.webm *.mkv *.mov *.png *.apng)",
            "Videos (*.mp4 *.webm *.mkv *.mov)",
            "Animated & PNG (*.gif *.webp *.png)",
            "All files (*)"
        ]
        onAccepted: root.cfg_OverlaySource = root.urlToLocalPath(selectedFile)
    }

    FileDialog {
        id: shaderFileDialog
        title: "Оберіть користувацький GLSL-шейдер (.glsl, .frag або .qsb)"
        nameFilters: ["RWall Shaders (*.glsl *.frag *.qsb)", "All files (*)"]
        onAccepted: root.selectUserShaderPath(root.urlToLocalPath(selectedFile))
    }

    FileDialog {
        id: ambientFileDialog
        title: "Оберіть аудіофайл атмосфери (дощ, ліс, вогонь тощо)"
        nameFilters: [
            "Audio files (*.mp3 *.ogg *.opus *.flac *.wav *.m4a *.aac *.webm *.mp4)",
            "All files (*)"
        ]
        onAccepted: {
            root.cfg_AmbientSource = root.urlToLocalPath(selectedFile)
            root.cfg_AmbientEnabled = true
        }
    }

    FileDialog {
        id: packExportDialog
        title: "Експортувати тему RWall (.rwall)"
        fileMode: FileDialog.SaveFile
        defaultSuffix: "rwall"
        nameFilters: ["RWall Theme Pack (*.rwall)"]
        onAccepted: {
            const dest = root.urlToLocalPath(selectedFile)
            const res = JSON.parse(rwallTools.exportPack(
                dest,
                newProfileName.text.trim(),
                JSON.stringify(root.buildProfileObject()),
                root.cfg_CustomShader,
                JSON.stringify(root.buildUiConfigObject())
            ))
            root.profileStatusMsg = res.ok
                ? ("Експортовано тему: " + res.path)
                : ("Помилка експорту: " + (res.error || "невідома"))
        }
    }

    FileDialog {
        id: packImportDialog
        title: "Імпортувати тему RWall (.rwall)"
        fileMode: FileDialog.OpenFile
        nameFilters: ["RWall Theme Pack (*.rwall)", "All files (*)"]
        onAccepted: {
            const src = root.urlToLocalPath(selectedFile)
            const res = JSON.parse(rwallTools.importPack(src, true))
            if (res.ok) {
                root.applyProfileObjectToCfg(res.profile, res.ui_config)
                root.reloadProfiles()
                root.profileStatusMsg = "Імпортовано тему «" + res.name + "» та збережено як профіль!"
            } else {
                root.profileStatusMsg = "Помилка імпорту: " + (res.error || "невідома")
            }
        }
    }

    ColorDialog {
        id: colorDialog
        property string targetKey: ""
        title: "Оберіть колір"
        onAccepted: {
            const hex = selectedColor.toString().toUpperCase()
            if (targetKey === "eq") root.cfg_EqCustomColor = hex
            else if (targetKey === "circle") root.cfg_VizCustomColor = hex
            else if (targetKey === "clock") root.cfg_ClockCustomColor = hex
            else if (targetKey === "sysmon") root.cfg_SysMonCustomColor = hex
            else if (targetKey === "weather") root.cfg_WeatherCustomColor = hex
            else if (targetKey === "vignette") root.cfg_VignetteColor = hex
            else if (targetKey === "clockBg") root.cfg_ClockBgColor = hex
            else if (targetKey === "sysmonBg") root.cfg_SysMonBgColor = hex
            else if (targetKey === "weatherBg") root.cfg_WeatherBgColor = hex
            else if (targetKey === "net") root.cfg_NetCustomColor = hex
            else if (targetKey === "netBg") root.cfg_NetBgColor = hex
            else if (targetKey === "dev") root.cfg_DevCustomColor = hex
            else if (targetKey === "devBg") root.cfg_DevBgColor = hex
        }
    }

    FontDialog {
        id: clockFontDialog
        property string targetKey: "clock"
        title: "Оберіть шрифт для віджета RWall"
        onAccepted: {
            if (targetKey === "sysmon") root.cfg_SysMonFont = selectedFont.family
            else if (targetKey === "weather") root.cfg_WeatherFont = selectedFont.family
            else if (targetKey === "net") root.cfg_NetFont = selectedFont.family
            else if (targetKey === "dev") root.cfg_DevFont = selectedFont.family
            else root.cfg_ClockFont = selectedFont.family
        }
    }
}
