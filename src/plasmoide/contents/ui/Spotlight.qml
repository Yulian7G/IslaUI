// Faro de IslaUI: ventana sobre todo lo demás, con el motor de búsqueda de KRunner.
import QtQuick
import QtQuick.Window
import org.kde.kirigami as Kirigami
import org.kde.layershell as LayerShell
import org.kde.milou as Milou
import org.kde.plasma.plasma5support as P5Support

Window {
    id: win
    property string scriptDir: ""
    property var targetScreen: null
    property var pinFn: null
    property bool open: false

    transientParent: null
    visible: open || closing.running
    color: "transparent"
    flags: Qt.FramelessWindowHint
    width: Screen.width
    height: Screen.height
    LayerShell.Window.scope: "spotlight"
    LayerShell.Window.layer: LayerShell.Window.LayerOverlay
    LayerShell.Window.anchors: LayerShell.Window.AnchorTop | LayerShell.Window.AnchorBottom | LayerShell.Window.AnchorLeft | LayerShell.Window.AnchorRight
    LayerShell.Window.exclusionZone: -1
    LayerShell.Window.keyboardInteractivity: open ? LayerShell.Window.KeyboardInteractivityExclusive : LayerShell.Window.KeyboardInteractivityNone
    Component.onCompleted: if (pinFn) pinFn(win, targetScreen)

    function q(t) { return "'" + String(t).replace(/'/g, "'\\''") + "'" }
    function toggle() { if (open) close(); else show_() }
    function show_() {
        open = true
        panel.reset()
        apps.connectSource("python3 " + q(scriptDir + "/apps.py") + " # " + Date.now())
        requestActivate()
    }
    // lo tecleado en el escritorio llega entero cada vez, hasta que esta ventana toma el teclado
    function query(text) {
        if (!open) show_()
        if (text.length > panel.query.length && text.startsWith(panel.query)) panel.query = text
    }
    function close() { if (open) { closing.restart(); open = false } }
    Timer { id: closing; interval: 160 }

    P5Support.DataSource {
        id: apps
        engine: "executable"
        onNewData: (source, data) => {
            disconnectSource(source)
            try { panel.groups = JSON.parse(data["stdout"]) } catch (e) { }
        }
    }
    P5Support.DataSource {
        id: exec
        engine: "executable"
        onNewData: (source, data) => disconnectSource(source)
    }
    P5Support.DataSource {
        id: clips
        engine: "executable"
        onNewData: (source, data) => {
            disconnectSource(source)
            try { panel.clips = JSON.parse(data["stdout"]).data[0] } catch (e) { panel.clips = [] }
        }
    }
    Milou.ResultsModel {
        id: found
        queryString: win.open && !panel.clipMode && panel.timerSecs === 0 ? panel.query : ""
        limit: 12
    }

    Item {
        id: root
        anchors.fill: parent
        MouseArea { anchors.fill: parent; onPressed: win.close() }
        SpotlightPanel {
            id: panel
            width: Math.min(660, win.width - 40)
            height: Math.min(640, win.height - y - 30)
            x: Math.round((win.width - width) / 2)
            y: Math.round(win.height * 0.14)
            glassy: frost.ok
            results: found
            opacity: win.open ? 1 : 0
            scale: win.open ? 1 : 0.94
            Behavior on opacity { NumberAnimation { duration: 140 } }
            Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack } }
            onDismiss: win.close()
            onWantClips: clips.connectSource("busctl --user --json=short call org.kde.klipper /klipper org.kde.klipper.klipper getClipboardHistoryMenu # " + Date.now())
            // queda copiado: se pega con Ctrl+V
            onPaste: (text) => { exec.connectSource("busctl --user -- call org.kde.klipper /klipper org.kde.klipper.klipper setClipboardContents s " + win.q(text) + " # " + Date.now()); win.close() }
            onAssistant: (text) => { win.close(); exec.connectSource("busctl --user call org.kde.krunner /org/islaui org.islaui.Spotlight Assistant s " + win.q(text) + " # " + Date.now()) }
            onLaunch: (path) => { exec.connectSource("python3 " + win.q(win.scriptDir + "/apps.py") + " run " + win.q(path) + " # " + Date.now()); win.close() }
            onRun: (row) => { if (found.run(found.index(row, 0))) win.close() }
            LiquidRim { radius: panel.radius }
        }
    }
    Frost { id: frost; target: root; running: win.visible; interval: 16 }
}
