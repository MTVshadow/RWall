import QtQuick
import QtQuick.Effects
import org.rwall 1.0

Item {
    id: sysRoot

    property bool active: false
    property string widgetStyle: "glass"       // minimal | glass | neon | cyber | aurora | compact
    property string widgetPosition: "bottom-left"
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
    property bool showCpu: true
    property bool showRam: true
    property bool showGpu: true
    property bool showVram: true
    property bool showTemp: true
    property bool showDisks: true
    property string diskPaths: ""
    property bool showBars: true
    property int updateIntervalMs: 2000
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
    readonly property string resolvedValueFont: (fontFamily && fontFamily.trim().length > 0) ? fontFamily.trim() : "monospace"
    readonly property string resolvedLabelFont: (fontFamily && fontFamily.trim().length > 0) ? fontFamily.trim() : (isCyber ? "monospace" : "")
    readonly property color resolvedColor: {
        if (colorMode === "auto") return accentColor
        if (colorMode === "custom") return customColor
        return "#FFFFFF"
    }
    readonly property color neonHaloColor: colorMode === "white" ? "#59D9FF" : resolvedColor
    readonly property double unitScale: Math.max(0.55, Math.min(2.0, widgetScale * Math.min(width / 1920.0, height / 1080.0)))
    readonly property int marginPx: Math.round(Math.max(24, Math.min(width, height) * 0.055))
    readonly property int glowPad: Math.round(24 * unitScale)

    RWallSystemStats {
        id: stats
        active: sysRoot.visible
        paused: sysRoot.paused
        intervalMs: Math.max(500, Math.min(10000, sysRoot.updateIntervalMs))
        diskPaths: sysRoot.diskPaths
    }

    Item {
        width: card.width + sysRoot.glowPad * 2
        height: card.height + sysRoot.glowPad * 2
        opacity: sysRoot.widgetOpacity
        scale: 1.0 + Math.min(0.05, sysRoot.audioKick * 0.020)
        // Stable FBO flag (never toggled per beat to prevent GPU FBO thrashing)
        layer.enabled: sysRoot.hasGlow && sysRoot.widgetOpacity < 0.99
        x: {
            let baseX = (sysRoot.width - card.width) * 0.5
            if (sysRoot.widgetPosition.indexOf("left") !== -1) baseX = sysRoot.marginPx
            else if (sysRoot.widgetPosition.indexOf("right") !== -1) baseX = sysRoot.width - card.width - sysRoot.marginPx
            return baseX + Math.round(sysRoot.offsetX * sysRoot.width) - sysRoot.glowPad
        }
        y: {
            let baseY = (sysRoot.height - card.height) * 0.5
            if (sysRoot.widgetPosition.indexOf("top") !== -1) baseY = sysRoot.marginPx
            else if (sysRoot.widgetPosition.indexOf("bottom") !== -1) baseY = sysRoot.height - card.height - sysRoot.marginPx
            return baseY + Math.round(sysRoot.offsetY * sysRoot.height) - sysRoot.glowPad
        }

        MultiEffect {
            readonly property bool pipelineActive: sysRoot.hasGlow || sysRoot.audioReactEnabled
            opacity: sysRoot.isNeon
                ? Math.min(1.0, 0.84 + sysRoot.audioKick * 0.35)
                : (sysRoot.hasGlow
                    ? Math.min(1.0, 0.58 + sysRoot.audioKick * 0.35)
                    : Math.min(0.80, sysRoot.audioKick * 0.60))
            visible: pipelineActive && opacity > 0.01
            source: pipelineActive ? cardContainer : null
            anchors.fill: cardContainer
            blurEnabled: true
            blur: sysRoot.isNeon ? 0.95 : Math.min(0.95, 0.50 + sysRoot.audioKick * 0.45)
            blurMax: 36
            brightness: Math.min(0.85, (sysRoot.isNeon ? 0.25 : 0.12) + sysRoot.audioKick * 0.50)
            colorization: 0.80
            colorizationColor: sysRoot.neonHaloColor
        }

        Item {
            id: cardContainer
            x: 0
            y: 0
            width: card.width + sysRoot.glowPad * 2
            height: card.height + sysRoot.glowPad * 2

            Rectangle {
                id: card
                x: sysRoot.glowPad
                y: sysRoot.glowPad
                readonly property bool hasCardFrame: sysRoot.isGlass || sysRoot.isNeon || sysRoot.isCyber || sysRoot.isAurora || sysRoot.isCompact || sysRoot.bgOpacity > 0.01 || sysRoot.borderWidth > 0
                readonly property double innerW: sysRoot.isCompact ? compactRow.implicitWidth : col.implicitWidth
                readonly property double innerH: sysRoot.isCompact ? compactRow.implicitHeight : col.implicitHeight
                width: Math.round(innerW + (hasCardFrame ? (sysRoot.isCompact ? 34 : 38) * sysRoot.unitScale : 14 * sysRoot.unitScale))
                height: Math.round(innerH + (hasCardFrame ? (sysRoot.isCompact ? 18 : 28) * sysRoot.unitScale : 10 * sysRoot.unitScale))
                radius: {
                    if (sysRoot.cornerRadius >= 0) return Math.round(sysRoot.cornerRadius * sysRoot.unitScale)
                    if (sysRoot.isCompact) return height * 0.5
                    if (sysRoot.isCyber) return Math.round(4 * sysRoot.unitScale)
                    return hasCardFrame ? Math.round(18 * sysRoot.unitScale) : 0
                }
                color: {
                    if (sysRoot.bgOpacity >= 0.0) {
                        return Qt.rgba(sysRoot.bgColor.r, sysRoot.bgColor.g, sysRoot.bgColor.b, sysRoot.bgOpacity)
                    }
                    if (sysRoot.isGlass || sysRoot.isCompact) return Qt.rgba(0.05, 0.06, 0.10, 0.48)
                    if (sysRoot.isNeon) return Qt.rgba(0.03, 0.04, 0.08, 0.44)
                    if (sysRoot.isCyber) return Qt.rgba(0.04, 0.07, 0.11, 0.58)
                    return "transparent"
                }
                border.width: {
                    if (sysRoot.borderWidth >= 0) return sysRoot.borderWidth
                    if (sysRoot.isNeon) return Math.max(1.5, Math.round(1.8 * sysRoot.unitScale))
                    return (sysRoot.isGlass || sysRoot.isCyber || sysRoot.isAurora || sysRoot.isCompact) ? 1 : 0
                }
                border.color: {
                    if (sysRoot.isNeon) return Qt.rgba(sysRoot.neonHaloColor.r, sysRoot.neonHaloColor.g, sysRoot.neonHaloColor.b, 0.88)
                    if (sysRoot.isCyber) return Qt.rgba(sysRoot.neonHaloColor.r, sysRoot.neonHaloColor.g, sysRoot.neonHaloColor.b, 0.65)
                    if (sysRoot.isGlass || sysRoot.isAurora || sysRoot.isCompact || sysRoot.borderWidth > 0) {
                        return Qt.rgba(sysRoot.resolvedColor.r, sysRoot.resolvedColor.g, sysRoot.resolvedColor.b, sysRoot.borderWidth > 0 ? 0.50 : 0.26)
                    }
                    return "transparent"
                }

                // Aurora multi-stop gradient card
                Rectangle {
                    anchors.fill: parent
                    radius: parent.radius
                    visible: sysRoot.isAurora && sysRoot.bgOpacity < 0.0
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: Qt.rgba(sysRoot.neonHaloColor.r * 0.55, sysRoot.neonHaloColor.g * 0.40, sysRoot.neonHaloColor.b * 0.85, 0.52) }
                        GradientStop { position: 0.5; color: Qt.rgba(0.14, 0.10, 0.26, 0.56) }
                        GradientStop { position: 1.0; color: Qt.rgba(sysRoot.resolvedColor.r * 0.35, sysRoot.resolvedColor.g * 0.55, sysRoot.resolvedColor.b * 0.72, 0.46) }
                    }
                }

                // Cyber HUD brackets
                Item {
                    anchors.fill: parent
                    visible: sysRoot.isCyber
                    readonly property int bLen: Math.round(11 * sysRoot.unitScale)
                    readonly property int bThick: Math.max(2, Math.round(2 * sysRoot.unitScale))
                    readonly property color bCol: sysRoot.neonHaloColor

                    Rectangle { x: 0; y: 0; width: parent.bLen; height: parent.bThick; color: parent.bCol }
                    Rectangle { x: 0; y: 0; width: parent.bThick; height: parent.bLen; color: parent.bCol }
                    Rectangle { anchors.right: parent.right; y: 0; width: parent.bLen; height: parent.bThick; color: parent.bCol }
                    Rectangle { anchors.right: parent.right; y: 0; width: parent.bThick; height: parent.bLen; color: parent.bCol }
                    Rectangle { x: 0; anchors.bottom: parent.bottom; width: parent.bLen; height: parent.bThick; color: parent.bCol }
                    Rectangle { x: 0; anchors.bottom: parent.bottom; width: parent.bThick; height: parent.bLen; color: parent.bCol }
                    Rectangle { anchors.right: parent.right; anchors.bottom: parent.bottom; width: parent.bLen; height: parent.bThick; color: parent.bCol }
                    Rectangle { anchors.right: parent.right; anchors.bottom: parent.bottom; width: parent.bThick; height: parent.bLen; color: parent.bCol }
                }

                // Compact single-row pill layout
                Row {
                    id: compactRow
                    visible: sysRoot.isCompact
                    anchors.centerIn: parent
                    spacing: Math.round(14 * sysRoot.unitScale)

                    Text {
                        visible: sysRoot.showCpu
                        text: "CPU " + stats.cpuPercent + "%" + (sysRoot.showTemp && stats.cpuTempC > 0 ? " " + stats.cpuTempC + "°" : "")
                        color: sysRoot.resolvedColor
                        font.family: sysRoot.resolvedValueFont
                        font.pixelSize: Math.max(10, Math.round(13 * sysRoot.unitScale))
                        font.weight: Font.DemiBold
                        renderType: Text.NativeRendering
                    }
                    Text {
                        visible: sysRoot.showRam
                        text: "RAM " + stats.ramUsedGb.toFixed(1) + "G"
                        color: Qt.rgba(sysRoot.resolvedColor.r, sysRoot.resolvedColor.g, sysRoot.resolvedColor.b, 0.88)
                        font.family: sysRoot.resolvedValueFont
                        font.pixelSize: Math.max(10, Math.round(13 * sysRoot.unitScale))
                        font.weight: Font.Medium
                        renderType: Text.NativeRendering
                    }
                    Text {
                        visible: sysRoot.showGpu && stats.hasGpu
                        text: "GPU " + stats.gpuPercent + "%" + (sysRoot.showTemp && stats.gpuTempC > 0 ? " " + stats.gpuTempC + "°" : "")
                        color: sysRoot.resolvedColor
                        font.family: sysRoot.resolvedValueFont
                        font.pixelSize: Math.max(10, Math.round(13 * sysRoot.unitScale))
                        font.weight: Font.DemiBold
                        renderType: Text.NativeRendering
                    }
                    Text {
                        visible: sysRoot.showGpu && sysRoot.showVram && stats.vramTotalGb > 0.1
                        text: "VRAM " + stats.vramUsedGb.toFixed(1) + "G"
                        color: Qt.rgba(sysRoot.resolvedColor.r, sysRoot.resolvedColor.g, sysRoot.resolvedColor.b, 0.84)
                        font.family: sysRoot.resolvedValueFont
                        font.pixelSize: Math.max(10, Math.round(13 * sysRoot.unitScale))
                        font.weight: Font.Medium
                        renderType: Text.NativeRendering
                    }
                    Repeater {
                        model: sysRoot.showDisks ? stats.disks : []
                        Text {
                            text: modelData.label + " " + modelData.percent + "%"
                            color: Qt.rgba(sysRoot.resolvedColor.r, sysRoot.resolvedColor.g, sysRoot.resolvedColor.b, 0.84)
                            font.family: sysRoot.resolvedValueFont
                            font.pixelSize: Math.max(10, Math.round(13 * sysRoot.unitScale))
                            font.weight: Font.Medium
                            renderType: Text.NativeRendering
                        }
                    }
                }

                Column {
                    id: col
                    visible: !sysRoot.isCompact
                    anchors.centerIn: parent
                    spacing: Math.round(7 * sysRoot.unitScale)

                    component MetricRow: Row {
                        property string labelText: ""
                        property string valueText: ""
                        property double ratio: 0.0

                        spacing: Math.round(10 * sysRoot.unitScale)

                        Text {
                            width: Math.round(48 * sysRoot.unitScale)
                            text: labelText
                            color: Qt.rgba(sysRoot.resolvedColor.r, sysRoot.resolvedColor.g, sysRoot.resolvedColor.b, 0.76)
                            font.family: sysRoot.resolvedLabelFont
                            font.pixelSize: Math.max(10, Math.round(14 * sysRoot.unitScale))
                            font.weight: Font.DemiBold
                            anchors.verticalCenter: parent.verticalCenter
                            renderType: Text.NativeRendering
                        }

                        Rectangle {
                            visible: sysRoot.showBars
                            width: Math.round(88 * sysRoot.unitScale)
                            height: Math.max(4, Math.round(6 * sysRoot.unitScale))
                            radius: height * 0.5
                            color: Qt.rgba(sysRoot.resolvedColor.r, sysRoot.resolvedColor.g, sysRoot.resolvedColor.b, 0.18)
                            anchors.verticalCenter: parent.verticalCenter

                            Rectangle {
                                width: Math.max(0, Math.min(parent.width, Math.round(parent.width * Math.max(0, Math.min(1, ratio)))))
                                height: parent.height
                                radius: parent.radius
                                color: (sysRoot.isNeon || sysRoot.isCyber)
                                    ? Qt.lighter(sysRoot.neonHaloColor, 1.35)
                                    : sysRoot.resolvedColor
                            }
                        }

                        Item {
                            width: Math.round(115 * sysRoot.unitScale)
                            height: valText.implicitHeight
                            anchors.verticalCenter: parent.verticalCenter

                            Text {
                                visible: !sysRoot.isNeon
                                text: valText.text
                                font: valText.font
                                color: Qt.rgba(0, 0, 0, 0.52)
                                x: 1
                                y: 2
                            }

                            Text {
                                id: valText
                                text: valueText
                                color: sysRoot.isNeon
                                    ? Qt.lighter(sysRoot.neonHaloColor, 1.42)
                                    : sysRoot.resolvedColor
                                font.pixelSize: Math.max(10, Math.round(14 * sysRoot.unitScale))
                                font.family: sysRoot.resolvedValueFont
                                font.weight: Font.Medium
                                renderType: Text.NativeRendering
                            }
                        }
                    }

                    MetricRow {
                        visible: sysRoot.showCpu
                        labelText: "CPU"
                        ratio: stats.cpuPercent / 100.0
                        valueText: stats.cpuPercent + "%" + (sysRoot.showTemp && stats.cpuTempC > 0 ? "  " + stats.cpuTempC + "°C" : "")
                    }

                    MetricRow {
                        visible: sysRoot.showRam
                        labelText: "RAM"
                        ratio: stats.ramPercent / 100.0
                        valueText: stats.ramUsedGb.toFixed(1) + "/" + stats.ramTotalGb.toFixed(0) + " GB"
                    }

                    MetricRow {
                        visible: sysRoot.showGpu && stats.hasGpu
                        labelText: "GPU"
                        ratio: stats.gpuPercent / 100.0
                        valueText: stats.gpuPercent + "%" + (sysRoot.showTemp && stats.gpuTempC > 0 ? "  " + stats.gpuTempC + "°C" : "")
                    }

                    MetricRow {
                        visible: sysRoot.showGpu && sysRoot.showVram && stats.vramTotalGb > 0.1
                        labelText: "VRAM"
                        ratio: stats.vramTotalGb > 0 ? (stats.vramUsedGb / stats.vramTotalGb) : 0
                        valueText: stats.vramUsedGb.toFixed(1) + "/" + stats.vramTotalGb.toFixed(0) + " GB"
                    }

                    Repeater {
                        model: sysRoot.showDisks ? stats.disks : []
                        MetricRow {
                            labelText: modelData.label
                            ratio: modelData.percent / 100.0
                            valueText: {
                                const tot = modelData.totalGb
                                const usd = modelData.usedGb
                                if (tot >= 1000.0) {
                                    return (usd / 1024.0).toFixed(2) + "/" + (tot / 1024.0).toFixed(1) + " TB"
                                }
                                return Math.round(usd) + "/" + Math.round(tot) + " GB"
                            }
                        }
                    }
                }
            }
        }
    }
}
