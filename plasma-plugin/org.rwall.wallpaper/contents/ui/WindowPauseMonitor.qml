import QtQuick
import QtQuick.Window
import org.kde.taskmanager as TaskManager

Item {
    id: monitor

    property var engineView: null
    property bool pauseOnFullscreen: true
    property bool pauseOnMaximized: false

    TaskManager.VirtualDesktopInfo {
        id: virtualDesktopInfo
    }

    TaskManager.ActivityInfo {
        id: activityInfo
    }

    TaskManager.TasksModel {
        id: tasksModel
        sortMode: TaskManager.TasksModel.SortDisabled
        groupMode: TaskManager.TasksModel.GroupDisabled
        filterByVirtualDesktop: true
        filterByActivity: true
        filterByScreen: true
        filterMinimized: true
        virtualDesktop: virtualDesktopInfo.currentDesktop
        activity: activityInfo.currentActivity
        screenGeometry: Qt.rect(Screen.virtualX, Screen.virtualY, Screen.width, Screen.height)

        onCountChanged: debounceTimer.restart()
        onDataChanged: debounceTimer.restart()
        onRowsInserted: debounceTimer.restart()
        onRowsRemoved: debounceTimer.restart()
    }

    Timer {
        id: debounceTimer
        interval: 80
        repeat: false
        onTriggered: monitor.updatePauseState()
    }

    function updatePauseState() {
        if (!monitor.engineView) {
            return
        }
        let hasFullscreen = false
        let hasMaximized = false

        if (monitor.pauseOnFullscreen || monitor.pauseOnMaximized) {
            const count = tasksModel.count
            for (let i = 0; i < count; ++i) {
                const idx = tasksModel.index(i, 0)
                if (tasksModel.data(idx, TaskManager.AbstractTasksModel.IsMinimized)) {
                    continue
                }
                if (tasksModel.data(idx, TaskManager.AbstractTasksModel.IsFullScreen)) {
                    hasFullscreen = true
                }
                if (tasksModel.data(idx, TaskManager.AbstractTasksModel.IsMaximized)) {
                    hasMaximized = true
                }
            }
        }

        monitor.engineView.setPaused(
            monitor.pauseOnFullscreen && hasFullscreen,
            "fullscreen:" + monitor.engineView.outputName
        )
        monitor.engineView.setPaused(
            monitor.pauseOnMaximized && hasMaximized,
            "maximized:" + monitor.engineView.outputName
        )
    }

    onPauseOnFullscreenChanged: updatePauseState()
    onPauseOnMaximizedChanged: updatePauseState()

    Component.onCompleted: debounceTimer.restart()
    Component.onDestruction: {
        if (monitor.engineView) {
            monitor.engineView.setPaused(false, "fullscreen:" + monitor.engineView.outputName)
            monitor.engineView.setPaused(false, "maximized:" + monitor.engineView.outputName)
        }
    }
}
