import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

QQC2.ApplicationWindow {
    id: win
    width: 960
    height: 760
    minimumWidth: 680
    minimumHeight: 520
    visible: true
    title: "RWall Studio — Налаштування (" + wmLabel + ")"

    readonly property string wmLabel: {
        const c = wmWatcher.compositor
        if (c === "hyprland") return "Hyprland"
        if (c === "sway") return "Sway"
        if (c === "niri") return "Niri"
        if (c === "i3") return "i3 (X11)"
        if (c === "bspwm") return "bspwm (X11)"
        if (c === "gnome") return "GNOME (Extension Bridge)"
        return "Wayland / X11"
    }

    property string selectedOutput: rwallScreens.length > 0 ? rwallScreens[0] : "__all__"
    property bool liveApply: true
    property bool syncingFromDisk: false
    property var monitorModel: {
        const list = [{ value: "__all__", label: "Усі монітори разом" }]
        for (let i = 0; i < rwallScreens.length; ++i) {
            list.push({ value: rwallScreens[i], label: "Монітор: " + rwallScreens[i] })
        }
        return list
    }

    function loadIntoConfigItem(item) {
        if (!item) return
        win.syncingFromDisk = true
        const map = daemonConfig.configForOutput(win.selectedOutput)
        for (const k in map) {
            const prop = "cfg_" + k
            if (item[prop] !== undefined) {
                item[prop] = map[k]
            }
        }
        win.syncingFromDisk = false
    }

    function saveAllFromConfigItem(item) {
        if (!item) return
        const base = daemonConfig.configForOutput(win.selectedOutput)
        const out = {}
        for (const k in base) {
            const prop = "cfg_" + k
            if (item[prop] !== undefined) {
                out[k] = item[prop]
            }
        }
        daemonConfig.setOutputConfig(win.selectedOutput, out)
        daemonConfig.saveNow()
    }

    header: QQC2.ToolBar {
        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            spacing: 10

            QQC2.Label {
                text: "RWall Studio"
                font.bold: true
                font.pointSize: Kirigami.Theme.defaultFont.pointSize + 2
            }

            Rectangle {
                radius: 4
                color: Qt.rgba(Kirigami.Theme.highlightColor.r, Kirigami.Theme.highlightColor.g, Kirigami.Theme.highlightColor.b, 0.20)
                border.width: 1
                border.color: Qt.rgba(Kirigami.Theme.highlightColor.r, Kirigami.Theme.highlightColor.g, Kirigami.Theme.highlightColor.b, 0.55)
                implicitWidth: wmBadge.implicitWidth + 12
                implicitHeight: wmBadge.implicitHeight + 6

                QQC2.Label {
                    id: wmBadge
                    anchors.centerIn: parent
                    text: win.wmLabel
                    font.pointSize: Kirigami.Theme.smallFont.pointSize
                    font.bold: true
                }
            }

            QQC2.ComboBox {
                id: monitorCombo
                Layout.minimumWidth: 210
                model: win.monitorModel
                textRole: "label"
                currentIndex: rwallScreens.length > 0 ? 1 : 0
                onActivated: {
                    win.selectedOutput = win.monitorModel[currentIndex].value
                    win.loadIntoConfigItem(configLoader.item)
                }
            }

            Item { Layout.fillWidth: true }

            QQC2.CheckBox {
                text: "Наживо"
                checked: win.liveApply
                onToggled: win.liveApply = checked
            }

            QQC2.Button {
                text: "Застосувати"
                highlighted: true
                onClicked: win.saveAllFromConfigItem(configLoader.item)
            }
        }
    }

    QQC2.ScrollView {
        anchors.fill: parent
        anchors.margins: 12
        clip: true
        contentWidth: availableWidth

        Loader {
            id: configLoader
            width: parent.width
            source: rwallUiUrl + "/config.qml"

            onLoaded: {
                win.loadIntoConfigItem(item)

                // Wire live two-way sync for every `cfg_*` property exposed by config.qml!
                const map = daemonConfig.configForOutput(win.selectedOutput)
                for (const key in map) {
                    const propName = "cfg_" + key
                    const sigName = propName + "Changed"
                    if (item[propName] !== undefined && item[sigName] && typeof item[sigName].connect === "function") {
                        (function(k, p) {
                            item[sigName].connect(function() {
                                if (!win.syncingFromDisk && win.liveApply) {
                                    daemonConfig.setValue(win.selectedOutput, k, item[p])
                                }
                            })
                        })(key, propName)
                    }
                }
            }
        }
    }

    footer: QQC2.ToolBar {
        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            QQC2.Label {
                text: "Конфіг демона: " + daemonConfig.configPath
                opacity: 0.72
                font.pointSize: Kirigami.Theme.smallFont.pointSize
                elide: Text.ElideMiddle
                Layout.fillWidth: true
            }
        }
    }
}
