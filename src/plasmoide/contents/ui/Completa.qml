// ¿La ventana que estás usando está a pantalla completa?  Se carga aparte por si falta el módulo.
import QtQuick
import org.kde.taskmanager as TaskManager

Item {
    id: c
    property bool activa: false
    function revisar() {
        var si = false
        for (var i = 0; !si && i < rep.count; i++) {
            var it = rep.itemAt(i)
            si = !!it && it.hit
        }
        activa = si
    }
    Repeater {
        id: rep
        model: TaskManager.TasksModel { groupMode: TaskManager.TasksModel.GroupDisabled }
        delegate: Item {
            required property var model
            readonly property bool hit: model.IsActive === true && model.IsFullScreen === true
            onHitChanged: Qt.callLater(c.revisar)
            Component.onDestruction: Qt.callLater(c.revisar)
        }
    }
}
