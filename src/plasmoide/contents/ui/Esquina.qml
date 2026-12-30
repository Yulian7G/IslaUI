// Una esquina activa: si el ratón se queda un instante en ella, se dispara su acción.
import QtQuick
import QtQuick.Window
import org.kde.layershell as LayerShell

Window {
    id: win
    property string corner: "tl"        // tl tr bl br
    property string action: "nada"
    property var host: null
    property bool _remapping: false
    property bool _sawPlaceholder: false

    transientParent: null
    visible: false
    function syncVisible() {
        var want = action !== "nada" && !_remapping && host && host.targetScreen !== null
        if (win.visible !== want) win.visible = want
    }
    onActionChanged: syncVisible()
    function repinCorner() {
        if (!host || !host.targetScreen || !host.pinScreen) return
        var need = _sawPlaceholder || (host.needsRemap && host.needsRemap(win))
        _sawPlaceholder = false
        if (!need) { host.pinScreen(win); syncVisible(); return }
        _remapping = true
        syncVisible()
        host.pinScreen(win)
        remapBackT.restart()
    }
    Timer { id: remapBackT; interval: 60; onTriggered: { win._remapping = false; win.syncVisible() } }
    Timer { id: repinT; interval: 180; onTriggered: win.repinCorner() }
    Connections {
        target: win.host
        function onTargetScreenChanged() {
            if (!win.host || !win.host.targetScreen) win._sawPlaceholder = true
            repinT.restart()
        }
    }
    Connections {
        target: Qt.application
        function onScreensChanged() {
            if (!win.host || !win.host.targetScreen) win._sawPlaceholder = true
            repinT.restart()
        }
    }
    color: "transparent"
    flags: Qt.FramelessWindowHint
    width: 3; height: 3
    LayerShell.Window.scope: "esquina"
    LayerShell.Window.layer: LayerShell.Window.LayerOverlay
    LayerShell.Window.anchors: (corner.charAt(0) === "t" ? LayerShell.Window.AnchorTop : LayerShell.Window.AnchorBottom)
                             | (corner.charAt(1) === "l" ? LayerShell.Window.AnchorLeft : LayerShell.Window.AnchorRight)
    LayerShell.Window.exclusionZone: -1
    LayerShell.Window.keyboardInteractivity: LayerShell.Window.KeyboardInteractivityNone
    Component.onCompleted: { if (host && host.pinScreen) host.pinScreen(win); syncVisible() }

    Item {
        anchors.fill: parent
        // hay que salir de la esquina para que vuelva a dispararse
        HoverHandler { id: hover; onHoveredChanged: if (hovered) dwell.restart(); else dwell.stop() }
        Timer { id: dwell; interval: 220; onTriggered: if (win.host) win.host.cornerAction(win.action) }
    }
}
