import QtQuick
import QtQuick.Effects

Item {
    id: weatherRoot

    property bool active: false
    property var weather: null
    property string widgetStyle: "glass"      // minimal | glass | neon | cyber | aurora | pill | outline
    property string widgetPosition: "top-left"
    property double widgetScale: 1.0
    property double widgetOpacity: 0.90
    property string colorMode: "white"        // white | auto | custom
    property color customColor: "#FFFFFF"
    property color accentColor: "#73D9FF"
    property string fontFamily: ""
    property double offsetX: 0.0
    property double offsetY: 0.0
    property double bgOpacity: -1.0
    property color bgColor: "#0D1018"
    property int cornerRadius: -1
    property int borderWidth: -1
    property bool useFahrenheit: false
    property bool showCity: true
    property bool showCondition: true
    property bool showWind: true
    property bool showHumidity: true
    property bool audioReactEnabled: false
    property double audioKick: 0.0
    property bool paused: false

    function formatTemp(tempC) {
        if (useFahrenheit) return Math.round(tempC * 9.0 / 5.0 + 32.0) + "°F"
        return Math.round(tempC) + "°C"
    }

    function detailLine() {
        if (!weather) return ""
        const parts = []
        if (showCondition && weather.conditionText) parts.push(weather.conditionText)
        if (showWind) parts.push(Math.round(weather.windKmh) + " км/год")
        if (showHumidity) parts.push(weather.humidityPct + "%")
        return parts.join("  •  ")
    }

    readonly property string resolvedFont: (fontFamily && fontFamily.trim().length > 0) ? fontFamily.trim() : (isCyber ? "monospace" : "")

    visible: active && weather !== null && weather.valid && width > 180 && height > 140
    opacity: visible ? 1.0 : 0.0

    readonly property bool isNeon: widgetStyle === "neon"
    readonly property bool isCyber: widgetStyle === "cyber"
    readonly property bool isAurora: widgetStyle === "aurora"
    readonly property bool isPill: widgetStyle === "pill"
    readonly property bool isOutline: widgetStyle === "outline"
    readonly property bool isGlass: widgetStyle === "glass"
    readonly property bool hasGlow: isNeon || isCyber || isAurora

    readonly property color resolvedColor: {
        if (colorMode === "auto") return accentColor
        if (colorMode === "custom") return customColor
        return "#FFFFFF"
    }
    // For neon on pure white, add a crisp icy-cyan neon tint so the outer bloom visibly pops!
    readonly property color neonHaloColor: {
        if (colorMode === "white") return "#59D9FF"
        return resolvedColor
    }
    readonly property double unitScale: Math.max(0.55, Math.min(2.0, widgetScale * Math.min(width / 1920.0, height / 1080.0)))
    readonly property int marginX: Math.round(Math.max(32, width * 0.072))
    readonly property int marginY: Math.round(Math.max(24, height * 0.052))
    readonly property int glowPad: Math.round(28 * unitScale)

    Item {
        id: anchorBox
        width: card.width + weatherRoot.glowPad * 2
        height: card.height + weatherRoot.glowPad * 2
        opacity: weatherRoot.widgetOpacity
        scale: 1.0 + Math.min(0.05, weatherRoot.audioKick * 0.020)
        // Stable FBO flag (never toggled per beat to prevent GPU FBO thrashing)
        layer.enabled: weatherRoot.hasGlow && weatherRoot.widgetOpacity < 0.99
        x: {
            let baseX = (weatherRoot.width - card.width) * 0.5
            if (weatherRoot.widgetPosition.indexOf("left") !== -1) baseX = weatherRoot.marginX
            else if (weatherRoot.widgetPosition.indexOf("right") !== -1) baseX = weatherRoot.width - card.width - weatherRoot.marginX
            return baseX + Math.round(weatherRoot.offsetX * weatherRoot.width) - weatherRoot.glowPad
        }
        y: {
            let baseY = (weatherRoot.height - card.height) * 0.5
            if (weatherRoot.widgetPosition.indexOf("top") !== -1) baseY = weatherRoot.marginY
            else if (weatherRoot.widgetPosition.indexOf("bottom") !== -1) baseY = weatherRoot.height - card.height - weatherRoot.marginY
            return baseY + Math.round(weatherRoot.offsetY * weatherRoot.height) - weatherRoot.glowPad
        }

        // True GPU Gaussian Neon Glow behind the card (0 FPS idle, pulses smoothly on audio kick!)
        MultiEffect {
            visible: weatherRoot.hasGlow
            source: weatherRoot.hasGlow ? cardContainer : null
            anchors.fill: cardContainer
            blurEnabled: true
            blur: weatherRoot.isNeon ? 1.0 : Math.min(1.0, 0.72 + weatherRoot.audioKick * 0.25)
            blurMax: weatherRoot.isNeon ? 42 : 28
            brightness: Math.min(0.85, (weatherRoot.isNeon ? 0.32 : 0.15) + weatherRoot.audioKick * 0.45)
            saturation: 0.45
            colorization: weatherRoot.isNeon ? 0.82 : 0.48
            colorizationColor: weatherRoot.neonHaloColor
            opacity: Math.min(1.0, (weatherRoot.isNeon ? 0.86 : 0.58) + weatherRoot.audioKick * 0.35)
        }

        // Second tighter core glow — source stays statically bound so beats modulate opacity with 0 FBO reallocations
        MultiEffect {
            readonly property bool pipelineActive: weatherRoot.isNeon || weatherRoot.audioReactEnabled
            opacity: weatherRoot.isNeon
                ? Math.min(1.0, 0.80 + weatherRoot.audioKick * 0.40)
                : Math.min(0.80, weatherRoot.audioKick * 0.60)
            visible: pipelineActive && opacity > 0.01
            source: pipelineActive ? cardContainer : null
            anchors.fill: cardContainer
            blurEnabled: true
            blur: Math.min(1.0, 0.48 + weatherRoot.audioKick * 0.35)
            blurMax: 18
            brightness: Math.min(0.85, 0.12 + weatherRoot.audioKick * 0.55)
            colorization: 0.68
            colorizationColor: weatherRoot.neonHaloColor
        }

        Item {
            id: cardContainer
            x: 0
            y: 0
            width: card.width + weatherRoot.glowPad * 2
            height: card.height + weatherRoot.glowPad * 2

            Rectangle {
                id: card
                x: weatherRoot.glowPad
                y: weatherRoot.glowPad
                readonly property bool hasCustomFrame: weatherRoot.bgOpacity > 0.01 || weatherRoot.borderWidth > 0
                width: Math.round(contentRow.implicitWidth + (weatherRoot.isPill ? 44 * weatherRoot.unitScale : ((weatherRoot.widgetStyle === "minimal" && !hasCustomFrame) ? 16 * weatherRoot.unitScale : 44 * weatherRoot.unitScale)))
                height: Math.round(contentRow.implicitHeight + (weatherRoot.isPill ? 20 * weatherRoot.unitScale : ((weatherRoot.widgetStyle === "minimal" && !hasCustomFrame) ? 10 * weatherRoot.unitScale : 30 * weatherRoot.unitScale)))
                radius: {
                    if (weatherRoot.cornerRadius >= 0) return Math.round(weatherRoot.cornerRadius * weatherRoot.unitScale)
                    if (weatherRoot.isPill) return height * 0.5
                    if (weatherRoot.isCyber) return Math.round(4 * weatherRoot.unitScale)
                    if (weatherRoot.isGlass || weatherRoot.isNeon || weatherRoot.isAurora || weatherRoot.isOutline || hasCustomFrame) return Math.round(20 * weatherRoot.unitScale)
                    return 0
                }
                color: {
                    if (weatherRoot.bgOpacity >= 0.0) {
                        return Qt.rgba(weatherRoot.bgColor.r, weatherRoot.bgColor.g, weatherRoot.bgColor.b, weatherRoot.bgOpacity)
                    }
                    if (weatherRoot.isGlass || weatherRoot.isPill) return Qt.rgba(0.05, 0.06, 0.10, 0.48)
                    if (weatherRoot.isNeon) return Qt.rgba(0.03, 0.04, 0.08, 0.42)
                    if (weatherRoot.isCyber) return Qt.rgba(0.04, 0.07, 0.11, 0.58)
                    if (weatherRoot.isAurora) return "transparent"
                    return "transparent"
                }
                border.width: {
                    if (weatherRoot.borderWidth >= 0) return weatherRoot.borderWidth
                    if (weatherRoot.isNeon) return Math.max(1.5, Math.round(2 * weatherRoot.unitScale))
                    if (weatherRoot.isOutline) return Math.max(1.5, Math.round(1.8 * weatherRoot.unitScale))
                    if (weatherRoot.isGlass || weatherRoot.isPill || weatherRoot.isCyber || weatherRoot.isAurora) return 1
                    return 0
                }
                border.color: {
                    if (weatherRoot.isNeon) return Qt.rgba(weatherRoot.neonHaloColor.r, weatherRoot.neonHaloColor.g, weatherRoot.neonHaloColor.b, 0.92)
                    if (weatherRoot.isCyber) return Qt.rgba(weatherRoot.neonHaloColor.r, weatherRoot.neonHaloColor.g, weatherRoot.neonHaloColor.b, 0.62)
                    if (weatherRoot.isOutline) return Qt.rgba(weatherRoot.resolvedColor.r, weatherRoot.resolvedColor.g, weatherRoot.resolvedColor.b, 0.65)
                    if (weatherRoot.isGlass || weatherRoot.isPill || weatherRoot.isAurora || weatherRoot.borderWidth > 0) {
                        return Qt.rgba(weatherRoot.resolvedColor.r, weatherRoot.resolvedColor.g, weatherRoot.resolvedColor.b, weatherRoot.borderWidth > 0 ? 0.50 : 0.28)
                    }
                    return "transparent"
                }

                // Aurora multi-stop gradient backdrop
                Rectangle {
                    anchors.fill: parent
                    radius: parent.radius
                    visible: weatherRoot.isAurora && weatherRoot.bgOpacity < 0.0
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop {
                            position: 0.0
                            color: Qt.rgba(weatherRoot.neonHaloColor.r * 0.55, weatherRoot.neonHaloColor.g * 0.45, weatherRoot.neonHaloColor.b * 0.85, 0.52)
                        }
                        GradientStop {
                            position: 0.5
                            color: Qt.rgba(0.14, 0.10, 0.26, 0.56)
                        }
                        GradientStop {
                            position: 1.0
                            color: Qt.rgba(weatherRoot.resolvedColor.r * 0.35, weatherRoot.resolvedColor.g * 0.55, weatherRoot.resolvedColor.b * 0.72, 0.46)
                        }
                    }
                }

                // Cyberpunk HUD corner brackets & subtle scanning line
                Item {
                    anchors.fill: parent
                    visible: weatherRoot.isCyber
                    readonly property int bLen: Math.round(12 * weatherRoot.unitScale)
                    readonly property int bThick: Math.max(2, Math.round(2 * weatherRoot.unitScale))
                    readonly property color bCol: weatherRoot.neonHaloColor

                    Rectangle { x: 0; y: 0; width: parent.bLen; height: parent.bThick; color: parent.bCol }
                    Rectangle { x: 0; y: 0; width: parent.bThick; height: parent.bLen; color: parent.bCol }
                    Rectangle { anchors.right: parent.right; y: 0; width: parent.bLen; height: parent.bThick; color: parent.bCol }
                    Rectangle { anchors.right: parent.right; y: 0; width: parent.bThick; height: parent.bLen; color: parent.bCol }
                    Rectangle { x: 0; anchors.bottom: parent.bottom; width: parent.bLen; height: parent.bThick; color: parent.bCol }
                    Rectangle { x: 0; anchors.bottom: parent.bottom; width: parent.bThick; height: parent.bLen; color: parent.bCol }
                    Rectangle { anchors.right: parent.right; anchors.bottom: parent.bottom; width: parent.bLen; height: parent.bThick; color: parent.bCol }
                    Rectangle { anchors.right: parent.right; anchors.bottom: parent.bottom; width: parent.bThick; height: parent.bLen; color: parent.bCol }

                    Rectangle {
                        id: scanBar
                        width: parent.width - 4
                        height: 1
                        x: 2
                        color: Qt.rgba(weatherRoot.neonHaloColor.r, weatherRoot.neonHaloColor.g, weatherRoot.neonHaloColor.b, 0.38)
                        NumberAnimation on y {
                            running: weatherRoot.visible && weatherRoot.isCyber && !weatherRoot.paused
                            from: 2
                            to: Math.max(4, card.height - 3)
                            duration: 3200
                            loops: Animation.Infinite
                        }
                    }
                }

                Row {
                    id: contentRow
                    anchors.centerIn: parent
                    spacing: Math.round((weatherRoot.isPill ? 10 : 14) * weatherRoot.unitScale)

                    Text {
                        text: weatherRoot.weather ? weatherRoot.weather.conditionIcon : ""
                        color: weatherRoot.isNeon
                            ? Qt.lighter(weatherRoot.neonHaloColor, 1.38)
                            : weatherRoot.resolvedColor
                        font.pixelSize: Math.max(18, Math.round((weatherRoot.isPill ? 28 : 40) * weatherRoot.unitScale))
                        style: weatherRoot.isNeon ? Text.Normal : Text.Outline
                        styleColor: Qt.rgba(0, 0, 0, 0.50)
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    // Pill style: sleek single-line capsule layout
                    Row {
                        visible: weatherRoot.isPill
                        spacing: Math.round(10 * weatherRoot.unitScale)
                        anchors.verticalCenter: parent.verticalCenter

                        Text {
                            text: weatherRoot.weather ? weatherRoot.formatTemp(weatherRoot.weather.temperatureC) : ""
                            color: weatherRoot.resolvedColor
                            font.family: weatherRoot.resolvedFont
                            font.pixelSize: Math.max(16, Math.round(24 * weatherRoot.unitScale))
                            font.weight: Font.DemiBold
                            anchors.verticalCenter: parent.verticalCenter
                            renderType: Text.NativeRendering
                        }

                        Text {
                            visible: text.length > 0
                            text: {
                                if (!weatherRoot.weather) return ""
                                const parts = []
                                if (weatherRoot.showCity && weatherRoot.weather.resolvedCity) parts.push(weatherRoot.weather.resolvedCity)
                                if (weatherRoot.showCondition && weatherRoot.weather.conditionText) parts.push(weatherRoot.weather.conditionText)
                                return parts.join("  •  ")
                            }
                            color: Qt.rgba(weatherRoot.resolvedColor.r, weatherRoot.resolvedColor.g, weatherRoot.resolvedColor.b, 0.84)
                            font.family: weatherRoot.resolvedFont
                            font.pixelSize: Math.max(10, Math.round(14 * weatherRoot.unitScale))
                            anchors.verticalCenter: parent.verticalCenter
                            renderType: Text.NativeRendering
                        }
                    }

                    // Standard & stylized multi-line layout
                    Column {
                        visible: !weatherRoot.isPill
                        spacing: Math.round(2 * weatherRoot.unitScale)
                        anchors.verticalCenter: parent.verticalCenter

                        Row {
                            spacing: Math.round(10 * weatherRoot.unitScale)

                            Item {
                                implicitWidth: tempText.implicitWidth
                                implicitHeight: tempText.implicitHeight

                                Text {
                                    visible: !weatherRoot.isNeon
                                    text: tempText.text
                                    font: tempText.font
                                    color: Qt.rgba(0, 0, 0, 0.52)
                                    x: 1
                                    y: 2
                                }

                                Text {
                                    id: tempText
                                    text: weatherRoot.weather ? weatherRoot.formatTemp(weatherRoot.weather.temperatureC) : ""
                                    color: weatherRoot.isNeon
                                        ? Qt.lighter(weatherRoot.neonHaloColor, 1.48)
                                        : weatherRoot.resolvedColor
                                    font.pixelSize: Math.max(18, Math.round(34 * weatherRoot.unitScale))
                                    font.weight: Font.DemiBold
                                    font.family: weatherRoot.resolvedFont
                                    font.letterSpacing: weatherRoot.isNeon || weatherRoot.isCyber ? 1.5 : 0
                                    renderType: Text.NativeRendering
                                }
                            }

                            Text {
                                visible: weatherRoot.showCity
                                text: weatherRoot.weather
                                    ? (weatherRoot.isCyber ? weatherRoot.weather.resolvedCity.toUpperCase() : weatherRoot.weather.resolvedCity)
                                    : ""
                                color: Qt.rgba(weatherRoot.resolvedColor.r, weatherRoot.resolvedColor.g, weatherRoot.resolvedColor.b, 0.90)
                                font.pixelSize: Math.max(11, Math.round(16 * weatherRoot.unitScale))
                                font.weight: Font.Medium
                                font.family: weatherRoot.resolvedFont
                                style: weatherRoot.isNeon ? Text.Normal : Text.Outline
                                styleColor: Qt.rgba(0, 0, 0, 0.55)
                                anchors.verticalCenter: parent.verticalCenter
                                renderType: Text.NativeRendering
                            }
                        }

                        Text {
                            visible: text.length > 0
                            text: weatherRoot.detailLine()
                            color: Qt.rgba(weatherRoot.resolvedColor.r, weatherRoot.resolvedColor.g, weatherRoot.resolvedColor.b, 0.86)
                            font.pixelSize: Math.max(10, Math.round(13 * weatherRoot.unitScale))
                            font.family: weatherRoot.resolvedFont
                            style: weatherRoot.isNeon ? Text.Normal : Text.Outline
                            styleColor: Qt.rgba(0, 0, 0, 0.58)
                            renderType: Text.NativeRendering
                        }
                    }
                }
            }
        }
    }
}
