import QtQuick
import QtQuick.Effects
import org.rwall 1.0

Item {
    id: netRoot

    property bool active: false
    property string widgetStyle: "glass"       // minimal | glass | neon | cyber | aurora | compact
    property string widgetPosition: "bottom-right"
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
    property string interfaceName: ""
    property bool showGraph: true
    property bool showInterface: true
    property bool showTotal: false
    property int updateIntervalMs: 1000
    property bool audioReactEnabled: false
    property double audioKick: 0.0
    property bool paused: false

    visible: active && width > 180 && height > 140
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
    readonly property string resolvedFont: (fontFamily && fontFamily.trim().length > 0) ? fontFamily.trim() : "monospace"
    readonly property double unitScale: Math.max(0.55, Math.min(2.0, widgetScale * Math.min(width / 1920.0, height / 1080.0)))
    readonly property int marginPx: Math.round(Math.max(24, Math.min(width, height) * 0.055))
    readonly property int glowPad: Math.round(24 * unitScale)

    RWallNetworkStats {
        id: netStats
        active: netRoot.visible
        paused: netRoot.paused
        intervalMs: Math.max(500, Math.min(10000, netRoot.updateIntervalMs))
        interfaceName: netRoot.interfaceName
        onStatsChanged: {
            if (netRoot.showGraph && !netRoot.isCompact) {
                sparkCanvas.requestPaint()
            }
        }
    }

    Item {
        width: card.width + netRoot.glowPad * 2
        height: card.height + netRoot.glowPad * 2
        opacity: netRoot.widgetOpacity
        scale: 1.0 + Math.min(0.05, netRoot.audioKick * 0.020)
        layer.enabled: netRoot.hasGlow && netRoot.widgetOpacity < 0.99

        x: {
            let baseX = (netRoot.width - card.width) * 0.5
            if (netRoot.widgetPosition.indexOf("left") !== -1) baseX = netRoot.marginPx
            else if (netRoot.widgetPosition.indexOf("right") !== -1) baseX = netRoot.width - card.width - netRoot.marginPx
            return baseX + Math.round(netRoot.offsetX * netRoot.width) - netRoot.glowPad
        }
        y: {
            let baseY = (netRoot.height - card.height) * 0.5
            if (netRoot.widgetPosition.indexOf("top") !== -1) baseY = netRoot.marginPx
            else if (netRoot.widgetPosition.indexOf("bottom") !== -1) baseY = netRoot.height - card.height - netRoot.marginPx
            return baseY + Math.round(netRoot.offsetY * netRoot.height) - netRoot.glowPad
        }

        MultiEffect {
            readonly property bool pipelineActive: netRoot.hasGlow || netRoot.audioReactEnabled
            opacity: netRoot.isNeon
                ? Math.min(1.0, 0.84 + netRoot.audioKick * 0.35)
                : (netRoot.hasGlow
                    ? Math.min(1.0, 0.58 + netRoot.audioKick * 0.35)
                    : Math.min(0.80, netRoot.audioKick * 0.60))
            visible: pipelineActive && opacity > 0.01
            source: pipelineActive ? cardContainer : null
            anchors.fill: cardContainer
            blurEnabled: true
            blur: netRoot.isNeon ? 0.95 : Math.min(0.95, 0.50 + netRoot.audioKick * 0.45)
            blurMax: 36
            brightness: Math.min(0.85, (netRoot.isNeon ? 0.25 : 0.12) + netRoot.audioKick * 0.50)
            colorization: 0.80
            colorizationColor: netRoot.neonHaloColor
        }

        Item {
            id: cardContainer
            x: 0
            y: 0
            width: card.width + netRoot.glowPad * 2
            height: card.height + netRoot.glowPad * 2

            Rectangle {
                id: card
                x: netRoot.glowPad
                y: netRoot.glowPad
                readonly property bool hasCardFrame: netRoot.isGlass || netRoot.isNeon || netRoot.isCyber || netRoot.isAurora || netRoot.isCompact || netRoot.bgOpacity > 0.01 || netRoot.borderWidth > 0
                readonly property double innerW: netRoot.isCompact ? compactRow.implicitWidth : mainCol.implicitWidth
                readonly property double innerH: netRoot.isCompact ? compactRow.implicitHeight : mainCol.implicitHeight
                width: Math.round(innerW + (hasCardFrame ? (netRoot.isCompact ? 32 : 36) * netRoot.unitScale : 14 * netRoot.unitScale))
                height: Math.round(innerH + (hasCardFrame ? (netRoot.isCompact ? 18 : 26) * netRoot.unitScale : 10 * netRoot.unitScale))
                radius: {
                    if (netRoot.cornerRadius >= 0) return Math.round(netRoot.cornerRadius * netRoot.unitScale)
                    if (netRoot.isCompact) return height * 0.5
                    if (netRoot.isCyber) return Math.round(4 * netRoot.unitScale)
                    return hasCardFrame ? Math.round(18 * netRoot.unitScale) : 0
                }
                color: {
                    if (netRoot.bgOpacity >= 0.0) {
                        return Qt.rgba(netRoot.bgColor.r, netRoot.bgColor.g, netRoot.bgColor.b, netRoot.bgOpacity)
                    }
                    if (netRoot.isGlass || netRoot.isCompact) return Qt.rgba(0.05, 0.06, 0.10, 0.48)
                    if (netRoot.isNeon) return Qt.rgba(0.03, 0.04, 0.08, 0.44)
                    if (netRoot.isCyber) return Qt.rgba(0.04, 0.07, 0.11, 0.58)
                    return "transparent"
                }
                border.width: {
                    if (netRoot.borderWidth >= 0) return netRoot.borderWidth
                    if (netRoot.isNeon) return Math.max(1.5, Math.round(1.8 * netRoot.unitScale))
                    return (netRoot.isGlass || netRoot.isCyber || netRoot.isAurora || netRoot.isCompact) ? 1 : 0
                }
                border.color: {
                    if (netRoot.isNeon) return Qt.rgba(netRoot.neonHaloColor.r, netRoot.neonHaloColor.g, netRoot.neonHaloColor.b, 0.88)
                    if (netRoot.isCyber) return Qt.rgba(netRoot.neonHaloColor.r, netRoot.neonHaloColor.g, netRoot.neonHaloColor.b, 0.65)
                    if (netRoot.isGlass || netRoot.isAurora || netRoot.isCompact || netRoot.borderWidth > 0) {
                        return Qt.rgba(netRoot.resolvedColor.r, netRoot.resolvedColor.g, netRoot.resolvedColor.b, netRoot.borderWidth > 0 ? 0.50 : 0.26)
                    }
                    return "transparent"
                }

                Rectangle {
                    anchors.fill: parent
                    radius: parent.radius
                    visible: netRoot.isAurora && netRoot.bgOpacity < 0.0
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: Qt.rgba(netRoot.neonHaloColor.r * 0.55, netRoot.neonHaloColor.g * 0.40, netRoot.neonHaloColor.b * 0.85, 0.52) }
                        GradientStop { position: 0.5; color: Qt.rgba(0.14, 0.10, 0.26, 0.56) }
                        GradientStop { position: 1.0; color: Qt.rgba(netRoot.resolvedColor.r * 0.35, netRoot.resolvedColor.g * 0.55, netRoot.resolvedColor.b * 0.72, 0.46) }
                    }
                }

                Item {
                    anchors.fill: parent
                    visible: netRoot.isCyber
                    readonly property int bLen: Math.round(11 * netRoot.unitScale)
                    readonly property int bThick: Math.max(2, Math.round(2 * netRoot.unitScale))
                    readonly property color bCol: netRoot.neonHaloColor

                    Rectangle { x: 0; y: 0; width: parent.bLen; height: parent.bThick; color: parent.bCol }
                    Rectangle { x: 0; y: 0; width: parent.bThick; height: parent.bLen; color: parent.bCol }
                    Rectangle { anchors.right: parent.right; y: 0; width: parent.bLen; height: parent.bThick; color: parent.bCol }
                    Rectangle { anchors.right: parent.right; y: 0; width: parent.bThick; height: parent.bLen; color: parent.bCol }
                    Rectangle { x: 0; anchors.bottom: parent.bottom; width: parent.bLen; height: parent.bThick; color: parent.bCol }
                    Rectangle { x: 0; anchors.bottom: parent.bottom; width: parent.bThick; height: parent.bLen; color: parent.bCol }
                    Rectangle { anchors.right: parent.right; anchors.bottom: parent.bottom; width: parent.bLen; height: parent.bThick; color: parent.bCol }
                    Rectangle { anchors.right: parent.right; anchors.bottom: parent.bottom; width: parent.bThick; height: parent.bLen; color: parent.bCol }
                }

                // Compact 1-line pill
                Row {
                    id: compactRow
                    visible: netRoot.isCompact
                    anchors.centerIn: parent
                    spacing: Math.round(12 * netRoot.unitScale)

                    Text {
                        visible: netRoot.showInterface
                        text: netStats.activeInterface
                        color: Qt.rgba(netRoot.resolvedColor.r, netRoot.resolvedColor.g, netRoot.resolvedColor.b, 0.70)
                        font.family: netRoot.resolvedFont
                        font.pixelSize: Math.max(10, Math.round(12 * netRoot.unitScale))
                        font.weight: Font.DemiBold
                        anchors.verticalCenter: parent.verticalCenter
                        renderType: Text.NativeRendering
                    }
                    Text {
                        text: "↓ " + netStats.rxFormatted
                        color: netRoot.isNeon ? Qt.lighter(netRoot.neonHaloColor, 1.42) : netRoot.resolvedColor
                        font.family: netRoot.resolvedFont
                        font.pixelSize: Math.max(10, Math.round(13 * netRoot.unitScale))
                        font.weight: Font.DemiBold
                        anchors.verticalCenter: parent.verticalCenter
                        renderType: Text.NativeRendering
                    }
                    Text {
                        text: "↑ " + netStats.txFormatted
                        color: Qt.rgba(netRoot.resolvedColor.r, netRoot.resolvedColor.g, netRoot.resolvedColor.b, 0.84)
                        font.family: netRoot.resolvedFont
                        font.pixelSize: Math.max(10, Math.round(13 * netRoot.unitScale))
                        font.weight: Font.Medium
                        anchors.verticalCenter: parent.verticalCenter
                        renderType: Text.NativeRendering
                    }
                }

                // Full card with Download/Upload + Sparkline Graph
                Column {
                    id: mainCol
                    visible: !netRoot.isCompact
                    anchors.centerIn: parent
                    spacing: Math.round(6 * netRoot.unitScale)

                    Row {
                        width: Math.round(212 * netRoot.unitScale)
                        spacing: Math.round(8 * netRoot.unitScale)

                        Text {
                            visible: netRoot.showInterface
                            text: "NET  " + netStats.activeInterface
                            color: Qt.rgba(netRoot.resolvedColor.r, netRoot.resolvedColor.g, netRoot.resolvedColor.b, 0.72)
                            font.family: netRoot.resolvedFont
                            font.pixelSize: Math.max(9, Math.round(12 * netRoot.unitScale))
                            font.weight: Font.DemiBold
                            renderType: Text.NativeRendering
                        }
                    }

                    Row {
                        spacing: Math.round(16 * netRoot.unitScale)

                        Text {
                            width: Math.round(102 * netRoot.unitScale)
                            text: "↓ " + netStats.rxFormatted
                            color: netRoot.isNeon ? Qt.lighter(netRoot.neonHaloColor, 1.45) : netRoot.resolvedColor
                            font.family: netRoot.resolvedFont
                            font.pixelSize: Math.max(11, Math.round(15 * netRoot.unitScale))
                            font.weight: Font.DemiBold
                            style: netRoot.isNeon ? Text.Normal : Text.Outline
                            styleColor: Qt.rgba(0, 0, 0, 0.50)
                            renderType: Text.NativeRendering
                        }

                        Text {
                            width: Math.round(98 * netRoot.unitScale)
                            text: "↑ " + netStats.txFormatted
                            color: Qt.rgba(netRoot.resolvedColor.r, netRoot.resolvedColor.g, netRoot.resolvedColor.b, 0.86)
                            font.family: netRoot.resolvedFont
                            font.pixelSize: Math.max(11, Math.round(15 * netRoot.unitScale))
                            font.weight: Font.Medium
                            style: netRoot.isNeon ? Text.Normal : Text.Outline
                            styleColor: Qt.rgba(0, 0, 0, 0.50)
                            renderType: Text.NativeRendering
                        }
                    }

                    Canvas {
                        id: sparkCanvas
                        visible: netRoot.showGraph
                        width: Math.round(212 * netRoot.unitScale)
                        height: Math.round(44 * netRoot.unitScale)
                        onWidthChanged: requestPaint()
                        onPaint: {
                            const ctx = getContext("2d")
                            ctx.reset()
                            const w = width
                            const h = height
                            if (w <= 4 || h <= 4) return

                            // Subtle baseline
                            ctx.strokeStyle = Qt.rgba(netRoot.resolvedColor.r, netRoot.resolvedColor.g, netRoot.resolvedColor.b, 0.16)
                            ctx.lineWidth = 1
                            ctx.beginPath()
                            ctx.moveTo(0, h - 1)
                            ctx.lineTo(w, h - 1)
                            ctx.stroke()

                            function drawSeries(arr, strokeCol, fillAlpha, lw) {
                                if (!arr || arr.length < 2) return
                                const step = w / (arr.length - 1)
                                ctx.beginPath()
                                for (let i = 0; i < arr.length; ++i) {
                                    const x = i * step
                                    const y = h - 2 - Math.max(0, Math.min(1, arr[i])) * (h - 5)
                                    if (i === 0) ctx.moveTo(x, y)
                                    else ctx.lineTo(x, y)
                                }
                                ctx.strokeStyle = strokeCol
                                ctx.lineWidth = lw
                                ctx.lineJoin = "round"
                                ctx.stroke()

                                if (fillAlpha > 0) {
                                    ctx.lineTo(w, h - 1)
                                    ctx.lineTo(0, h - 1)
                                    ctx.closePath()
                                    ctx.fillStyle = Qt.rgba(strokeCol.r, strokeCol.g, strokeCol.b, fillAlpha)
                                    ctx.fill()
                                }
                            }

                            const dlCol = netRoot.isNeon || netRoot.isCyber ? netRoot.neonHaloColor : netRoot.resolvedColor
                            const ulCol = Qt.rgba(
                                Math.min(1.0, dlCol.r * 0.75 + 0.25),
                                Math.min(1.0, dlCol.g * 0.55 + 0.15),
                                Math.min(1.0, dlCol.b * 0.90 + 0.10),
                                0.72
                            )
                            drawSeries(netStats.txHistory, ulCol, 0.08, Math.max(1.2, 1.3 * netRoot.unitScale))
                            drawSeries(netStats.rxHistory, dlCol, 0.20, Math.max(1.6, 1.9 * netRoot.unitScale))
                        }
                    }

                    Text {
                        visible: netRoot.showTotal
                        text: "Сесія:  ↓ " + netStats.totalRxGb.toFixed(2) + " GB   ↑ " + netStats.totalTxGb.toFixed(2) + " GB"
                        color: Qt.rgba(netRoot.resolvedColor.r, netRoot.resolvedColor.g, netRoot.resolvedColor.b, 0.70)
                        font.family: netRoot.resolvedFont
                        font.pixelSize: Math.max(9, Math.round(11 * netRoot.unitScale))
                        renderType: Text.NativeRendering
                    }
                }
            }
        }
    }
}
