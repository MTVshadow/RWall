import QtQuick
import org.rwall 1.0

Item {
    id: host

    property bool active: false
    property string widgetPathsJson: "[]"
    property var rwallApi: null

    RWallTools {
        id: widgetTools
    }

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
                    // Enforce strict local-only .qml allowlist inside ~/.config/rwall/widgets/
                    if (widgetTools.isAllowedUserWidgetPath(raw)) {
                        out.push(raw)
                    } else {
                        console.warn("[RWall] Blocked untrusted or invalid custom widget path:", raw)
                    }
                }
            }
            return out
        } catch (e) {
            return []
        }
    }

    function toFileUrl(p) {
        if (!p) return ""
        const local = p.indexOf("file://") === 0 ? p.slice(7) : p
        const encoded = local.replace(/%/g, "%25").replace(/#/g, "%23").replace(/\?/g, "%3F")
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
