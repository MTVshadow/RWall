import QtQuick
import QtQuick.Effects
import org.rwall 1.0

Item {
    id: devRoot

    property bool active: false
    property string widgetStyle: "glass"       // minimal | glass | neon | cyber | aurora | compact
    property string widgetPosition: "top-center"
    property double widgetScale: 1.0
    property double widgetOpacity: 0.90
    property string colorMode: "white"         // white | auto | custom
    property color customColor: "#FFFFFF"
    property color accentColor: "#73D9FF"
    property string fontFamily: ""
    property double offsetX: 0.0
    property double offsetY: 0.0
    property double bgOpacity: -1.0
    property color bgColor: "#0D1018"
    property int cornerRadius: -1
    property int borderWidth: -1
    property bool showBars: true
    property bool showTimeLeft: true
    property bool showWhenEmpty: false
    property bool audioReactEnabled: false
    property double audioKick: 0.0
    property bool paused: false

    readonly property bool hasDevices: devStats.count > 0
    visible: active && (hasDevices || showWhenEmpty) && width > 180 && height > 140
    opacity: visible ? 1.0 : 0.0

    readonly property bool isNeon: widgetStyle === "neon"
    readonly property bool isCyber: widgetStyle === "cyber"
    readonly property bool isAurora: widgetStyle === "aurora"
    readonly property bool isCompact: widgetStyle === "compact"
    readonly property bool isGlass: widgetStyle === "glass"
    readonly property bool hasGlow: isNeon || isCyber || isAurora
    readonly property color resolvedColor: {
        if (colorMode === "auto") return accentColor
        if (colorMode === "custom") return customColor
        return "#FFFFFF"
    }
    readonly property color neonHaloColor: colorMode === "white" ? "#59D9FF" : resolvedColor
    readonly property string resolvedFont: (fontFamily && fontFamily.trim().length > 0) ? fontFamily.trim() : (isCyber ? "monospace" : "")
    readonly property double unitScale: Math.max(0.55, Math.min(2.0, widgetScale * Math.min(width / 1920.0, height / 1080.0)))
    readonly property int marginPx: Math.round(Math.max(24, Math.min(width, height) * 0.055))
    readonly property int glowPad: Math.round(24 * unitScale)

    function barColorFor(item) {
        if (item.charging) return "#4ADE80"
        if (item.critical) return "#F87171"
        if (item.low) return "#FBBF24"
        return (isNeon || isCyber) ? Qt.lighter(neonHaloColor, 1.35) : resolvedColor
    }

    RWallDevicesStats {
        id: devStats
        active: devRoot.active && devRoot.width > 180 && devRoot.height > 140
        paused: devRoot.paused
    }

    Item {
        width: card.width + devRoot.glowPad * 2
        height: card.height + devRoot.glowPad * 2
        opacity: devRoot.widgetOpacity
        scale: 1.0 + Math.min(0.05, devRoot.audioKick * 0.020)
        layer.enabled: devRoot.hasGlow && devRoot.widgetOpacity < 0.99

        x: {
            let baseX = (devRoot.width - card.width) * 0.5
            if (devRoot.widgetPosition.indexOf("left") !== -1) baseX = devRoot.marginPx
            else if (devRoot.widgetPosition.indexOf("right") !== -1) baseX = devRoot.width - card.width - devRoot.marginPx
            return baseX + Math.round(devRoot.offsetX * devRoot.width) - devRoot.glowPad
        }
        y: {
            let baseY = (devRoot.height - card.height) * 0.5
            if (devRoot.widgetPosition.indexOf("top") !== -1) baseY = devRoot.marginPx
            else if (devRoot.widgetPosition.indexOf("bottom") !== -1) baseY = devRoot.height - card.height - devRoot.marginPx
            return baseY + Math.round(devRoot.offsetY * devRoot.height) - devRoot.glowPad
        }

        MultiEffect {
            readonly property bool pipelineActive: devRoot.hasGlow || devRoot.audioReactEnabled
            opacity: devRoot.isNeon
                ? Math.min(1.0, 0.84 + devRoot.audioKick * 0.35)
                : (devRoot.hasGlow
                    ? Math.min(1.0, 0.58 + devRoot.audioKick * 0.35)
                    : Math.min(0.80, devRoot.audioKick * 0.60))
            visible: pipelineActive && opacity > 0.01
            source: pipelineActive ? cardContainer : null
            anchors.fill: cardContainer
            blurEnabled: true
            blur: devRoot.isNeon ? 0.95 : Math.min(0.95, 0.50 + devRoot.audioKick * 0.45)
            blurMax: 36
            brightness: Math.min(0.85, (devRoot.isNeon ? 0.25 : 0.12) + devRoot.audioKick * 0.50)
            colorization: 0.80
            colorizationColor: devRoot.neonHaloColor
        }

        Item {
            id: cardContainer
            x: 0
            y: 0
            width: card.width + devRoot.glowPad * 2
            height: card.height + devRoot.glowPad * 2

            Rectangle {
                id: card
                x: devRoot.glowPad
                y: devRoot.glowPad
                readonly property bool hasCardFrame: devRoot.isGlass || devRoot.isNeon || devRoot.isCyber || devRoot.isAurora || devRoot.isCompact || devRoot.bgOpacity > 0.01 || devRoot.borderWidth > 0
                readonly property double innerW: !devRoot.hasDevices
                    ? emptyLbl.implicitWidth
                    : (devRoot.isCompact ? compactRow.implicitWidth : devCol.implicitWidth)
                readonly property double innerH: !devRoot.hasDevices
                    ? emptyLbl.implicitHeight
                    : (devRoot.isCompact ? compactRow.implicitHeight : devCol.implicitHeight)
                width: Math.round(innerW + (hasCardFrame ? (devRoot.isCompact ? 32 : 36) * devRoot.unitScale : 14 * devRoot.unitScale))
                height: Math.round(innerH + (hasCardFrame ? (devRoot.isCompact ? 18 : 26) * devRoot.unitScale : 10 * devRoot.unitScale))
                radius: {
                    if (devRoot.cornerRadius >= 0) return Math.round(devRoot.cornerRadius * devRoot.unitScale)
                    if (devRoot.isCompact) return height * 0.5
                    if (devRoot.isCyber) return Math.round(4 * devRoot.unitScale)
                    return hasCardFrame ? Math.round(18 * devRoot.unitScale) : 0
                }
                color: {
                    if (devRoot.bgOpacity >= 0.0) {
                        return Qt.rgba(devRoot.bgColor.r, devRoot.bgColor.g, devRoot.bgColor.b, devRoot.bgOpacity)
                    }
                    if (devRoot.isGlass || devRoot.isCompact) return Qt.rgba(0.05, 0.06, 0.10, 0.48)
                    if (devRoot.isNeon) return Qt.rgba(0.03, 0.04, 0.08, 0.44)
                    if (devRoot.isCyber) return Qt.rgba(0.04, 0.07, 0.11, 0.58)
                    return "transparent"
                }
                border.width: {
                    if (devRoot.borderWidth >= 0) return devRoot.borderWidth
                    if (devRoot.isNeon) return Math.max(1.5, Math.round(1.8 * devRoot.unitScale))
                    return (devRoot.isGlass || devRoot.isCyber || devRoot.isAurora || devRoot.isCompact) ? 1 : 0
                }
                border.color: {
                    if (devRoot.isNeon) return Qt.rgba(devRoot.neonHaloColor.r, devRoot.neonHaloColor.g, devRoot.neonHaloColor.b, 0.88)
                    if (devRoot.isCyber) return Qt.rgba(devRoot.neonHaloColor.r, devRoot.neonHaloColor.g, devRoot.neonHaloColor.b, 0.65)
                    if (devRoot.isGlass || devRoot.isAurora || devRoot.isCompact || devRoot.borderWidth > 0) {
                        return Qt.rgba(devRoot.resolvedColor.r, devRoot.resolvedColor.g, devRoot.resolvedColor.b, devRoot.borderWidth > 0 ? 0.50 : 0.26)
                    }
                    return "transparent"
                }

                Rectangle {
                    anchors.fill: parent
                    radius: parent.radius
                    visible: devRoot.isAurora && devRoot.bgOpacity < 0.0
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: Qt.rgba(devRoot.neonHaloColor.r * 0.55, devRoot.neonHaloColor.g * 0.40, devRoot.neonHaloColor.b * 0.85, 0.52) }
                        GradientStop { position: 0.5; color: Qt.rgba(0.14, 0.10, 0.26, 0.56) }
                        GradientStop { position: 1.0; color: Qt.rgba(devRoot.resolvedColor.r * 0.35, devRoot.resolvedColor.g * 0.55, devRoot.resolvedColor.b * 0.72, 0.46) }
                    }
                }

                Item {
                    anchors.fill: parent
                    visible: devRoot.isCyber
                    readonly property int bLen: Math.round(11 * devRoot.unitScale)
                    readonly property int bThick: Math.max(2, Math.round(2 * devRoot.unitScale))
                    readonly property color bCol: devRoot.neonHaloColor

                    Rectangle { x: 0; y: 0; width: parent.bLen; height: parent.bThick; color: parent.bCol }
                    Rectangle { x: 0; y: 0; width: parent.bThick; height: parent.bLen; color: parent.bCol }
                    Rectangle { anchors.right: parent.right; y: 0; width: parent.bLen; height: parent.bThick; color: parent.bCol }
                    Rectangle { anchors.right: parent.right; y: 0; width: parent.bThick; height: parent.bLen; color: parent.bCol }
                    Rectangle { x: 0; anchors.bottom: parent.bottom; width: parent.bLen; height: parent.bThick; color: parent.bCol }
                    Rectangle { x: 0; anchors.bottom: parent.bottom; width: parent.bThick; height: parent.bLen; color: parent.bCol }
                    Rectangle { anchors.right: parent.right; anchors.bottom: parent.bottom; width: parent.bLen; height: parent.bThick; color: parent.bCol }
                    Rectangle { anchors.right: parent.right; anchors.bottom: parent.bottom; width: parent.bThick; height: parent.bLen; color: parent.bCol }
                }

                Text {
                    id: emptyLbl
                    visible: !devRoot.hasDevices
                    anchors.centerIn: parent
                    text: "🔋 Немає пристроїв з батареєю (UPower)"
                    color: Qt.rgba(devRoot.resolvedColor.r, devRoot.resolvedColor.g, devRoot.resolvedColor.b, 0.72)
                    font.family: devRoot.resolvedFont
                    font.pixelSize: Math.max(10, Math.round(13 * devRoot.unitScale))
                    renderType: Text.NativeRendering
                }

                Row {
                    id: compactRow
                    visible: devRoot.hasDevices && devRoot.isCompact
                    anchors.centerIn: parent
                    spacing: Math.round(14 * devRoot.unitScale)

                    Repeater {
                        model: devStats.devices
                        Text {
                            text: modelData.icon + " " + (modelData.charging ? "⚡" : "") + modelData.percent + "%"
                            color: devRoot.barColorFor(modelData)
                            font.family: devRoot.resolvedFont
                            font.pixelSize: Math.max(10, Math.round(13 * devRoot.unitScale))
                            font.weight: Font.DemiBold
                            renderType: Text.NativeRendering
                        }
                    }
                }

                Column {
                    id: devCol
                    visible: devRoot.hasDevices && !devRoot.isCompact
                    anchors.centerIn: parent
                    spacing: Math.round(7 * devRoot.unitScale)

                    Repeater {
                        model: devStats.devices
                        Row {
                            spacing: Math.round(10 * devRoot.unitScale)

                            Text {
                                text: modelData.icon
                                font.pixelSize: Math.max(12, Math.round(15 * devRoot.unitScale))
                                anchors.verticalCenter: parent.verticalCenter
                            }

                            Text {
                                width: Math.round(106 * devRoot.unitScale)
                                text: modelData.name
                                elide: Text.ElideRight
                                color: Qt.rgba(devRoot.resolvedColor.r, devRoot.resolvedColor.g, devRoot.resolvedColor.b, 0.88)
                                font.family: devRoot.resolvedFont
                                font.pixelSize: Math.max(10, Math.round(13 * devRoot.unitScale))
                                font.weight: Font.Medium
                                anchors.verticalCenter: parent.verticalCenter
                                renderType: Text.NativeRendering
                            }

                            Rectangle {
                                visible: devRoot.showBars
                                width: Math.round(68 * devRoot.unitScale)
                                height: Math.max(5, Math.round(7 * devRoot.unitScale))
                                radius: height * 0.5
                                color: Qt.rgba(devRoot.resolvedColor.r, devRoot.resolvedColor.g, devRoot.resolvedColor.b, 0.18)
                                anchors.verticalCenter: parent.verticalCenter

                                Rectangle {
                                    width: Math.max(0, Math.min(parent.width, Math.round(parent.width * (modelData.percent / 100.0))))
                                    height: parent.height
                                    radius: parent.radius
                                    color: devRoot.barColorFor(modelData)
                                }
                            }

                            Text {
                                text: (modelData.charging ? "⚡ " : "") + modelData.percent + "%"
                                    + (devRoot.showTimeLeft && modelData.timeText.length > 0 && modelData.timeText !== "100%" ? "  " + modelData.timeText : "")
                                color: devRoot.barColorFor(modelData)
                                font.family: devRoot.resolvedFont.length > 0 ? devRoot.resolvedFont : "monospace"
                                font.pixelSize: Math.max(10, Math.round(13 * devRoot.unitScale))
                                font.weight: Font.DemiBold
                                anchors.verticalCenter: parent.verticalCenter
                                renderType: Text.NativeRendering
                            }
                        }
                    }
                }
            }
        }
    }
}
