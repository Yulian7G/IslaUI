// Una capa a pantalla completa en cada monitor, por encima del escritorio mientras Plasma carga
import QtQuick
import QtQuick.Window
import org.kde.layershell 1.0 as LayerShell

QtObject {
    property bool calma: false      // lo pone el programa cuando la sesión ya cargó
    id: raiz
    property var capas: Instantiator {
        model: Qt.application.screens
        delegate: Window {
            id: capa
            required property var modelData
            screen: modelData
            width: modelData.width; height: modelData.height
            color: "transparent"
            flags: Qt.FramelessWindowHint
            LayerShell.Window.scope: "islaui-arranque"
            LayerShell.Window.layer: LayerShell.Window.LayerOverlay
            LayerShell.Window.anchors: LayerShell.Window.AnchorTop | LayerShell.Window.AnchorBottom
                                       | LayerShell.Window.AnchorLeft | LayerShell.Window.AnchorRight
            LayerShell.Window.exclusionZone: -1
            LayerShell.Window.keyboardInteractivity: LayerShell.Window.KeyboardInteractivityNone
            visible: false
            Component.onCompleted: visible = true
            Escena {
                anchors.fill: parent
                lista: raiz.calma
                onTerminada: Qt.quit()
            }
            MouseArea { anchors.fill: parent; onClicked: Qt.quit() }   // un clic la salta
        }
    }
}
