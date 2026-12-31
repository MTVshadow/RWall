// @name Audio Greeting HUD
// @description Привітання за часом доби, живий 16-смуговий еквалайзер та поточний трек (QML / JS)
import QtQuick

Item {
    id: root
    anchors.fill: parent

    // Автоматично передається RWall:
    // rwall.audioBass, rwall.audioKick, rwall.audioBands (16 значень 0..1),
    // rwall.accentColor, rwall.accentColor2, rwall.mprisPlaying, rwall.mprisTitle,
    // rwall.mprisArtist, rwall.paused, rwall.width, rwall.height
    property var rwall: null

    readonly property color accent: (rwall && rwall.accentColor) ? rwall.accentColor : "#59D9FF"
    readonly property bool isPaused: rwall ? !!rwall.paused : false
    readonly property double kick: rwall ? (Number(rwall.audioKick) || 0.0) : 0.0

    property string greetingText: "Вітаю"
    property string clockShort: ""

    function refreshClock() {
        const now = new Date()
        const h = now.getHours()
        if (h >= 5 && h < 12) root.greetingText = "Доброго ранку"
        else if (h >= 12 && h < 18) root.greetingText = "Доброго дня"
        else if (h >= 18 && h < 23) root.greetingText = "Доброго вечора"
        else root.greetingText = "Доброї ночі"

        const hh = String(h).padStart(2, "0")
        const mm = String(now.getMinutes()).padStart(2, "0")
        root.clockShort = hh + ":" + mm
    }

    Component.onCompleted: refreshClock()

    Timer {
        interval: 15000
        running: !root.isPaused
        repeat: true
        onTriggered: root.refreshClock()
    }

    // Repaint the mini 16-band Canvas only when audio bands update and not paused
    Connections {
        target: root.rwall
        ignoreUnknownSignals: true
        function onAudioBandsChanged() {
            if (!root.isPaused) eqCanvas.requestPaint()
        }
    }

    Rectangle {
        id: card
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 44
        width: Math.min(parent.width - 48, 360)
        height: contentCol.implicitHeight + 28
        radius: 16
        color: Qt.rgba(0.05, 0.07, 0.12, 0.56)
        border.width: 1
        border.color: Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.42 + Math.min(0.45, root.kick * 0.4))
        scale: 1.0 + Math.min(0.035, root.kick * 0.025)

        Behavior on scale { NumberAnimation { duration: 75; easing.type: Easing.OutQuad } }

        Column {
            id: contentCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.margins: 16
            spacing: 8

            Row {
                width: parent.width
                spacing: 8

                Text {
                    text: root.greetingText
                    color: "#F4F7FF"
                    font.pixelSize: 18
                    font.weight: Font.DemiBold
                }

                Item { width: Math.max(8, parent.width - 180); height: 1 }

                Text {
                    text: root.clockShort
                    color: root.accent
                    font.pixelSize: 17
                    font.weight: Font.Bold
                }
            }

            Text {
                width: parent.width
                visible: text.length > 0
                elide: Text.ElideRight
                color: Qt.rgba(1, 1, 1, 0.80)
                font.pixelSize: 12
                text: {
                    if (!root.rwall || !root.rwall.mprisTitle) return ""
                    const artist = root.rwall.mprisArtist ? (root.rwall.mprisArtist + " — ") : ""
                    return (root.rwall.mprisPlaying ? "▶ " : "⏸ ") + artist + root.rwall.mprisTitle
                }
            }

            Canvas {
                id: eqCanvas
                width: parent.width
                height: 36
                onPaint: {
                    const ctx = getContext("2d")
                    ctx.clearRect(0, 0, width, height)
                    const bands = (root.rwall && root.rwall.audioBands) ? root.rwall.audioBands : []
                    const n = 16
                    const gap = 4
                    const barW = Math.max(3, (width - gap * (n - 1)) / n)
                    for (let i = 0; i < n; ++i) {
                        const v = i < bands.length ? Math.max(0.06, Math.min(1.0, Number(bands[i]) || 0.0)) : 0.08
                        const bh = Math.max(3, v * (height - 2))
                        const x = i * (barW + gap)
                        const y = height - bh
                        ctx.fillStyle = Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.35 + v * 0.65)
                        ctx.fillRect(x, y, barW, bh)
                    }
                }
            }
        }
    }
}
