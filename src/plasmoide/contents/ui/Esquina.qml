// Una esquina activa: si el ratón se queda un instante en ella, se dispara su acción.
import QtQuick
import QtQuick.Window
import org.kde.layershell as LayerShell

Window {
    id: win
    property string corner: "tl"        // tl tr bl br
    property string action: "nada"
    property var host: null
    property bool _screenReady: false

    transientParent: null
    visible: _screenReady && action !== "nada"
    color: "transparent"
    flags: Qt.FramelessWindowHint
    width: 3; height: 3
    LayerShell.Window.scope: "esquina"
    LayerShell.Window.layer: LayerShell.Window.LayerOverlay
    LayerShell.Window.anchors: (corner.charAt(0) === "t" ? LayerShell.Window.AnchorTop : LayerShell.Window.AnchorBottom)
                             | (corner.charAt(1) === "l" ? LayerShell.Window.AnchorLeft : LayerShell.Window.AnchorRight)
    LayerShell.Window.exclusionZone: -1
    LayerShell.Window.keyboardInteractivity: LayerShell.Window.KeyboardInteractivityNone
    Component.onCompleted: { if (host && host.pinScreen) host.pinScreen(win); _screenReady = true }

    Item {
        anchors.fill: parent
        // hay que salir de la esquina para que vuelva a dispararse
        HoverHandler { id: hover; onHoveredChanged: if (hovered) dwell.restart(); else dwell.stop() }
        Timer { id: dwell; interval: 220; onTriggered: if (win.host) win.host.cornerAction(win.action) }
    }
}
