import QtQuick
import QtQuick.Effects
import "./org/rwall"

Item {
    id: sysRoot

    property bool active: false
    property string widgetStyle: "glass"       // minimal | glass | neon
    property string widgetPosition: "bottom-left"
    property double widgetScale: 1.0
    property double widgetOpacity: 0.90
    property string colorMode: "white"         // white | auto | custom
    property color customColor: "#FFFFFF"
    property color accentColor: "#73D9FF"
    property bool showGpu: true
    property bool showTemp: true
    property bool audioReactEnabled: false
    property double audioKick: 0.0
    property bool paused: false

    visible: active && width > 180 && height > 140
    opacity: visible ? 1.0 : 0.0

    readonly property bool isNeon: widgetStyle === "neon"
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
        intervalMs: 2000
    }

    Item {
        width: card.width + sysRoot.glowPad * 2
        height: card.height + sysRoot.glowPad * 2
        opacity: sysRoot.widgetOpacity
        scale: 1.0 + Math.min(0.05, sysRoot.audioKick * 0.020)
        // Stable FBO flag (never toggled per beat to prevent GPU FBO thrashing)
        layer.enabled: sysRoot.isNeon && sysRoot.widgetOpacity < 0.99
        x: {
            let baseX = (sysRoot.width - card.width) * 0.5
            if (sysRoot.widgetPosition.indexOf("left") !== -1) baseX = sysRoot.marginPx
            else if (sysRoot.widgetPosition.indexOf("right") !== -1) baseX = sysRoot.width - card.width - sysRoot.marginPx
            return baseX - sysRoot.glowPad
        }
        y: {
            let baseY = (sysRoot.height - card.height) * 0.5
            if (sysRoot.widgetPosition.indexOf("top") !== -1) baseY = sysRoot.marginPx
            else if (sysRoot.widgetPosition.indexOf("bottom") !== -1) baseY = sysRoot.height - card.height - sysRoot.marginPx
            return baseY - sysRoot.glowPad
        }

        MultiEffect {
            readonly property bool pipelineActive: sysRoot.isNeon || sysRoot.audioReactEnabled
            opacity: sysRoot.isNeon
                ? Math.min(1.0, 0.84 + sysRoot.audioKick * 0.35)
                : Math.min(0.80, sysRoot.audioKick * 0.60)
            visible: pipelineActive && opacity > 0.01
            source: pipelineActive ? cardContainer : null
            anchors.fill: cardContainer
            blurEnabled: true
            blur: sysRoot.isNeon ? 0.95 : Math.min(0.95, 0.45 + sysRoot.audioKick * 0.45)
            blurMax: 36
            brightness: Math.min(0.85, (sysRoot.isNeon ? 0.25 : 0.10) + sysRoot.audioKick * 0.50)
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
                width: Math.round(col.implicitWidth + ((sysRoot.widgetStyle === "glass" || sysRoot.isNeon) ? 38 * sysRoot.unitScale : 14 * sysRoot.unitScale))
                height: Math.round(col.implicitHeight + ((sysRoot.widgetStyle === "glass" || sysRoot.isNeon) ? 28 * sysRoot.unitScale : 10 * sysRoot.unitScale))
                radius: (sysRoot.widgetStyle === "glass" || sysRoot.isNeon) ? Math.round(18 * sysRoot.unitScale) : 0
                color: sysRoot.widgetStyle === "glass"
                    ? Qt.rgba(0.05, 0.06, 0.10, 0.48)
                    : (sysRoot.isNeon ? Qt.rgba(0.03, 0.04, 0.08, 0.44) : "transparent")
                border.width: sysRoot.isNeon ? Math.max(1.5, Math.round(1.8 * sysRoot.unitScale)) : (sysRoot.widgetStyle === "glass" ? 1 : 0)
                border.color: sysRoot.isNeon
                    ? Qt.rgba(sysRoot.neonHaloColor.r, sysRoot.neonHaloColor.g, sysRoot.neonHaloColor.b, 0.88)
                    : (sysRoot.widgetStyle === "glass"
                        ? Qt.rgba(sysRoot.resolvedColor.r, sysRoot.resolvedColor.g, sysRoot.resolvedColor.b, 0.26)
                        : "transparent")

                Column {
                    id: col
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
                            font.pixelSize: Math.max(10, Math.round(14 * sysRoot.unitScale))
                            font.weight: Font.DemiBold
                            anchors.verticalCenter: parent.verticalCenter
                            renderType: Text.NativeRendering
                        }

                        Rectangle {
                            width: Math.round(88 * sysRoot.unitScale)
                            height: Math.max(4, Math.round(6 * sysRoot.unitScale))
                            radius: height * 0.5
                            color: Qt.rgba(sysRoot.resolvedColor.r, sysRoot.resolvedColor.g, sysRoot.resolvedColor.b, 0.18)
                            anchors.verticalCenter: parent.verticalCenter

                            Rectangle {
                                width: Math.max(0, Math.min(parent.width, Math.round(parent.width * Math.max(0, Math.min(1, ratio)))))
                                height: parent.height
                                radius: parent.radius
                                color: sysRoot.isNeon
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
                                font.family: "monospace"
                                font.weight: Font.Medium
                                renderType: Text.NativeRendering
                            }
                        }
                    }

                    MetricRow {
                        labelText: "CPU"
                        ratio: stats.cpuPercent / 100.0
                        valueText: stats.cpuPercent + "%" + (sysRoot.showTemp && stats.cpuTempC > 0 ? "  " + stats.cpuTempC + "°C" : "")
                    }

                    MetricRow {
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
                        visible: sysRoot.showGpu && stats.vramTotalGb > 0.1
                        labelText: "VRAM"
                        ratio: stats.vramTotalGb > 0 ? (stats.vramUsedGb / stats.vramTotalGb) : 0
                        valueText: stats.vramUsedGb.toFixed(1) + "/" + stats.vramTotalGb.toFixed(0) + " GB"
                    }
                }
            }
        }
    }
}
