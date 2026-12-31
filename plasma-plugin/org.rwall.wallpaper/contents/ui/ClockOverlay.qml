import QtQuick
import QtQuick.Effects

Item {
    id: clockRoot

    property bool active: false
    property string clockStyle: "minimal"    // minimal | glass | neon | analog | cyber | glitch | retro_led | aurora | flip
    property string clockEffect: "none"      // none | glow | glitch | pulse | shadow3d
    property string clockPosition: "top-right"
    property double clockScale: 1.0
    property double clockOpacity: 0.92
    property bool showSeconds: false
    onShowSecondsChanged: {
        clockRoot.now = new Date()
        if (clockRoot.isAnalog) {
            analogCanvas.requestPaint()
        }
    }
    property bool showDate: true
    property bool use24Hour: true
    property string colorMode: "white"       // white | auto | custom
    property color customColor: "#FFFFFF"
    property color accentColor: "#73D9FF"
    property string fontFamily: ""
    property string fontWeight: "auto"       // auto | light | normal | demibold | bold
    property double offsetX: 0.0             // -0.45 .. +0.45 screen width fine offset
    property double offsetY: 0.0             // -0.45 .. +0.45 screen height fine offset
    property double bgOpacity: -1.0          // -1 = style default, 0..1 = custom card backdrop opacity
    property color bgColor: "#0D1018"
    property int cornerRadius: -1            // -1 = style default, 0..48 = custom corner radius
    property int borderWidth: -1             // -1 = style default, 0..5 = custom border width
    property double letterSpacing: 0.0       // -2..14 px extra typography tracking
    property bool audioReactEnabled: false
    property double audioKick: 0.0
    property bool paused: false

    visible: active && width > 120 && height > 120
    opacity: visible ? 1.0 : 0.0

    readonly property bool isAnalog: clockStyle === "analog"
    readonly property bool isGlass: clockStyle === "glass"
    readonly property bool isNeon: clockStyle === "neon"
    readonly property bool isCyber: clockStyle === "cyber"
    readonly property bool isGlitchStyle: clockStyle === "glitch"
    readonly property bool isRetroLed: clockStyle === "retro_led"
    readonly property bool isAurora: clockStyle === "aurora"
    readonly property bool isFlip: clockStyle === "flip"

    readonly property bool useGpuGlow: isNeon || isRetroLed || isCyber || isAurora || clockEffect === "glow"
    readonly property bool useGlitchFx: isGlitchStyle || clockEffect === "glitch"
    readonly property bool usePulseFx: isNeon || clockEffect === "pulse"
    readonly property bool useShadow3d: clockEffect === "shadow3d"

    property date now: new Date()
    readonly property color resolvedColor: {
        if (colorMode === "auto") return accentColor
        if (colorMode === "custom") return customColor
        return "#FFFFFF"
    }
    readonly property color neonHaloColor: {
        if (isRetroLed && colorMode === "white") return "#FF4D4D"
        if (colorMode === "white") return "#59D9FF"
        return resolvedColor
    }
    readonly property string resolvedFontFamily: {
        if (fontFamily && fontFamily.trim().length > 0) return fontFamily.trim()
        if (isCyber || isRetroLed) return "monospace"
        return ""
    }
    readonly property int resolvedFontWeight: {
        if (fontWeight === "light") return Font.Light
        if (fontWeight === "normal") return Font.Normal
        if (fontWeight === "demibold") return Font.DemiBold
        if (fontWeight === "bold") return Font.Bold
        if (isFlip) return Font.Bold
        return clockStyle === "minimal" ? Font.Light : Font.DemiBold
    }

    readonly property double unitScale: Math.max(0.45, Math.min(2.2, clockScale * Math.min(width / 1920.0, height / 1080.0)))
    readonly property int marginPx: Math.round(Math.max(24, Math.min(width, height) * 0.055))
    readonly property int glowPad: Math.round(30 * unitScale)

    property double pulseFactor: 1.0
    SequentialAnimation on pulseFactor {
        running: clockRoot.visible && clockRoot.usePulseFx && !clockRoot.paused
        loops: Animation.Infinite
        NumberAnimation { from: 0.84; to: 1.0; duration: 2000; easing.type: Easing.InOutSine }
        NumberAnimation { from: 1.0; to: 0.84; duration: 2000; easing.type: Easing.InOutSine }
    }

    // Periodic glitch RGB-split burst for Glitch style / Glitch effect
    property double glitchShift: 0.0
    property double glitchJitterY: 0.0
    Timer {
        id: glitchTimer
        interval: 180
        running: clockRoot.visible && clockRoot.useGlitchFx && !clockRoot.paused
        repeat: true
        onTriggered: {
            const r = Math.random()
            if (r > 0.78) {
                clockRoot.glitchShift = (2.5 + Math.random() * 5.5) * clockRoot.unitScale
                clockRoot.glitchJitterY = (Math.random() - 0.5) * 3.0 * clockRoot.unitScale
            } else if (r > 0.52) {
                clockRoot.glitchShift = 1.6 * clockRoot.unitScale
                clockRoot.glitchJitterY = 0.0
            } else {
                clockRoot.glitchShift = 0.6 * clockRoot.unitScale
                clockRoot.glitchJitterY = 0.0
            }
        }
        onRunningChanged: {
            if (!running) {
                clockRoot.glitchShift = 0.0
                clockRoot.glitchJitterY = 0.0
            }
        }
    }

    function formatTime(d) {
        let h = d.getHours()
        let suffix = ""
        if (!use24Hour) {
            suffix = h >= 12 ? " PM" : " AM"
            h = h % 12
            if (h === 0) h = 12
        }
        const hh = use24Hour ? String(h).padStart(2, "0") : String(h)
        const mm = String(d.getMinutes()).padStart(2, "0")
        if (showSeconds) {
            const ss = String(d.getSeconds()).padStart(2, "0")
            return hh + ":" + mm + ":" + ss + suffix
        }
        return hh + ":" + mm + suffix
    }

    function formatDate(d) {
        return Qt.formatDate(d, "dddd, d MMMM")
    }

    function flipHours(d) {
        let h = d.getHours()
        if (!use24Hour) {
            h = h % 12
            if (h === 0) h = 12
            return String(h).padStart(2, "0")
        }
        return String(h).padStart(2, "0")
    }

    function flipMinutes(d) {
        return String(d.getMinutes()).padStart(2, "0")
    }

    function flipSeconds(d) {
        return String(d.getSeconds()).padStart(2, "0")
    }

    function flipAmPm(d) {
        if (use24Hour) return ""
        return d.getHours() >= 12 ? "PM" : "AM"
    }

    Timer {
        id: clockTimer
        interval: 1000
        running: clockRoot.visible && !clockRoot.paused
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            clockRoot.now = new Date()
            if (clockRoot.isAnalog) {
                analogCanvas.requestPaint()
            }
        }
    }

    Item {
        id: anchorBox
        width: clockCard.width + clockRoot.glowPad * 2
        height: clockCard.height + clockRoot.glowPad * 2
        opacity: clockRoot.clockOpacity * clockRoot.pulseFactor
        scale: 1.0 + Math.min(0.06, clockRoot.audioKick * 0.025)
        // Stable FBO flag (never toggled on per-beat audioKick to avoid GPU FBO thrashing)
        layer.enabled: clockRoot.useGpuGlow && (clockRoot.clockOpacity < 0.99)

        x: {
            let baseX = (clockRoot.width - clockCard.width) * 0.5
            if (clockRoot.clockPosition.indexOf("left") !== -1) baseX = clockRoot.marginPx
            else if (clockRoot.clockPosition.indexOf("right") !== -1) baseX = clockRoot.width - clockCard.width - clockRoot.marginPx
            return baseX + Math.round(clockRoot.offsetX * clockRoot.width) - clockRoot.glowPad
        }
        y: {
            let baseY = (clockRoot.height - clockCard.height) * 0.5
            if (clockRoot.clockPosition.indexOf("top") !== -1) baseY = clockRoot.marginPx
            else if (clockRoot.clockPosition.indexOf("bottom") !== -1) baseY = clockRoot.height - clockCard.height - clockRoot.marginPx
            return baseY + Math.round(clockRoot.offsetY * clockRoot.height) - clockRoot.glowPad
        }

        // True GPU Gaussian Neon Glow behind the clock (outer bloom — pulses with audio kick!)
        MultiEffect {
            visible: clockRoot.useGpuGlow
            source: clockRoot.useGpuGlow ? clockContainer : null
            anchors.fill: clockContainer
            blurEnabled: true
            blur: (clockRoot.isNeon || clockRoot.clockEffect === "glow") ? 1.0 : Math.min(1.0, 0.75 + clockRoot.audioKick * 0.25)
            blurMax: (clockRoot.isNeon || clockRoot.clockEffect === "glow") ? 42 : 28
            brightness: Math.min(0.85, 0.30 + clockRoot.audioKick * 0.42)
            colorization: (clockRoot.isNeon || clockRoot.isRetroLed) ? 0.85 : 0.58
            colorizationColor: clockRoot.neonHaloColor
            opacity: Math.min(1.0, ((clockRoot.isNeon || clockRoot.clockEffect === "glow") ? 0.88 : 0.65) + clockRoot.audioKick * 0.28)
        }

        // Tighter inner neon tube halo — source stays statically bound so beats modulate GPU opacity with 0 FBO reallocations
        MultiEffect {
            readonly property bool pipelineActive: clockRoot.isNeon || clockRoot.clockEffect === "glow" || clockRoot.audioReactEnabled
            opacity: (clockRoot.isNeon || clockRoot.clockEffect === "glow")
                ? Math.min(1.0, 0.78 + clockRoot.audioKick * 0.35)
                : Math.min(0.85, clockRoot.audioKick * 0.65)
            visible: pipelineActive && opacity > 0.01
            source: pipelineActive ? clockContainer : null
            anchors.fill: clockContainer
            blurEnabled: true
            blur: Math.min(1.0, 0.45 + clockRoot.audioKick * 0.35)
            blurMax: 18
            brightness: Math.min(0.8, 0.15 + clockRoot.audioKick * 0.50)
            colorization: 0.70
            colorizationColor: clockRoot.neonHaloColor
        }

        Item {
            id: clockContainer
            x: 0
            y: 0
            width: clockCard.width + clockRoot.glowPad * 2
            height: clockCard.height + clockRoot.glowPad * 2

            Rectangle {
                id: clockCard
                x: clockRoot.glowPad
                y: clockRoot.glowPad
                readonly property bool hasCardPadding: clockRoot.isGlass || clockRoot.isCyber || clockRoot.isRetroLed || clockRoot.isAurora || clockRoot.bgOpacity > 0.01 || clockRoot.borderWidth > 0
                width: clockRoot.isAnalog
                    ? Math.round(230 * clockRoot.unitScale)
                    : (clockRoot.isFlip
                        ? Math.round(flipCol.implicitWidth + (clockRoot.bgOpacity > 0.01 || clockRoot.borderWidth > 0 ? 36 : 16) * clockRoot.unitScale)
                        : Math.round(contentCol.implicitWidth + (hasCardPadding ? 56 * clockRoot.unitScale : 16 * clockRoot.unitScale)))
                height: clockRoot.isAnalog
                    ? Math.round((clockRoot.showDate ? 268 : 228) * clockRoot.unitScale)
                    : (clockRoot.isFlip
                        ? Math.round(flipCol.implicitHeight + (clockRoot.bgOpacity > 0.01 || clockRoot.borderWidth > 0 ? 28 : 14) * clockRoot.unitScale)
                        : Math.round(contentCol.implicitHeight + (hasCardPadding ? 36 * clockRoot.unitScale : 12 * clockRoot.unitScale)))
                radius: {
                    if (clockRoot.cornerRadius >= 0) return Math.round(clockRoot.cornerRadius * clockRoot.unitScale)
                    if (clockRoot.isCyber) return Math.round(4 * clockRoot.unitScale)
                    if (clockRoot.isRetroLed) return Math.round(12 * clockRoot.unitScale)
                    if (clockRoot.isGlass || clockRoot.isAurora || clockRoot.bgOpacity > 0.01 || clockRoot.borderWidth > 0) return Math.round(24 * clockRoot.unitScale)
                    return 0
                }
                color: {
                    if (clockRoot.bgOpacity >= 0.0) {
                        return Qt.rgba(clockRoot.bgColor.r, clockRoot.bgColor.g, clockRoot.bgColor.b, clockRoot.bgOpacity)
                    }
                    if (clockRoot.isGlass) return Qt.rgba(0.05, 0.06, 0.09, 0.46)
                    if (clockRoot.isCyber) return Qt.rgba(0.04, 0.07, 0.11, 0.56)
                    if (clockRoot.isRetroLed) return Qt.rgba(0.03, 0.03, 0.04, 0.76)
                    return "transparent"
                }
                border.width: {
                    if (clockRoot.borderWidth >= 0) return clockRoot.borderWidth
                    return (clockRoot.isGlass || clockRoot.isCyber || clockRoot.isRetroLed || clockRoot.isAurora) ? 1 : 0
                }
                border.color: {
                    if (clockRoot.isCyber) return Qt.rgba(clockRoot.neonHaloColor.r, clockRoot.neonHaloColor.g, clockRoot.neonHaloColor.b, 0.65)
                    if (clockRoot.isRetroLed) return Qt.rgba(clockRoot.neonHaloColor.r, clockRoot.neonHaloColor.g, clockRoot.neonHaloColor.b, 0.42)
                    if (clockRoot.isGlass || clockRoot.isAurora || clockRoot.borderWidth > 0) {
                        return Qt.rgba(clockRoot.resolvedColor.r, clockRoot.resolvedColor.g, clockRoot.resolvedColor.b, clockRoot.borderWidth > 0 ? 0.52 : 0.28)
                    }
                    return "transparent"
                }

                // Aurora multi-stop gradient card
                Rectangle {
                    anchors.fill: parent
                    radius: parent.radius
                    visible: clockRoot.isAurora
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: Qt.rgba(clockRoot.neonHaloColor.r * 0.55, clockRoot.neonHaloColor.g * 0.40, clockRoot.neonHaloColor.b * 0.85, 0.50) }
                        GradientStop { position: 0.5; color: Qt.rgba(0.14, 0.09, 0.28, 0.55) }
                        GradientStop { position: 1.0; color: Qt.rgba(clockRoot.resolvedColor.r * 0.35, clockRoot.resolvedColor.g * 0.60, clockRoot.resolvedColor.b * 0.78, 0.44) }
                    }
                }

                // Cyberpunk HUD corner brackets & scanline
                Item {
                    anchors.fill: parent
                    visible: clockRoot.isCyber
                    readonly property int bLen: Math.round(14 * clockRoot.unitScale)
                    readonly property int bThick: Math.max(2, Math.round(2 * clockRoot.unitScale))
                    readonly property color bCol: clockRoot.neonHaloColor

                    Rectangle { x: 0; y: 0; width: parent.bLen; height: parent.bThick; color: parent.bCol }
                    Rectangle { x: 0; y: 0; width: parent.bThick; height: parent.bLen; color: parent.bCol }
                    Rectangle { anchors.right: parent.right; y: 0; width: parent.bLen; height: parent.bThick; color: parent.bCol }
                    Rectangle { anchors.right: parent.right; y: 0; width: parent.bThick; height: parent.bLen; color: parent.bCol }
                    Rectangle { x: 0; anchors.bottom: parent.bottom; width: parent.bLen; height: parent.bThick; color: parent.bCol }
                    Rectangle { x: 0; anchors.bottom: parent.bottom; width: parent.bThick; height: parent.bLen; color: parent.bCol }
                    Rectangle { anchors.right: parent.right; anchors.bottom: parent.bottom; width: parent.bLen; height: parent.bThick; color: parent.bCol }
                    Rectangle { anchors.right: parent.right; anchors.bottom: parent.bottom; width: parent.bThick; height: parent.bLen; color: parent.bCol }

                    Rectangle {
                        width: parent.width - 4
                        height: 1
                        x: 2
                        color: Qt.rgba(clockRoot.neonHaloColor.r, clockRoot.neonHaloColor.g, clockRoot.neonHaloColor.b, 0.36)
                        NumberAnimation on y {
                            running: clockRoot.visible && clockRoot.isCyber && !clockRoot.paused
                            from: 2
                            to: Math.max(4, clockCard.height - 3)
                            duration: 3400
                            loops: Animation.Infinite
                        }
                    }
                }

                // Digital styles (minimal, glass, neon, cyber, glitch, retro_led, aurora)
                Column {
                    id: contentCol
                    visible: !clockRoot.isAnalog && !clockRoot.isFlip
                    anchors.centerIn: parent
                    spacing: Math.round(4 * clockRoot.unitScale)

                    Item {
                        anchors.horizontalCenter: parent.horizontalCenter
                        implicitWidth: timeText.implicitWidth
                        implicitHeight: timeText.implicitHeight

                        // Retro LED unlit ghost segments ("88:88")
                        Text {
                            visible: clockRoot.isRetroLed
                            text: clockRoot.showSeconds ? "88:88:88" : "88:88"
                            font: timeText.font
                            color: Qt.rgba(clockRoot.neonHaloColor.r, clockRoot.neonHaloColor.g, clockRoot.neonHaloColor.b, 0.14)
                        }

                        // Glitch RGB split layers (Cyan left + Magenta right)
                        Text {
                            visible: clockRoot.useGlitchFx
                            text: timeText.text
                            font: timeText.font
                            color: Qt.rgba(0.0, 0.96, 1.0, 0.78)
                            x: -clockRoot.glitchShift
                            y: clockRoot.glitchJitterY
                        }
                        Text {
                            visible: clockRoot.useGlitchFx
                            text: timeText.text
                            font: timeText.font
                            color: Qt.rgba(1.0, 0.12, 0.62, 0.78)
                            x: clockRoot.glitchShift
                            y: -clockRoot.glitchJitterY
                        }

                        // Volumetric 3D extruded drop-shadow effect
                        Text {
                            visible: clockRoot.useShadow3d
                            text: timeText.text
                            font: timeText.font
                            color: Qt.rgba(clockRoot.neonHaloColor.r * 0.45, clockRoot.neonHaloColor.g * 0.45, clockRoot.neonHaloColor.b * 0.55, 0.72)
                            x: Math.round(5 * clockRoot.unitScale)
                            y: Math.round(6 * clockRoot.unitScale)
                        }

                        // Soft dark contrast shadow (default)
                        Text {
                            visible: !clockRoot.isNeon && !clockRoot.isRetroLed && !clockRoot.useShadow3d
                            text: timeText.text
                            font: timeText.font
                            color: Qt.rgba(0, 0, 0, 0.55)
                            x: Math.round(2 * clockRoot.unitScale)
                            y: Math.round(3 * clockRoot.unitScale)
                        }

                        Text {
                            id: timeText
                            text: clockRoot.formatTime(clockRoot.now)
                            color: (clockRoot.isNeon || clockRoot.isRetroLed)
                                ? Qt.lighter(clockRoot.neonHaloColor, 1.45)
                                : clockRoot.resolvedColor
                            font.family: clockRoot.resolvedFontFamily
                            font.pixelSize: Math.max(18, Math.round(86 * clockRoot.unitScale))
                            font.weight: clockRoot.resolvedFontWeight
                            font.letterSpacing: ((clockRoot.isNeon || clockRoot.isRetroLed || clockRoot.isCyber) ? 3.5 : 1) + clockRoot.letterSpacing
                            renderType: Text.NativeRendering
                        }
                    }

                    Item {
                        visible: clockRoot.showDate
                        anchors.horizontalCenter: parent.horizontalCenter
                        implicitWidth: dateText.implicitWidth
                        implicitHeight: dateText.implicitHeight

                        Text {
                            text: dateText.text
                            font: dateText.font
                            color: Qt.rgba(0, 0, 0, 0.52)
                            x: 1
                            y: 2
                        }

                        Text {
                            id: dateText
                            text: clockRoot.isCyber
                                ? clockRoot.formatDate(clockRoot.now).toUpperCase()
                                : clockRoot.formatDate(clockRoot.now)
                            color: Qt.rgba(clockRoot.resolvedColor.r, clockRoot.resolvedColor.g, clockRoot.resolvedColor.b, 0.86)
                            font.family: clockRoot.resolvedFontFamily
                            font.pixelSize: Math.max(10, Math.round(22 * clockRoot.unitScale))
                            font.weight: Font.Normal
                            font.capitalization: Font.Capitalize
                            font.letterSpacing: clockRoot.isCyber ? 2 : 0.5
                            renderType: Text.NativeRendering
                        }
                    }
                }

                // Classic Mechanical Split-Flap Flip Clock (real 3D X-axis flap fold down!)
                component FlipCard: Item {
                    id: cardRoot
                    property string value: "00"
                    property string amPmTag: ""
                    property double cardScale: 1.0

                    readonly property int cardW: Math.max(52, Math.round(136 * clockRoot.unitScale * cardScale))
                    readonly property int cardH: Math.max(56, Math.round(146 * clockRoot.unitScale * cardScale))
                    readonly property int halfH: Math.round(cardH * 0.5)
                    readonly property int cardRad: Math.max(6, Math.round(14 * clockRoot.unitScale * cardScale))
                    readonly property int digitPx: Math.max(24, Math.round(88 * clockRoot.unitScale * cardScale))
                    readonly property int splitGap: Math.max(2, Math.round(2.5 * clockRoot.unitScale))

                    width: cardW
                    height: cardH

                    property string shownOld: value
                    property string shownNew: value
                    property double topAngle: 0.0
                    property double bottomAngle: 0.0
                    property bool flipping: false

                    onValueChanged: {
                        if (!clockRoot.visible || clockRoot.paused || value === shownNew) {
                            shownOld = value
                            shownNew = value
                            flipping = false
                            topAngle = 0.0
                            bottomAngle = 0.0
                            return
                        }
                        flipAnim.stop()
                        shownOld = shownNew
                        shownNew = value
                        topAngle = 0.0
                        bottomAngle = 90.0
                        flipping = true
                        flipAnim.start()
                    }

                    SequentialAnimation {
                        id: flipAnim
                        NumberAnimation {
                            target: cardRoot
                            property: "topAngle"
                            from: 0.0
                            to: -90.0
                            duration: 210
                            easing.type: Easing.InQuad
                        }
                        NumberAnimation {
                            target: cardRoot
                            property: "bottomAngle"
                            from: 90.0
                            to: 0.0
                            duration: 240
                            easing.type: Easing.OutCubic
                        }
                        ScriptAction {
                            script: {
                                cardRoot.shownOld = cardRoot.shownNew
                                cardRoot.flipping = false
                                cardRoot.topAngle = 0.0
                                cardRoot.bottomAngle = 0.0
                            }
                        }
                    }

                    // Soft drop shadow beneath the mechanical housing
                    Rectangle {
                        x: Math.round(2 * clockRoot.unitScale)
                        y: Math.round(5 * clockRoot.unitScale)
                        width: cardRoot.cardW
                        height: cardRoot.cardH
                        radius: cardRoot.cardRad
                        color: Qt.rgba(0.0, 0.0, 0.0, 0.52)
                    }

                    // Outer vintage housing bevel
                    Rectangle {
                        anchors.fill: parent
                        radius: cardRoot.cardRad
                        color: "#0D0E12"
                        border.width: 1
                        border.color: Qt.rgba(clockRoot.resolvedColor.r, clockRoot.resolvedColor.g, clockRoot.resolvedColor.b, 0.22)
                    }

                    // 1. Static TOP half (reveals NEW digit as top flap falls)
                    Item {
                        width: cardRoot.cardW
                        height: cardRoot.halfH
                        clip: true

                        Rectangle {
                            width: cardRoot.cardW
                            height: cardRoot.cardH
                            radius: cardRoot.cardRad
                            gradient: Gradient {
                                GradientStop { position: 0.0; color: "#252830" }
                                GradientStop { position: 0.5; color: "#191B22" }
                            }
                            border.width: 1
                            border.color: Qt.rgba(1, 1, 1, 0.10)

                            Text {
                                anchors.centerIn: parent
                                text: cardRoot.shownNew
                                color: clockRoot.resolvedColor
                                font.family: clockRoot.resolvedFontFamily
                                font.pixelSize: cardRoot.digitPx
                                font.weight: clockRoot.resolvedFontWeight
                                renderType: Text.NativeRendering
                            }
                        }
                    }

                    // 2. Static BOTTOM half (shows OLD digit until lower flap lands)
                    Item {
                        y: cardRoot.halfH
                        width: cardRoot.cardW
                        height: cardRoot.cardH - cardRoot.halfH
                        clip: true

                        Rectangle {
                            y: -cardRoot.halfH
                            width: cardRoot.cardW
                            height: cardRoot.cardH
                            radius: cardRoot.cardRad
                            gradient: Gradient {
                                GradientStop { position: 0.5; color: "#15171D" }
                                GradientStop { position: 1.0; color: "#1D2028" }
                            }
                            border.width: 1
                            border.color: Qt.rgba(1, 1, 1, 0.08)

                            Text {
                                anchors.centerIn: parent
                                text: cardRoot.flipping ? cardRoot.shownOld : cardRoot.shownNew
                                color: Qt.darker(clockRoot.resolvedColor, 1.06)
                                font.family: clockRoot.resolvedFontFamily
                                font.pixelSize: cardRoot.digitPx
                                font.weight: clockRoot.resolvedFontWeight
                                renderType: Text.NativeRendering
                            }

                            // Optional AM/PM indicator in bottom-left corner (classic Fliqlo / Braun style)
                            Text {
                                visible: cardRoot.amPmTag.length > 0
                                anchors.left: parent.left
                                anchors.bottom: parent.bottom
                                anchors.leftMargin: Math.round(9 * clockRoot.unitScale)
                                anchors.bottomMargin: Math.round(6 * clockRoot.unitScale)
                                text: cardRoot.amPmTag
                                color: Qt.rgba(clockRoot.resolvedColor.r, clockRoot.resolvedColor.g, clockRoot.resolvedColor.b, 0.65)
                                font.family: clockRoot.resolvedFontFamily
                                font.pixelSize: Math.max(9, Math.round(13 * clockRoot.unitScale))
                                font.weight: Font.Bold
                                renderType: Text.NativeRendering
                            }
                        }

                        // Cast shadow falling onto lower half while upper flap approaches 90 deg
                        Rectangle {
                            anchors.fill: parent
                            visible: cardRoot.flipping
                            color: "#000000"
                            opacity: cardRoot.topAngle < 0.0
                                ? Math.min(0.50, (Math.abs(cardRoot.topAngle) / 90.0) * 0.45)
                                : Math.min(0.45, (cardRoot.bottomAngle / 90.0) * 0.45)
                        }
                    }

                    // 3. Animated TOP flap folding DOWN (0 deg -> -90 deg around midline)
                    Item {
                        visible: cardRoot.flipping && cardRoot.topAngle > -89.5
                        width: cardRoot.cardW
                        height: cardRoot.halfH
                        clip: true
                        z: 3
                        transform: Rotation {
                            origin.x: cardRoot.cardW * 0.5
                            origin.y: cardRoot.halfH
                            axis { x: 1; y: 0; z: 0 }
                            angle: cardRoot.topAngle
                        }

                        Rectangle {
                            width: cardRoot.cardW
                            height: cardRoot.cardH
                            radius: cardRoot.cardRad
                            gradient: Gradient {
                                GradientStop { position: 0.0; color: "#262932" }
                                GradientStop { position: 0.5; color: "#1A1C24" }
                            }
                            border.width: 1
                            border.color: Qt.rgba(1, 1, 1, 0.12)

                            Text {
                                anchors.centerIn: parent
                                text: cardRoot.shownOld
                                color: clockRoot.resolvedColor
                                font.family: clockRoot.resolvedFontFamily
                                font.pixelSize: cardRoot.digitPx
                                font.weight: clockRoot.resolvedFontWeight
                                renderType: Text.NativeRendering
                            }

                            // Progressive shading as flap tilts away from top light
                            Rectangle {
                                anchors.fill: parent
                                radius: parent.radius
                                color: "#000000"
                                opacity: Math.min(0.68, (Math.abs(cardRoot.topAngle) / 90.0) * 0.68)
                            }
                        }
                    }

                    // 4. Animated BOTTOM flap unfolding DOWN (90 deg -> 0 deg around midline)
                    Item {
                        visible: cardRoot.flipping && cardRoot.topAngle <= -89.0
                        y: cardRoot.halfH
                        width: cardRoot.cardW
                        height: cardRoot.cardH - cardRoot.halfH
                        clip: true
                        z: 4
                        transform: Rotation {
                            origin.x: cardRoot.cardW * 0.5
                            origin.y: 0
                            axis { x: 1; y: 0; z: 0 }
                            angle: cardRoot.bottomAngle
                        }

                        Rectangle {
                            y: -cardRoot.halfH
                            width: cardRoot.cardW
                            height: cardRoot.cardH
                            radius: cardRoot.cardRad
                            gradient: Gradient {
                                GradientStop { position: 0.5; color: "#161820" }
                                GradientStop { position: 1.0; color: "#20232C" }
                            }
                            border.width: 1
                            border.color: Qt.rgba(1, 1, 1, 0.10)

                            Text {
                                anchors.centerIn: parent
                                text: cardRoot.shownNew
                                color: Qt.darker(clockRoot.resolvedColor, 1.04)
                                font.family: clockRoot.resolvedFontFamily
                                font.pixelSize: cardRoot.digitPx
                                font.weight: clockRoot.resolvedFontWeight
                                renderType: Text.NativeRendering
                            }

                            Text {
                                visible: cardRoot.amPmTag.length > 0
                                anchors.left: parent.left
                                anchors.bottom: parent.bottom
                                anchors.leftMargin: Math.round(9 * clockRoot.unitScale)
                                anchors.bottomMargin: Math.round(6 * clockRoot.unitScale)
                                text: cardRoot.amPmTag
                                color: Qt.rgba(clockRoot.resolvedColor.r, clockRoot.resolvedColor.g, clockRoot.resolvedColor.b, 0.65)
                                font.family: clockRoot.resolvedFontFamily
                                font.pixelSize: Math.max(9, Math.round(13 * clockRoot.unitScale))
                                font.weight: Font.Bold
                                renderType: Text.NativeRendering
                            }

                            // Shading fades out as lower flap snaps flat
                            Rectangle {
                                anchors.fill: parent
                                radius: parent.radius
                                color: "#000000"
                                opacity: Math.min(0.58, (cardRoot.bottomAngle / 90.0) * 0.58)
                            }
                        }
                    }

                    // Horizontal split gap across the middle
                    Rectangle {
                        x: 1
                        y: cardRoot.halfH - Math.floor(cardRoot.splitGap * 0.5)
                        width: cardRoot.cardW - 2
                        height: cardRoot.splitGap
                        color: "#07080A"
                        z: 5
                    }

                    // Left & right metallic hinge pins
                    Rectangle {
                        x: 0
                        y: cardRoot.halfH - Math.round(7 * clockRoot.unitScale * cardRoot.cardScale)
                        width: Math.max(3, Math.round(5 * clockRoot.unitScale * cardRoot.cardScale))
                        height: Math.max(8, Math.round(14 * clockRoot.unitScale * cardRoot.cardScale))
                        radius: 2
                        z: 6
                        gradient: Gradient {
                            GradientStop { position: 0.0; color: "#4A4E59" }
                            GradientStop { position: 0.5; color: "#22252C" }
                            GradientStop { position: 1.0; color: "#3A3E48" }
                        }
                    }
                    Rectangle {
                        anchors.right: parent.right
                        y: cardRoot.halfH - Math.round(7 * clockRoot.unitScale * cardRoot.cardScale)
                        width: Math.max(3, Math.round(5 * clockRoot.unitScale * cardRoot.cardScale))
                        height: Math.max(8, Math.round(14 * clockRoot.unitScale * cardRoot.cardScale))
                        radius: 2
                        z: 6
                        gradient: Gradient {
                            GradientStop { position: 0.0; color: "#4A4E59" }
                            GradientStop { position: 0.5; color: "#22252C" }
                            GradientStop { position: 1.0; color: "#3A3E48" }
                        }
                    }
                }

                Column {
                    id: flipCol
                    visible: clockRoot.isFlip
                    anchors.centerIn: parent
                    spacing: Math.round(12 * clockRoot.unitScale)

                    Row {
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: Math.round(12 * clockRoot.unitScale)

                        FlipCard {
                            value: clockRoot.flipHours(clockRoot.now)
                            amPmTag: clockRoot.flipAmPm(clockRoot.now)
                        }

                        // Subtle mechanical separator dots
                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: Math.round(18 * clockRoot.unitScale)
                            Rectangle {
                                width: Math.max(5, Math.round(8 * clockRoot.unitScale))
                                height: width
                                radius: width * 0.5
                                color: Qt.rgba(clockRoot.resolvedColor.r, clockRoot.resolvedColor.g, clockRoot.resolvedColor.b, 0.72)
                            }
                            Rectangle {
                                width: Math.max(5, Math.round(8 * clockRoot.unitScale))
                                height: width
                                radius: width * 0.5
                                color: Qt.rgba(clockRoot.resolvedColor.r, clockRoot.resolvedColor.g, clockRoot.resolvedColor.b, 0.72)
                            }
                        }

                        FlipCard {
                            value: clockRoot.flipMinutes(clockRoot.now)
                        }

                        Column {
                            visible: clockRoot.showSeconds
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: Math.round(18 * clockRoot.unitScale)
                            Rectangle {
                                width: Math.max(5, Math.round(8 * clockRoot.unitScale))
                                height: width
                                radius: width * 0.5
                                color: Qt.rgba(clockRoot.resolvedColor.r, clockRoot.resolvedColor.g, clockRoot.resolvedColor.b, 0.55)
                            }
                            Rectangle {
                                width: Math.max(5, Math.round(8 * clockRoot.unitScale))
                                height: width
                                radius: width * 0.5
                                color: Qt.rgba(clockRoot.resolvedColor.r, clockRoot.resolvedColor.g, clockRoot.resolvedColor.b, 0.55)
                            }
                        }

                        FlipCard {
                            visible: clockRoot.showSeconds
                            value: clockRoot.flipSeconds(clockRoot.now)
                            cardScale: 0.86
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    Item {
                        visible: clockRoot.showDate
                        anchors.horizontalCenter: parent.horizontalCenter
                        implicitWidth: flipDateText.implicitWidth
                        implicitHeight: flipDateText.implicitHeight

                        Text {
                            text: flipDateText.text
                            font: flipDateText.font
                            color: Qt.rgba(0, 0, 0, 0.55)
                            x: 1
                            y: 2
                        }

                        Text {
                            id: flipDateText
                            text: clockRoot.formatDate(clockRoot.now)
                            color: Qt.rgba(clockRoot.resolvedColor.r, clockRoot.resolvedColor.g, clockRoot.resolvedColor.b, 0.86)
                            font.family: clockRoot.resolvedFontFamily
                            font.pixelSize: Math.max(10, Math.round(20 * clockRoot.unitScale))
                            font.weight: Font.Medium
                            font.capitalization: Font.Capitalize
                            font.letterSpacing: 1.0
                            renderType: Text.NativeRendering
                        }
                    }
                }

                // Analog dial style
                Column {
                    visible: clockRoot.isAnalog
                    anchors.centerIn: parent
                    spacing: Math.round(10 * clockRoot.unitScale)

                    Canvas {
                        id: analogCanvas
                        width: Math.max(64, Math.round(206 * clockRoot.unitScale))
                        height: width
                        anchors.horizontalCenter: parent.horizontalCenter
                        onWidthChanged: requestPaint()
                        onPaint: {
                            const ctx = getContext("2d")
                            ctx.reset()
                            const w = width
                            const h = height
                            const cx = w * 0.5
                            const cy = h * 0.5
                            const r = Math.min(cx, cy) - 4

                            ctx.beginPath()
                            ctx.arc(cx, cy, r, 0, Math.PI * 2)
                            ctx.fillStyle = "rgba(10, 12, 18, 0.36)"
                            ctx.fill()
                            ctx.lineWidth = Math.max(1.5, r * 0.025)
                            ctx.strokeStyle = Qt.rgba(clockRoot.resolvedColor.r, clockRoot.resolvedColor.g, clockRoot.resolvedColor.b, 0.72)
                            ctx.stroke()

                            for (let i = 0; i < 12; ++i) {
                                const a = (i / 12.0) * Math.PI * 2 - Math.PI * 0.5
                                const major = (i % 3 === 0)
                                const r0 = r * (major ? 0.80 : 0.87)
                                const r1 = r * 0.93
                                ctx.beginPath()
                                ctx.moveTo(cx + Math.cos(a) * r0, cy + Math.sin(a) * r0)
                                ctx.lineTo(cx + Math.cos(a) * r1, cy + Math.sin(a) * r1)
                                ctx.lineWidth = Math.max(1.2, r * (major ? 0.032 : 0.016))
                                ctx.lineCap = "round"
                                ctx.strokeStyle = Qt.rgba(clockRoot.resolvedColor.r, clockRoot.resolvedColor.g, clockRoot.resolvedColor.b, major ? 0.95 : 0.55)
                                ctx.stroke()
                            }

                            const d = clockRoot.now
                            const sec = d.getSeconds()
                            const min = d.getMinutes() + sec / 60.0
                            const hr = (d.getHours() % 12) + min / 60.0

                            const hAng = (hr / 12.0) * Math.PI * 2 - Math.PI * 0.5
                            ctx.beginPath()
                            ctx.moveTo(cx, cy)
                            ctx.lineTo(cx + Math.cos(hAng) * r * 0.50, cy + Math.sin(hAng) * r * 0.50)
                            ctx.lineWidth = Math.max(2.5, r * 0.048)
                            ctx.lineCap = "round"
                            ctx.strokeStyle = clockRoot.resolvedColor
                            ctx.stroke()

                            const mAng = (min / 60.0) * Math.PI * 2 - Math.PI * 0.5
                            ctx.beginPath()
                            ctx.moveTo(cx, cy)
                            ctx.lineTo(cx + Math.cos(mAng) * r * 0.73, cy + Math.sin(mAng) * r * 0.73)
                            ctx.lineWidth = Math.max(2.0, r * 0.032)
                            ctx.lineCap = "round"
                            ctx.strokeStyle = Qt.rgba(clockRoot.resolvedColor.r, clockRoot.resolvedColor.g, clockRoot.resolvedColor.b, 0.92)
                            ctx.stroke()

                            if (clockRoot.showSeconds) {
                                const sAng = (sec / 60.0) * Math.PI * 2 - Math.PI * 0.5
                                ctx.beginPath()
                                ctx.moveTo(cx - Math.cos(sAng) * r * 0.14, cy - Math.sin(sAng) * r * 0.14)
                                ctx.lineTo(cx + Math.cos(sAng) * r * 0.80, cy + Math.sin(sAng) * r * 0.80)
                                ctx.lineWidth = Math.max(1.2, r * 0.016)
                                ctx.lineCap = "round"
                                ctx.strokeStyle = clockRoot.accentColor
                                ctx.stroke()
                            }

                            ctx.beginPath()
                            ctx.arc(cx, cy, Math.max(2.5, r * 0.042), 0, Math.PI * 2)
                            ctx.fillStyle = clockRoot.resolvedColor
                            ctx.fill()
                        }
                    }

                    Text {
                        visible: clockRoot.showDate
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: clockRoot.formatDate(clockRoot.now)
                        color: Qt.rgba(clockRoot.resolvedColor.r, clockRoot.resolvedColor.g, clockRoot.resolvedColor.b, 0.88)
                        font.family: clockRoot.resolvedFontFamily
                        font.pixelSize: Math.max(10, Math.round(18 * clockRoot.unitScale))
                        font.capitalization: Font.Capitalize
                    }
                }
            }
        }
    }
}
