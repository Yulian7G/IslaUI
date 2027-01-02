// La capa que se queda hasta que el equipo se apaga, se reinicia o cierra la sesión. Nace debajo del menú
// de apagado (que está en la capa más alta) y sube justo antes de que Plasma lo cierre.
import QtQuick
import QtQuick.Window
import org.kde.layershell 1.0 as LayerShell

QtObject {
    id: raiz
    readonly property real t0: Number(Qt.application.arguments[3]) || Date.now()
    property bool arriba: false
    property bool aviso: false
    property var reloj: Timer { interval: Math.max(1, 2600 - (Date.now() - raiz.t0)); running: true; onTriggered: raiz.arriba = true }
    // si una aplicación no deja cerrar, al rato se dice cómo volver
    property var espera: Timer { interval: 15000; running: true; onTriggered: raiz.aviso = true }
    property var capas: Instantiator {
        model: Qt.application.screens
        delegate: Window {
            id: capa
            required property var modelData
            screen: modelData
            width: modelData.width; height: modelData.height
            color: "transparent"
            flags: Qt.FramelessWindowHint
            LayerShell.Window.scope: "islaui-despedida"
            LayerShell.Window.layer: raiz.arriba ? LayerShell.Window.LayerOverlay : LayerShell.Window.LayerTop
            LayerShell.Window.anchors: LayerShell.Window.AnchorTop | LayerShell.Window.AnchorBottom
                                       | LayerShell.Window.AnchorLeft | LayerShell.Window.AnchorRight
            LayerShell.Window.exclusionZone: -1
            // sin teclado: el menú de apagado se cancela solo si pierde el foco
            LayerShell.Window.keyboardInteractivity: LayerShell.Window.KeyboardInteractivityNone
            visible: false
            Component.onCompleted: visible = true

            Adios {
                anchors.fill: parent
                motivo: Qt.application.arguments[2] || "logout"
                t0: raiz.t0
                letra: Qt.application.arguments[4] || Qt.application.font.family
                imagenes: Qt.resolvedUrl("images/")
            }
            Text {
                visible: raiz.aviso
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom; anchors.bottomMargin: 60
                text: Qt.locale().name.indexOf("es") === 0 ? "Si algo impide cerrar, haz clic para volver"
                                                           : "If something is blocking, click to go back"
                color: "#8a87a6"; font.pixelSize: 14
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: raiz.aviso ? Qt.ArrowCursor : Qt.BlankCursor
                onClicked: if (raiz.aviso) Qt.quit()
            }
        }
    }
}
