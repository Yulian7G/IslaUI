// ¿Hay una ventana maximizada o a pantalla completa tapando este monitor?
import QtQuick
import org.kde.taskmanager as TaskManager

Item {
    id: t
    property rect pantalla
    property bool tapado: false
    function contar() {
        for (var i = 0; i < ventanas.count; ++i) {
            var v = ventanas.objectAt(i)
            if (v && v.tapa) { tapado = true; return }
        }
        tapado = false
    }
    TaskManager.VirtualDesktopInfo { id: escritorios }
    TaskManager.ActivityInfo { id: actividades }
    TaskManager.TasksModel {
        id: modelo
        screenGeometry: t.pantalla
        virtualDesktop: escritorios.currentDesktop
        activity: actividades.currentActivity
        filterByScreen: true
        filterByVirtualDesktop: true
        filterByActivity: true
        groupMode: TaskManager.TasksModel.GroupDisabled
    }
    Instantiator {
        id: ventanas
        model: modelo
        delegate: QtObject {
            required property var model
            readonly property bool tapa: (model.IsMaximized === true || model.IsFullScreen === true) && model.IsMinimized !== true
            onTapaChanged: Qt.callLater(t.contar)
        }
        onObjectAdded: Qt.callLater(t.contar)
        onObjectRemoved: Qt.callLater(t.contar)
    }
}
