import QtQuick
import QtQuick.Window
import org.rwall 1.0

Window {
    id: win
    width: 1280
    height: 720
    visible: true
    title: "RWall GPU Preview — send commands via `rwall img ...`"
    color: "#121216"

    RWallItem {
        id: wallpaper
        anchors.fill: parent
        outputName: Screen.name || "preview"
    }
}
