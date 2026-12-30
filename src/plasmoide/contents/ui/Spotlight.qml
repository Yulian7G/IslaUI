// Faro de IslaUI: ventana sobre todo lo demás, con el motor de búsqueda de KRunner.
import QtQuick
import "turno.js" as Turno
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
    visible: open || cerrar.running
    color: "transparent"
    flags: Qt.FramelessWindowHint
    width: Screen.width
    height: Screen.height
    LayerShell.Window.scope: "spotlight"
    LayerShell.Window.layer: LayerShell.Window.LayerOverlay
    LayerShell.Window.anchors: LayerShell.Window.AnchorTop | LayerShell.Window.AnchorBottom | LayerShell.Window.AnchorLeft | LayerShell.Window.AnchorRight
    LayerShell.Window.exclusionZone: -1
    LayerShell.Window.keyboardInteractivity: open ? LayerShell.Window.KeyboardInteractivityExclusive : LayerShell.Window.KeyboardInteractivityNone
    function repin() { if (pinFn && targetScreen) pinFn(win, targetScreen) }
    Component.onCompleted: repin()
    onTargetScreenChanged: repin()
    Connections {
        target: Qt.application
        function onScreensChanged() { Qt.callLater(win.repin) }
    }

    function q(t) { return "'" + String(t).replace(/'/g, "'\\''") + "'" }
    function toggle() { if (open) close(); else show_() }
    function show_() {
        repin()
        cerrar.stop()
        // desde cerrada del todo se parte igual que una ventana; a medio cerrar, desde donde va
        if (panel.opacity === 0) { panel.scale = 0.88; panel.bajada = 0 }
        open = true
        panel.reset()
        abrir.restart()
        cargarApps()
        requestActivate()
    }
    function cargarApps() { apps.connectSource("python3 " + q(scriptDir + "/apps.py") + " # " + Turno.s("spotlight:31")) }
    // se cargan poco después de arrancar, para que la primera apertura ya salga llena
    Timer { interval: 5000; running: true; onTriggered: win.cargarApps() }
    // lo tecleado en el escritorio llega entero cada vez, hasta que esta ventana toma el teclado
    function query(text) {
        if (!open) show_()
        if (text.length > panel.query.length && text.startsWith(panel.query)) panel.query = text
    }
    function close() { if (open) { abrir.stop(); cerrar.restart(); open = false } }
    // las mismas animaciones que las ventanas: se abre creciendo con un pequeño rebote y se cierra
    // con impulso, encogiéndose y cayendo un poco, sin perder el cristal hasta el final
    ParallelAnimation {
        id: abrir
        NumberAnimation { target: panel; property: "scale"; to: 1; duration: 380; easing.type: Easing.OutBack }
        NumberAnimation { target: panel; property: "bajada"; to: 0; duration: 380; easing.type: Easing.OutQuint }
        NumberAnimation { target: panel; property: "opacity"; to: 1; duration: 380; easing.type: Easing.OutQuint }
    }
    ParallelAnimation {
        id: cerrar
        NumberAnimation { target: panel; property: "scale"; to: 0.72; duration: 320; easing.type: Easing.InBack }
        NumberAnimation { target: panel; property: "bajada"; to: 28; duration: 320; easing.type: Easing.InCubic }
        NumberAnimation { target: panel; property: "opacity"; to: 0; duration: 320; easing.type: Easing.InExpo }
    }
    // la lista de apps solo se rehace si cambió: rehacerla en cada apertura trababa la animación
    property string listaApps: ""

    P5Support.DataSource {
        id: apps
        engine: "executable"
        onNewData: (source, data) => {
            disconnectSource(source)
            if (data["stdout"] === win.listaApps) return
            try { panel.groups = JSON.parse(data["stdout"]); win.listaApps = data["stdout"] } catch (e) { }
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
        queryString: win.visible && !panel.clipMode && panel.timerSecs === 0 ? panel.query : ""
        limit: 12
    }

    Item {
        id: root
        anchors.fill: parent
        MouseArea { anchors.fill: parent; onPressed: win.close() }
        SpotlightPanel {
            id: panel
            width: Math.min(660, win.width - 40)
            height: Math.min(640, win.height - Math.round(win.height * 0.14) - 30)
            x: Math.round((win.width - width) / 2)
            property real bajada: 0
            y: Math.round(win.height * 0.14 + bajada)
            glassy: frost.ok
            results: found
            opacity: 0
            onDismiss: win.close()
            onWantClips: clips.connectSource("busctl --user --json=short call org.kde.klipper /klipper org.kde.klipper.klipper getClipboardHistoryMenu # " + Turno.s("spotlight:86"))
            // queda copiado: se pega con Ctrl+V
            onPaste: (text) => { exec.connectSource("busctl --user -- call org.kde.klipper /klipper org.kde.klipper.klipper setClipboardContents s " + win.q(text) + " # " + Turno.s("spotlight:88")); win.close() }
            onAssistant: (text) => { win.close(); exec.connectSource("busctl --user call org.kde.krunner /org/islaui org.islaui.Spotlight Assistant s " + win.q(text) + " # " + Turno.s("spotlight:89")) }
            onLaunch: (path) => { exec.connectSource("python3 " + win.q(win.scriptDir + "/apps.py") + " run " + win.q(path) + " # " + Turno.s("spotlight:90")); win.close() }
            onRun: (row) => { if (found.run(found.index(row, 0))) win.close() }
            LiquidRim { radius: panel.radius }
        }
    }
    // mientras se mueve, el cristal se pide dentro del mismo fotograma para que no vaya detrás
    Frost { id: frost; target: root; running: win.visible; interval: 16; eager: abrir.running || cerrar.running }
}
