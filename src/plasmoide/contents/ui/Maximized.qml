// ¿Hay alguna ventana maximizada o a pantalla completa en este escritorio y pantalla?
// Se mete en un Loader por si este módulo falta en alguna instalación.
import QtQuick
import org.kde.taskmanager as TaskManager

Item {
    id: m
    property rect screenRect: Qt.rect(0, 0, 0, 0)
    TaskManager.VirtualDesktopInfo { id: desks }
    TaskManager.ActivityInfo { id: acts }
    TaskManager.TasksModel {
        id: tasks
        groupMode: TaskManager.TasksModel.GroupDisabled
        filterByVirtualDesktop: true
        virtualDesktop: desks.currentDesktop
        filterByActivity: true
        activity: acts.currentActivity
        filterByScreen: m.screenRect.width > 0
        screenGeometry: m.screenRect
    }
    // Se revisa cada ventana cada vez que alguna entra, sale o cambia de estado
    property bool any: false
    function refresh() {
        var found = false
        for (var i = 0; i < rep.count; i++) {
            var it = rep.itemAt(i)
            if (it && it.hit) { found = true; break }
        }
        any = found
    }
    Repeater {
        id: rep
        model: tasks
        delegate: Item {
            required property var model
            readonly property bool hit: model.IsWindow === true
                && model.IsMinimized !== true
                && model.IsSkipTaskbar !== true
                && (model.IsMaximized === true || model.IsFullScreen === true)
            onHitChanged: Qt.callLater(m.refresh)
            Component.onCompleted: Qt.callLater(m.refresh)
            Component.onDestruction: Qt.callLater(m.refresh)
        }
    }
    onCountChanged: Qt.callLater(refresh)
    property int count: rep.count
}
