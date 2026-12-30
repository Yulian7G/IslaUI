// El asistente: ventana sobre todo lo demás, arriba y al centro.
import QtQuick
import "turno.js" as Turno
import QtQuick.Window
import org.kde.kirigami as Kirigami
import org.kde.layershell as LayerShell
import org.kde.plasma.plasma5support as P5Support

Window {
    id: win
    property string scriptDir: ""
    property var host: null                 // el plasmoide: píldora y música
    property bool resume: false             // la música la pausamos nosotros
    property bool hadMedia: false
    property rect pill: Qt.rect(0, 0, 0, 0)
    readonly property bool covering: bubble.covering && visible
    onCoveringChanged: if (host) { host.assistantCovering = covering; if (!covering) host.kickPill() }
    // dónde está la píldora ahora; con la barra escondida, la tarjeta baja desde el borde
    function locate() {
        var r = host ? host.pillSpot : Qt.rect(0, 0, 0, 0)
        var w = r.width > 0 ? r.width : 150, h = r.height > 0 ? r.height : 32
        var x = r.width > 0 ? r.x - Screen.virtualX : (Screen.width - w) / 2
        var y = r.width > 0 && !host.barHidden ? r.y - Screen.virtualY : -h - 4
        pill = Qt.rect(x, y, w, h)
        hadMedia = host !== null && host.mediaActive
    }
    function duck() {
        resumeTimer.stop()
        if (host && host.mStatus === "Playing") { hadMedia = true; resume = true; host.mediaCmd("playerctl pause") }
    }
    function unduck() {
        resumeTimer.stop()
        if (resume && host) host.mediaCmd("playerctl play")
        resume = false
    }
    // la música vuelve cuando la respuesta ya se dijo, salvo que hayas pedido detenerla
    function after(said, text) {
        if (!resume) return
        if (/(^|\s)(pausa|pausar|p[aá]usalo|det[eé]n|para|quita|c[aá]llate)(\s|$)/i.test(said || "")) { resume = false; return }
        resumeTimer.interval = 1800 + Math.min(600, (text || "").length) * 75
        resumeTimer.restart()
    }
    property string asked: ""
    Timer { id: resumeTimer; onTriggered: win.unduck() }
    property bool open: false
    property int turn: 0                    // para ignorar respuestas de una sesión ya cerrada

    transientParent: null
    visible: open || closing.running
    color: "transparent"
    flags: Qt.FramelessWindowHint
    width: Screen.width
    height: Screen.height
    LayerShell.Window.scope: "assistant"
    LayerShell.Window.layer: LayerShell.Window.LayerOverlay
    LayerShell.Window.anchors: LayerShell.Window.AnchorTop | LayerShell.Window.AnchorBottom | LayerShell.Window.AnchorLeft | LayerShell.Window.AnchorRight
    LayerShell.Window.exclusionZone: -1
    LayerShell.Window.keyboardInteractivity: open ? LayerShell.Window.KeyboardInteractivityExclusive : LayerShell.Window.KeyboardInteractivityNone
    function repin() { if (host && host.pinScreen) host.pinScreen(win) }
    Component.onCompleted: repin()
    Connections {
        target: win.host
        function onTargetScreenChanged() { win.repin() }
    }
    Connections {
        target: Qt.application
        function onScreensChanged() { Qt.callLater(win.repin) }
    }

    function q(t) { return "'" + String(t).replace(/'/g, "'\\''") + "'" }
    property int n: 0
    function py(args) { exec.connectSource("python3 " + q(scriptDir + "/gemini.py") + " " + args + " # " + turn + " " + Turno.s("assistant:61")) }

    // con texto, pregunta; sin texto, espera a que escribas
    function show_(text) {
        repin()
        turn++
        if (!open) locate()
        open = true
        bubble.message = ""
        bubble.askai = ""
        bubble.clear()
        requestActivate()
        if (text) ask(text)
        else { bubble.mode = "idle"; focusSoon.restart() }
    }
    function toggle(text) {
        if (text === "@voz") return            // restos de «Oye Isla»: ya no se escucha
        if (open && !text) close()
        else show_(text)
    }
    function close() {
        if (!open) return
        py("hush")
        unduck()
        turn++
        closing.restart()
        open = false
    }
    function ask(text) {
        bubble.mode = "thinking"
        bubble.message = ""
        bubble.askai = ""
        bubble.clear()
        asked = text
        duck()
        py("ask " + Qt.btoa(text))
    }
    Timer { id: closing; interval: 480 }
    // la ventana necesita un instante para existir antes de darle el teclado
    Timer { id: focusSoon; interval: 120; onTriggered: { win.requestActivate(); bubble.focusField() } }

    P5Support.DataSource {
        id: exec
        engine: "executable"
        onNewData: (source, data) => {
            disconnectSource(source)
            var tag = source.substring(source.lastIndexOf("# ") + 2).split(" ")
            if (parseInt(tag[0]) !== win.turn || !win.open) return
            var r
            try { r = JSON.parse(data["stdout"]) } catch (e) { r = { ok: false, error: "El asistente falló. " + (data["stderr"] || "").slice(-200) } }
            if (source.indexOf("gemini.py' setkey") >= 0) {
                bubble.mode = r.ok ? "idle" : "key"; bubble.message = r.ok ? "Clave guardada." : ""; if (r.ok) bubble.mode = "answer"; bubble.focusField()
            } else if (source.indexOf("gemini.py' ask") >= 0) {
                bubble.message = (r.heard ? "«" + r.heard + "»" + "\n\n" : "") + (r.ok ? r.text : r.error)
                bubble.askai = r.askai || ""
                win.after(r.heard || win.asked, r.ok ? r.text : r.error)
                bubble.mode = r.nokey ? "key" : "answer"
                bubble.focusField()
            }
        }
    }
    // el diálogo de la clave queda debajo de esta ventana: se aparta mientras se escribe
    property bool typingKey: false
    P5Support.DataSource {
        id: keyExec
        engine: "executable"
        onNewData: (source, data) => { disconnectSource(source); win.typingKey = false; win.show_("") }
    }

    Item {
        id: root
        anchors.fill: parent
        MouseArea { anchors.fill: parent; onPressed: win.close() }
        AssistantBubble {
            id: bubble
            anchors.fill: parent
            pill: win.pill
            // sus letras son blancas: con tema claro el cristal se queda oscuro
            tint: Kirigami.Theme.backgroundColor.hslLightness < 0.5 ? Kirigami.Theme.backgroundColor : "#2a2a30"
            media: win.hadMedia
            playing: win.host !== null && win.host.mStatus === "Playing"
            progress: win.host !== null && win.host.mLen > 0 ? Math.max(0, Math.min(1, win.host.mPos / win.host.mLen)) : 0
            art: win.host !== null ? win.host.artSource : ""
            onMediaToggle: { win.resume = false; resumeTimer.stop(); if (win.host) win.host.mediaCmd("playerctl play-pause") }
            open: win.open
            glassy: frost.ok
            maxAnswer: win.height * 0.5
            onDismiss: win.close()
            onAskAI: win.ask("pregúntale a la IA: " + bubble.askai)
            onAsk: (text) => win.ask(text)
            onAddKey: (provider) => { win.close(); keyExec.connectSource("python3 " + win.q(win.scriptDir + "/gemini.py") + " setkey " + provider + " # " + Turno.s("assistant:150")) }
            onGetKey: (provider) => { Qt.openUrlExternally(provider === "chatgpt" ? "https://platform.openai.com/api-keys" : "https://aistudio.google.com/apikey"); win.close() }
        }
    }
    Frost { id: frost; target: root; running: win.visible; interval: 16 }
}
