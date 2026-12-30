// Editor de capturas y fotos: lápiz, resaltador, flechas, figuras, texto, pixelar y recortar.
import QtQuick
import "turno.js" as Turno
import QtQuick.Window
import QtQuick.Shapes
import org.kde.layershell as LayerShell
import org.kde.plasma.plasma5support as P5Support

Window {
    id: ed
    property var host: null
    property url src: ""
    property bool open: false
    property string tool: "pen"
    property color ink: "#ff453a"
    property int weight: 1                  // 0 fino, 1 medio, 2 grueso
    property var shapes: []
    property var undone: []
    property var draft: null                // trazo en curso
    property rect crop: Qt.rect(0, 0, 0, 0)  // en píxeles de la imagen
    property rect sel: Qt.rect(0, 0, 0, 0)   // recorte que se está marcando
    property string toast: ""
    property int n: 0
    signal saved()

    readonly property real iw: photo.implicitWidth
    readonly property real ih: photo.implicitHeight
    readonly property real unit: Math.max(1, Math.max(iw, ih) / 1200)   // grosor proporcional a la imagen
    readonly property var widths: [3, 6, 12]

    transientParent: null
    visible: open || reveal > 0.005
    color: "transparent"
    flags: Qt.FramelessWindowHint
    width: Screen.width; height: Screen.height
    LayerShell.Window.scope: "isla-editor"
    LayerShell.Window.layer: LayerShell.Window.LayerOverlay
    LayerShell.Window.anchors: LayerShell.Window.AnchorTop | LayerShell.Window.AnchorBottom | LayerShell.Window.AnchorLeft | LayerShell.Window.AnchorRight
    LayerShell.Window.exclusionZone: -1
    LayerShell.Window.keyboardInteractivity: open ? LayerShell.Window.KeyboardInteractivityExclusive : LayerShell.Window.KeyboardInteractivityNone
    function repin() { if (host && host.pinScreen) host.pinScreen(ed) }
    Component.onCompleted: repin()
    Connections {
        target: ed.host
        function onTargetScreenChanged() { ed.repin() }
    }
    Connections {
        target: Qt.application
        function onScreensChanged() { Qt.callLater(ed.repin) }
    }

    property real reveal: open ? 1 : 0
    Behavior on reveal { NumberAnimation { duration: ed.open ? 480 : 260; easing.type: Easing.BezierSpline; easing.bezierCurve: ed.open ? [0.04, 0, 0.08, 0.137, 0.12, 0.274, 0.173, 0.456, 0.227, 0.639, 0.28, 0.759, 0.347, 0.909, 0.413, 0.974, 0.48, 1.002, 0.56, 1.037, 0.64, 1.026, 0.72, 1.019, 0.813, 1.012, 0.907, 1, 1, 1] : [0.32, 0, 0.67, 0, 1, 1] } }

    function q(t) { return "'" + String(t).replace(/'/g, "'\\''") + "'" }
    function run(c) { exec.connectSource(c + " # " + Turno.s("editor:45")) }
    function path() { return decodeURIComponent(String(src).replace("file://", "")) }
    function edit(url) {
        repin()
        shapes = []; undone = []; draft = null; tool = "pen"; sel = Qt.rect(0, 0, 0, 0); toast = ""
        crop = Qt.rect(0, 0, 0, 0)
        src = ""; src = url
        open = true
        requestActivate()
        keys.forceActiveFocus()
    }
    function close() { commitText(); open = false }
    function push(s) { shapes = shapes.concat([s]); undone = [] }
    function undo() { if (!shapes.length) return; var a = shapes.slice(); var s = a.pop(); if (s.t === "crop") crop = s.before; undone = undone.concat([s]); shapes = a }
    function redo() { if (!undone.length) return; var a = undone.slice(); var s = a.pop(); if (s.t === "crop") crop = s.after; shapes = shapes.concat([s]); undone = a }
    function commitText() {
        if (writer.visible && writer.text.trim() !== "")
            push({ t: "text", x: writer.x, y: writer.y, text: writer.text, c: String(writer.color), px: writer.font.pixelSize })
        writer.visible = false; writer.text = ""
    }
    function applyCrop() {
        var r = Qt.rect(Math.round(sel.x), Math.round(sel.y), Math.round(sel.width), Math.round(sel.height))
        if (r.width < 16 || r.height < 16) return
        push({ t: "crop", before: crop, after: r })
        crop = r; sel = Qt.rect(0, 0, 0, 0); tool = "pen"
    }
    // dibuja el resultado a tamaño real y lo guarda; then(ruta)
    function render(file, then) {
        commitText()
        if (tool === "crop") { tool = "pen"; sel = Qt.rect(0, 0, 0, 0) }     // que salga con el recorte aplicado
        var w = view.cw, h = view.ch
        view.grabToImage(function (r) {
            if (r.saveToFile(file)) then(file)
            else toast = "No se pudo guardar"
        }, Qt.size(Math.round(w), Math.round(h)))
    }
    function target() {
        var p = path(), dot = p.lastIndexOf("."), base = dot > 0 ? p.slice(0, dot) : p
        return base.replace(/ \(editada\)$/, "") + " (editada).png"
    }
    function save() { render(target(), function () { saved(); close() }) }
    function copy() {
        render("/tmp/isla-copiar.png", function (f) {
            run("sh -c 'command -v wl-copy >/dev/null || { echo falta; exit; }; wl-copy --type image/png < \"$1\" && echo ok' isla " + q(f))
        })
    }
    function send() { render(target(), function (f) { saved(); close(); if (host) host.sendToPhone(["file://" + f.split("/").map(encodeURIComponent).join("/")]) }) }

    P5Support.DataSource {
        id: exec
        engine: "executable"
        onNewData: (source, data) => {
            disconnectSource(source)
            if (source.indexOf("wl-copy") >= 0) { ed.toast = (data["stdout"] || "").indexOf("ok") >= 0 ? "Copiado" : "Instala wl-clipboard para copiar"; hideToast.restart() }
        }
    }
    Timer { id: hideToast; interval: 1600; onTriggered: ed.toast = "" }

    component Trazo: Item {
        id: trazo
        property var d: ({ t: "" })
        width: paper.width; height: paper.height
        // pixelar: una copia de baja resolución de esa zona
        ShaderEffectSource {
            visible: trazo.d.t === "pixel"
            x: trazo.d.t === "pixel" ? Math.min(trazo.d.x0, trazo.d.x1) : 0
            y: trazo.d.t === "pixel" ? Math.min(trazo.d.y0, trazo.d.y1) : 0
            width: trazo.d.t === "pixel" ? Math.abs(trazo.d.x1 - trazo.d.x0) : 0
            height: trazo.d.t === "pixel" ? Math.abs(trazo.d.y1 - trazo.d.y0) : 0
            sourceItem: trazo.d.t === "pixel" ? photo : null
            sourceRect: Qt.rect(x, y, width, height)
            textureSize: Qt.size(Math.max(1, width / (22 * ed.unit)), Math.max(1, height / (22 * ed.unit)))
            smooth: false
        }
        Text {
            visible: trazo.d.t === "text"
            x: trazo.d.x || 0; y: trazo.d.y || 0
            text: trazo.d.text || ""; textFormat: Text.PlainText
            color: trazo.d.c || "white"; font.pixelSize: trazo.d.px || 24; font.weight: Font.Bold
            style: Text.Outline; styleColor: "#66000000"
        }
        Shape {
            visible: trazo.d.t !== "pixel" && trazo.d.t !== "text" && trazo.d.t !== "crop" && trazo.d.t !== ""
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: trazo.d.t === "marker" ? Qt.alpha(trazo.d.c, 0.4) : (trazo.d.c || "transparent")
                strokeWidth: trazo.d.w || 1
                fillColor: "transparent"
                capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin
                PathSvg { path: ed.svg(trazo.d) }
            }
        }
    }

    component Barra: Rectangle {
        property bool isGlass: true
        radius: height / 2
        color: "#661c1c22"
        border.width: 1; border.color: "#30ffffff"
        LiquidRim { radius: parent.radius }
        MouseArea { anchors.fill: parent; z: -1 }
    }
    component Tecla: Rectangle {
        property string texto: ""
        property string icono: ""
        property bool activo: false
        signal pulsado()
        width: icono !== "" ? 38 : Math.max(38, et.implicitWidth + 26); height: 38; radius: 19
        color: activo ? "#0a84ff" : (tm.containsMouse ? "#33ffffff" : "#00ffffff")
        Behavior on color { ColorAnimation { duration: 150 } }
        scale: tm.pressed ? 0.86 : (tm.containsMouse ? 1.08 : 1)
        Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.04, 0, 0.08, 0.222, 0.12, 0.422, 0.173, 0.688, 0.227, 0.909, 0.28, 1.006, 0.347, 1.128, 0.413, 1.1, 0.48, 1.07, 0.56, 1.034, 0.64, 1, 0.72, 0.993, 0.813, 0.986, 0.907, 1, 1, 1] } }
        Text { id: et; visible: parent.icono === ""; anchors.centerIn: parent; text: parent.texto; color: "white"; font.pixelSize: 13; font.weight: Font.DemiBold }
        Canvas {
            visible: parent.icono !== ""
            anchors.centerIn: parent; width: 22; height: 22
            readonly property string k: parent.icono
            onPaint: {
                var c = getContext("2d"); c.reset(); c.scale(width / 24, height / 24)
                c.strokeStyle = "white"; c.fillStyle = "white"; c.lineWidth = 2; c.lineCap = "round"; c.lineJoin = "round"
                function line(a) { c.beginPath(); c.moveTo(a[0], a[1]); for (var i = 2; i < a.length; i += 2) c.lineTo(a[i], a[i + 1]); c.stroke() }
                if (k === "pen") line([4, 20, 5, 15, 16, 4, 20, 8, 9, 19, 4, 20])
                else if (k === "marker") { line([8, 14, 16, 4, 20, 8, 12, 17, 8, 14, 6, 18, 10, 18, 12, 17]); c.lineWidth = 3; line([4, 22, 20, 22]) }
                else if (k === "line") line([5, 19, 19, 5])
                else if (k === "arrow") { line([5, 19, 19, 5]); line([10, 5, 19, 5, 19, 14]) }
                else if (k === "rect") c.strokeRect(4, 6, 16, 12)
                else if (k === "oval") { c.beginPath(); c.arc(12, 12, 8, 0, 2 * Math.PI); c.stroke() }
                else if (k === "text") { line([5, 7, 5, 4, 19, 4, 19, 7]); line([12, 4, 12, 20]); line([9, 20, 15, 20]) }
                else if (k === "pixel") { for (var y = 0; y < 3; y++) for (var x = 0; x < 3; x++) if ((x + y) % 2 === 0) c.fillRect(4 + x * 5.5, 4 + y * 5.5, 5, 5) }
                else if (k === "crop") { line([7, 2, 7, 17, 22, 17]); line([2, 7, 17, 7, 17, 22]) }
                else if (k === "undo") { line([8, 5, 4, 9, 8, 13]); c.beginPath(); c.moveTo(4, 9); c.lineTo(14, 9); c.arc(14, 14.5, 5.5, -Math.PI / 2, Math.PI / 2); c.lineTo(10, 20); c.stroke() }
                else if (k === "redo") { line([16, 5, 20, 9, 16, 13]); c.beginPath(); c.moveTo(20, 9); c.lineTo(10, 9); c.arc(10, 14.5, 5.5, -Math.PI / 2, Math.PI / 2, true); c.lineTo(14, 20); c.stroke() }
            }
        }
        MouseArea { id: tm; anchors.fill: parent; hoverEnabled: true; onClicked: parent.pulsado() }
    }

    // el escritorio desenfocado detrás
    Rectangle {
        id: back
        property bool isGlass: true
        property real radius: 0
        anchors.fill: parent
        color: "#000000"
        opacity: (frost.ok ? 0.55 : 0.88) * Math.min(1, ed.reveal)
        MouseArea { anchors.fill: parent }
    }

    Item {
        id: keys
        focus: true
        Keys.onPressed: (e) => {
            if (e.key === Qt.Key_Escape) ed.close()
            else if (e.matches(StandardKey.Undo)) ed.undo()
            else if (e.matches(StandardKey.Redo)) ed.redo()
            else if (e.matches(StandardKey.Save)) ed.save()
            else if (e.matches(StandardKey.Copy)) ed.copy()
            else if (e.key === Qt.Key_Return && ed.tool === "crop") ed.applyCrop()
        }
    }

    // ---------- la imagen ----------
    Item {
        id: stage
        x: 40; y: 90; width: parent.width - 80; height: parent.height - 200
        opacity: Math.min(1, ed.reveal)
        scale: 0.85 + 0.15 * ed.reveal
        Item {
            id: view
            readonly property bool cropping: ed.tool === "crop"
            readonly property real cx: cropping || ed.crop.width === 0 ? 0 : ed.crop.x
            readonly property real cy: cropping || ed.crop.width === 0 ? 0 : ed.crop.y
            readonly property real cw: cropping || ed.crop.width === 0 ? Math.max(1, ed.iw) : ed.crop.width
            readonly property real ch: cropping || ed.crop.width === 0 ? Math.max(1, ed.ih) : ed.crop.height
            readonly property real fit: Math.min(1, stage.width / cw, stage.height / ch)
            width: cw; height: ch
            x: (stage.width - cw) / 2; y: (stage.height - ch) / 2
            scale: fit
            clip: true

            Item {
                id: paper
                x: -view.cx; y: -view.cy
                width: ed.iw; height: ed.ih
                Image { id: photo; source: ed.src; cache: false; asynchronous: true }

                Repeater { model: ed.shapes; delegate: Trazo { required property var modelData; d: modelData } }
                Trazo { visible: ed.draft !== null; d: ed.draft ? ed.draft : ({ t: "" }) }

                TextInput {
                    id: writer
                    visible: false
                    color: ed.ink
                    font.pixelSize: Math.round((18 + ed.weight * 12) * ed.unit); font.weight: Font.Bold
                    cursorVisible: visible
                    onAccepted: { ed.commitText(); keys.forceActiveFocus() }
                    Keys.onEscapePressed: { text = ""; visible = false; keys.forceActiveFocus() }
                }

                MouseArea {
                    anchors.fill: parent
                    enabled: ed.iw > 0
                    cursorShape: ed.tool === "text" ? Qt.IBeamCursor : Qt.CrossCursor
                    property point from
                    onPressed: (m) => {
                        from = Qt.point(m.x, m.y)
                        if (ed.tool === "text") {
                            ed.commitText()
                            writer.x = m.x; writer.y = m.y - writer.font.pixelSize / 2; writer.visible = true; writer.forceActiveFocus()
                            return
                        }
                        ed.commitText(); keys.forceActiveFocus()
                        if (ed.tool === "crop") { ed.sel = Qt.rect(m.x, m.y, 0, 0); return }
                        var w = ed.widths[ed.weight] * ed.unit * (ed.tool === "marker" ? 4 : 1)
                        ed.draft = { t: ed.tool, c: String(ed.ink), w: w, x0: m.x, y0: m.y, x1: m.x, y1: m.y, pts: [m.x, m.y] }
                    }
                    onPositionChanged: (m) => {
                        if (ed.tool === "crop") {
                            var x = Math.max(0, Math.min(ed.iw, m.x)), y = Math.max(0, Math.min(ed.ih, m.y))
                            ed.sel = Qt.rect(Math.min(from.x, x), Math.min(from.y, y), Math.abs(x - from.x), Math.abs(y - from.y))
                        } else if (ed.draft) {
                            var d = Object.assign({}, ed.draft)
                            d.x1 = m.x; d.y1 = m.y
                            if (d.t === "pen" || d.t === "marker") d.pts = d.pts.concat([m.x, m.y])
                            ed.draft = d
                        }
                    }
                    onReleased: {
                        if (!ed.draft) return
                        var d = ed.draft
                        ed.draft = null
                        if (d.t === "pen" || d.t === "marker" || Math.abs(d.x1 - d.x0) + Math.abs(d.y1 - d.y0) > 6) ed.push(d)
                    }
                }

                // marco del recorte
                Rectangle {
                    visible: ed.tool === "crop" && ed.sel.width > 0
                    x: ed.sel.x; y: ed.sel.y; width: ed.sel.width; height: ed.sel.height
                    color: "#220a84ff"; border.color: "white"; border.width: Math.max(1, 2 / view.fit)
                }
            }
        }
    }

    // ---------- barra de arriba ----------
    Barra {
        anchors.left: parent.left; anchors.leftMargin: 24
        y: -70 + 94 * ed.reveal
        width: cancel.width + 8; height: 46
        Tecla { id: cancel; anchors.centerIn: parent; texto: "Cancelar"; onPulsado: ed.close() }
    }
    Barra {
        anchors.horizontalCenter: parent.horizontalCenter
        y: -70 + 94 * ed.reveal
        width: hist.width + 16; height: 46
        Row {
            id: hist
            anchors.centerIn: parent; spacing: 4
            Tecla { icono: "undo"; opacity: ed.shapes.length ? 1 : 0.35; onPulsado: ed.undo() }
            Tecla { icono: "redo"; opacity: ed.undone.length ? 1 : 0.35; onPulsado: ed.redo() }
        }
    }
    Barra {
        anchors.right: parent.right; anchors.rightMargin: 24
        y: -70 + 94 * ed.reveal
        width: acts.width + 8; height: 46
        Row {
            id: acts
            anchors.centerIn: parent; spacing: 4
            Tecla { texto: "Copiar"; onPulsado: ed.copy() }
            Tecla { texto: "IslaDrop"; onPulsado: ed.send() }
            Tecla { texto: "Guardar"; activo: true; onPulsado: ed.save() }
        }
    }

    // ---------- barra de herramientas ----------
    Barra {
        anchors.horizontalCenter: parent.horizontalCenter
        y: ed.height - 82 * ed.reveal
        width: tools.width + 24; height: 58
        Row {
            id: tools
            anchors.centerIn: parent; spacing: 3
            Repeater {
                model: ["pen", "marker", "line", "arrow", "rect", "oval", "text", "pixel", "crop"]
                delegate: Tecla {
                    required property string modelData
                    icono: modelData; activo: ed.tool === modelData
                    onPulsado: { ed.commitText(); ed.tool = modelData; ed.sel = Qt.rect(0, 0, 0, 0) }
                }
            }
            Rectangle { width: 1; height: 26; anchors.verticalCenter: parent.verticalCenter; color: "#40ffffff" }
            Repeater {
                model: ["#ff453a", "#ff9f0a", "#ffd60a", "#30d158", "#0a84ff", "#bf5af2", "#ffffff", "#111114"]
                delegate: Item {
                    required property string modelData
                    width: 28; height: 38
                    Rectangle {
                        anchors.centerIn: parent
                        width: Qt.colorEqual(ed.ink, parent.modelData) ? 24 : 18; height: width; radius: width / 2
                        Behavior on width { NumberAnimation { duration: 220; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.04, 0, 0.08, 0.137, 0.12, 0.274, 0.173, 0.456, 0.227, 0.639, 0.28, 0.759, 0.347, 0.909, 0.413, 0.974, 0.48, 1.002, 0.56, 1.037, 0.64, 1.026, 0.72, 1.019, 0.813, 1.012, 0.907, 1, 1, 1] } }
                        color: parent.modelData
                        border.width: Qt.colorEqual(ed.ink, parent.modelData) ? 3 : 1; border.color: "#ccffffff"
                    }
                    MouseArea { anchors.fill: parent; onClicked: { ed.ink = parent.modelData; writer.color = ed.ink } }
                }
            }
            Rectangle { width: 1; height: 26; anchors.verticalCenter: parent.verticalCenter; color: "#40ffffff" }
            Repeater {
                model: 3
                delegate: Rectangle {
                    required property int index
                    width: 30; height: 38; radius: 15; color: ed.weight === index ? "#33ffffff" : "transparent"
                    Rectangle { anchors.centerIn: parent; width: 5 + parent.index * 5; height: width; radius: width / 2; color: "white" }
                    MouseArea { anchors.fill: parent; onClicked: ed.weight = parent.index }
                }
            }
        }
    }
    Barra {
        visible: ed.tool === "crop" && ed.sel.width > 0
        anchors.horizontalCenter: parent.horizontalCenter
        y: ed.height - 144
        width: ok.width + 8; height: 46
        Tecla { id: ok; anchors.centerIn: parent; texto: "Recortar"; activo: true; onPulsado: ed.applyCrop() }
    }
    Barra {
        visible: ed.toast !== ""
        anchors.horizontalCenter: parent.horizontalCenter; y: 80
        width: msg.implicitWidth + 36; height: 36
        Text { id: msg; anchors.centerIn: parent; text: ed.toast; color: "white"; font.pixelSize: 13 }
    }

    function svg(d) {
        if (!d || d.t === "pixel" || d.t === "text" || d.t === "crop") return ""
        if (d.t === "pen" || d.t === "marker") {
            var p = d.pts, out = "M " + p[0] + " " + p[1]
            for (var i = 2; i < p.length; i += 2) out += " L " + p[i] + " " + p[i + 1]
            return p.length < 4 ? out + " l 0.1 0" : out
        }
        var x0 = d.x0, y0 = d.y0, x1 = d.x1, y1 = d.y1
        if (d.t === "rect") return "M " + x0 + " " + y0 + " L " + x1 + " " + y0 + " L " + x1 + " " + y1 + " L " + x0 + " " + y1 + " Z"
        if (d.t === "oval") {
            var cx = (x0 + x1) / 2, cy = (y0 + y1) / 2, rx = Math.abs(x1 - x0) / 2, ry = Math.abs(y1 - y0) / 2
            return "M " + (cx - rx) + " " + cy + " A " + rx + " " + ry + " 0 1 0 " + (cx + rx) + " " + cy + " A " + rx + " " + ry + " 0 1 0 " + (cx - rx) + " " + cy
        }
        var line = "M " + x0 + " " + y0 + " L " + x1 + " " + y1
        if (d.t !== "arrow") return line
        var a = Math.atan2(y1 - y0, x1 - x0), h = d.w * 4
        return line + " M " + (x1 - h * Math.cos(a - 0.5)) + " " + (y1 - h * Math.sin(a - 0.5)) + " L " + x1 + " " + y1
               + " L " + (x1 - h * Math.cos(a + 0.5)) + " " + (y1 - h * Math.sin(a + 0.5))
    }
    Frost { id: frost; target: ed.contentItem; running: ed.visible; interval: 33 }
}
