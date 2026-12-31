import QtQuick

Item {
    id: host

    property bool active: false
    property string widgetPathsJson: "[]"
    property var rwallApi: null

    readonly property var widgetPaths: {
        if (!host.active || !host.widgetPathsJson || host.widgetPathsJson.trim().length === 0) {
            return []
        }
        try {
            const arr = JSON.parse(host.widgetPathsJson)
            if (!Array.isArray(arr)) return []
            const out = []
            for (let i = 0; i < arr.length; ++i) {
                const raw = String(arr[i] || "").trim()
                if (raw.length > 0 && out.indexOf(raw) === -1) {
                    out.push(raw)
                }
            }
            return out
        } catch (e) {
            return []
        }
    }

    function toFileUrl(p) {
        if (!p) return ""
        if (p.indexOf("file://") === 0) return p
        const encoded = p.replace(/%/g, "%25").replace(/#/g, "%23").replace(/\?/g, "%3F")
        return "file://" + encoded
    }

    Repeater {
        model: host.widgetPaths

        Loader {
            id: widgetLoader
            anchors.fill: parent
            active: host.active && modelData.length > 0
            source: active ? host.toFileUrl(modelData) : ""

            onLoaded: {
                if (item && item.hasOwnProperty("rwall")) {
                    item.rwall = Qt.binding(() => host.rwallApi)
                }
            }

            onStatusChanged: {
                if (status === Loader.Error) {
                    console.warn("[RWall] Custom QML widget failed to load:", modelData)
                }
            }
        }
    }
}
