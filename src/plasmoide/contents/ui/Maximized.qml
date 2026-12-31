// ¿Hay alguna ventana maximizada/pantalla completa o invadiendo la zona de esquive (dodgeRect)?
// Se mete en un Loader por si este módulo falta en alguna instalación.
import QtQuick
import QtQml.Models
import org.kde.taskmanager as TaskManager

Item {
    id: m
    property rect screenRect: Qt.rect(0, 0, 0, 0)
    property rect dodgeRect: Qt.rect(0, 0, 0, 0)
    readonly property bool hasDodge: dodgeRect.width > 0 && dodgeRect.height > 0
    property bool any: false

    TaskManager.VirtualDesktopInfo { id: vd }
    TaskManager.ActivityInfo { id: ai }
    TaskManager.TasksModel {
        id: tasks
        groupMode: TaskManager.TasksModel.GroupDisabled
        virtualDesktop: vd.currentDesktop
        activity: ai.currentActivity
        filterByVirtualDesktop: true
        filterByActivity: true
        filterByScreen: m.screenRect.width > 0
        screenGeometry: m.screenRect
    }
    Loader {
        id: dodgeLoader
        active: m.hasDodge
        onLoaded: Qt.callLater(m.recount)
        onItemChanged: Qt.callLater(m.recount)
        sourceComponent: TaskManager.TasksModel {
            groupMode: TaskManager.TasksModel.GroupDisabled
            virtualDesktop: vd.currentDesktop
            activity: ai.currentActivity
            filterByVirtualDesktop: true
            filterByActivity: true
            filterByScreen: m.screenRect.width > 0
            screenGeometry: m.screenRect
            filterByRegion: TaskManager.RegionFilterMode.Intersect
            filterHidden: true
            filterMinimized: true
            regionGeometry: m.dodgeRect
            onCountChanged: Qt.callLater(m.recount)
        }
    }
    function recount() {
        if (m.hasDodge && dodgeLoader.item !== null && dodgeLoader.item.count > 0) { any = true; return }
        for (var i = 0; i < inst.count; i++) {
            var o = inst.objectAt(i)
            if (o && o.full) { any = true; return }
        }
        any = false
    }
    Instantiator {
        id: inst
        model: tasks
        delegate: QtObject {
            required property var model
            readonly property bool full: (model.IsMaximized === true || model.IsFullScreen === true) && model.IsMinimized !== true
            onFullChanged: Qt.callLater(m.recount)
        }
        onObjectAdded: Qt.callLater(m.recount)
        onObjectRemoved: Qt.callLater(m.recount)
    }
    onHasDodgeChanged: Qt.callLater(recount)
}
