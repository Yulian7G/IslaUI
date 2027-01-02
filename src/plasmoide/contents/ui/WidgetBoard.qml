// Widgets del escritorio: solo los que tú pongas. «Editar widgets» permite añadirlos, moverlos, cambiarles
// la forma y quitarlos; caen en una rejilla y uno sobre otro hace una pila. Mantener pulsado uno también entra a editar.
import QtQuick
import "turno.js" as Turno
import QtQml
import QtQuick.Window
import org.kde.kirigami as Kirigami
import org.kde.layershell as LayerShell
import org.kde.plasma.plasma5support as P5Support
import "catalog.js" as Cat
import "rejilla.js" as Rej

Item {
    id: board
    property var host: null
    property string scriptDir: ""
    property bool editing: false
    property bool loaded: false
    property int n: 0
    readonly property var names: Cat.kinds
    // todas las variantes, para la galería
    readonly property var choices: {
        var out = []
        Cat.kinds.forEach(function (kd) { Cat.variants[kd[0]].forEach(function (x, i) { out.push({ kind: kd[0], v: i, title: kd[1] + " · " + x[0], w: x[1], h: x[2] }) }) })
        return out
    }
    property var sys: null
    property var extra: null             // la nota y las ciudades, para sus widgets
    property string wall: ""             // tu fondo de pantalla: se ve desenfocado dentro de cada widget
    readonly property bool dark: Kirigami.Theme.backgroundColor.hslLightness < 0.5
    onDarkChanged: readWall()
    function readWall() { exec.connectSource("python3 " + q(scriptDir + "/widgets.py") + " fondo " + (dark ? "oscuro" : "claro") + " # " + Turno.s("widgetboard:29")) }
    // cada pocos segundos solo se mira si cambió la configuración; el fondo se vuelve a leer únicamente entonces
    property string wallStamp: ""
    Timer {
        interval: 6000; repeat: true; triggeredOnStart: true; running: items.count > 0 || board.editing
        onTriggered: exec.connectSource("stat -c %Y \"${XDG_CONFIG_HOME:-$HOME/.config}/plasma-org.kde.plasma.desktop-appletsrc\" # " + Turno.s("widgetboard:sello"))
    }
    property var photoSets: ({})         // origen -> rutas
    property var asked: ({})
    property int chooser: -1             // widget de fotos con el menú abierto
    property int picking: -1
    function needPhotos(src, again) {
        if (asked[src] && !again) return
        asked[src] = true
        exec.connectSource("python3 " + q(scriptDir + "/galeria.py") + " fotos " + q(Qt.btoa(src)) + " # " + Turno.s("widgetboard:38") + " k=" + encodeURIComponent(src))
    }
    function setSrc(i, src) {
        var c = pila(i), at = Math.min(items.get(i).at, c.length - 1)
        c[at].src = src
        items.setProperty(i, "cards", JSON.stringify(c))
        needPhotos(src, true)
        save()
    }
    // el selector de archivos se abre fuera del modo de edición, que taparía el diálogo
    function pick(i, folder) {
        picking = i; chooser = -1; editing = false
        exec.connectSource("kdialog --title 'Fotos del widget' " + (folder ? "--getexistingdirectory \"$(xdg-user-dir PICTURES)\"" : "--multiple --separate-output --getopenfilename \"$(xdg-user-dir PICTURES)\"") + " 2>/dev/null # " + (folder ? "carpeta " : "archivos ") + Turno.s("widgetboard:48"))
    }
    readonly property bool needSys: has("system") || editing
    readonly property bool needExtra: has("note") || has("world") || editing
    Timer { interval: 15000; repeat: true; triggeredOnStart: true; running: board.needExtra; onTriggered: exec.connectSource("python3 " + board.q(board.scriptDir + "/widgets.py") + " extra # " + Turno.s("widgetboard:extra")) }
    property int rev: 0
    function has(kind) { var r = rev; for (var i = 0; i < items.count; i++) if (pila(i).some(function (c) { return c.kind === kind })) return true; return false }
    Timer { interval: 4000; repeat: true; triggeredOnStart: true; running: board.needSys; onTriggered: exec.connectSource("python3 " + board.q(board.scriptDir + "/widgets.py") + " sys # " + Turno.s("widgetboard:53")) }
    onEditingChanged: { chooser = -1; moving = false; tucked = false; if (editing) { asked = ({}); needPhotos(""); readWall(); lift() } }

    property int born: -1
    property point bornFrom
    function q(t) { return "'" + String(t).replace(/'/g, "'\\''") + "'" }
    function edit() { editing = true }
    function pila(i) { return JSON.parse(items.get(i).cards) }
    // la casilla que ocupa: la medida de la tarjeta que se ve
    function box(i) {
        var o = items.get(i), c = pila(i), t = c[Math.min(o.at, c.length - 1)], m = Cat.size(t.kind, t.v)
        return { i: i, x: o.px, y: o.py, w: m[0], h: m[1] }
    }
    function neighbours(skip) {
        var out = []
        for (var i = 0; i < items.count; i++) if (i !== skip) out.push(box(i))
        return out
    }
    // la rejilla, centrada en la pantalla
    readonly property var rej: {
        var cols = Math.max(1, Math.floor((editor.width - 48 + Rej.G) / Rej.PX))
        return { ox: Math.round((editor.width - (cols * Rej.PX - Rej.G)) / 2), oy: 50, w: editor.width, h: editor.height }
    }
    function nueva(cards, x, y, at) { items.append({ cards: JSON.stringify(cards), px: x, py: y, at: at || 0 }) }
    function add(kind, v, from) {
        var m = Cat.size(kind, v), p = Rej.libre(neighbours(-1), rej.ox + Rej.PX, rej.oy, m[0], m[1], rej)
        if (!p) {   // pantalla llena: encima de uno que mida igual
            for (var i = 0; i < items.count; i++) {
                var b = box(i), c = pila(i)
                if (b.w !== m[0] || b.h !== m[1]) continue
                items.setProperty(i, "cards", JSON.stringify(c.concat([{ kind: kind, v: v, src: "" }]))); items.setProperty(i, "at", c.length)
                if (kind === "photo") needPhotos("")
                save(); return
            }
            return
        }
        bornFrom = from || Qt.point(p.x, p.y)
        born = items.count
        nueva([{ kind: kind, v: v, src: "" }], p.x, p.y)
        if (kind === "photo") needPhotos("")
        born = -1
        save()
    }
    function quitar(i) {
        var c = pila(i), at = Math.min(items.get(i).at, c.length - 1)
        c.splice(at, 1)
        if (!c.length) items.remove(i)
        else { items.setProperty(i, "cards", JSON.stringify(c)); items.setProperty(i, "at", 0) }
        save()
    }
    function separar(i) {
        var c = pila(i), at = Math.min(items.get(i).at, c.length - 1), una = c.splice(at, 1)[0]
        items.setProperty(i, "cards", JSON.stringify(c)); items.setProperty(i, "at", 0)
        var m = Cat.size(una.kind, una.v), yo = box(i), p = Rej.libre(neighbours(-1), yo.x, yo.y, m[0], m[1], rej)
        if (!p) { c.splice(at, 0, una); items.setProperty(i, "cards", JSON.stringify(c)); items.setProperty(i, "at", at); return }
        // sale volando de la pila (la misma entrada que al añadir)
        if (puestos.itemAt(i)) puestos.itemAt(i).ceder()
        bornFrom = Qt.point(yo.x, yo.y)
        born = items.count
        nueva([una], p.x, p.y)
        born = -1
        save()
    }
    function cambiarForma(i) {
        var c = pila(i), at = Math.min(items.get(i).at, c.length - 1), o = neighbours(i), b = box(i), p = null, m
        // la siguiente forma que quepa
        for (var n = 0; n < Cat.variants[c[at].kind].length && !p; n++) {
            c[at].v = Cat.nextVariant(c[at].kind, c[at].v, c.length > 1)
            m = Cat.size(c[at].kind, c[at].v)
            p = Rej.libre(o, b.x, b.y, m[0], m[1], rej)
        }
        if (!p) return
        items.setProperty(i, "cards", JSON.stringify(c))
        items.setProperty(i, "px", p.x); items.setProperty(i, "py", p.y)
        save()
    }
    // mientras se arrastra: dónde caería
    property var destino: null
    property point origen               // de dónde salió, por si no hay dónde dejarlo
    function apuntar(i, x, y) {
        var b = box(i), s = Rej.soltar(neighbours(i), { x: x, y: y, w: b.w, h: b.h }, rej)
        if (s.encima && Cat.fit(pila(i), s.encima.w, s.encima.h)) destino = { x: s.encima.x, y: s.encima.y, w: s.encima.w, h: s.encima.h, apila: s.encima.i }
        else destino = s.sitio ? { x: s.sitio.x, y: s.sitio.y, w: b.w, h: b.h, apila: -1 } : { x: origen.x, y: origen.y, w: b.w, h: b.h, apila: -1 }
    }
    // devuelve la casilla donde queda
    function dejar(i) {
        var d = destino
        destino = null
        if (!d) return null
        if (d.apila < 0) {
            items.setProperty(i, "px", d.x); items.setProperty(i, "py", d.y)
        } else {
            var abajo = pila(d.apila), arriba = Cat.fit(pila(i), d.w, d.h)
            items.setProperty(d.apila, "cards", JSON.stringify(abajo.concat(arriba)))
            items.setProperty(d.apila, "at", abajo.length)
            var queda = d.apila > i ? d.apila - 1 : d.apila
            items.remove(i)
            if (puestos.itemAt(queda)) puestos.itemAt(queda).recibir()
        }
        return d
    }
    // cuánto se corre cada widget para no quedar debajo de la columna de IslaStage
    readonly property int stageEdge: host ? host.stageEdge : 0
    property var shifts: []
    onStageEdgeChanged: dodge()
    function dodge() {
        var out = [], list = [], i
        for (i = 0; i < items.count; i++) list.push(box(i))
        list.sort(function (a, c) { return a.x - c.x })
        var placed = []
        list.forEach(function (r) {
            var x = r.x
            if (stageEdge > 0) {
                if (x < stageEdge + 12) x = stageEdge + 12
                placed.forEach(function (p) {
                    if (p.moved && r.y < p.y + p.h && r.y + r.h > p.y && x < p.x + p.w + 12 && x + r.w > p.x) x = p.x + p.w + 12
                })
                x = Math.min(x, Math.max(r.x, editor.width - r.w - 8))
            }
            placed.push({ x: x, y: r.y, w: r.w, h: r.h, moved: x !== r.x })
            out[r.i] = x - r.x
        })
        shifts = out
    }
    readonly property real galleryTop: editor.height - 444
    property var lifts: []
    function hits(x, y, w, h, o) { return x < o.x + o.w + 12 && x + w + 12 > o.x && y < o.y + o.h + 12 && y + h + 12 > o.y }
    function lift() {
        if (tucked) { lifts = []; return }
        var gx = (editor.width - gallery.width) / 2, out = [], fixed = [], under = [], i
        for (i = 0; i < items.count; i++) {
            var r = box(i)
            if (r.y + r.h > galleryTop - 8 && r.x + r.w > gx && r.x < gx + gallery.width) under.push(r)
            else fixed.push(r)
        }
        under.forEach(function (r) {
            var found = null
            for (var y = galleryTop - r.h - 14; y >= 50 && !found; y -= 20)
                for (var d = 0; d < editor.width && !found; d += 20)
                    [r.x - d, r.x + d].forEach(function (x) {
                        if (!found && x >= 8 && x + r.w <= editor.width - 8 && !fixed.some(function (f) { return hits(x, y, r.w, r.h, f) })) found = { x: x, y: y }
                    })
            if (!found) found = { x: r.x, y: Math.max(50, galleryTop - r.h - 14) }
            out[r.i] = Qt.point(found.x - r.x, found.y - r.y)
            fixed.push({ x: found.x, y: found.y, w: r.w, h: r.h })
        })
        lifts = out
    }
    property bool moving: false          // arrastrando: la galería se aparta
    property bool tucked: false          // plegada: hay un widget puesto donde ella estaba
    function under(x, y, w, h) {
        var gx = (editor.width - gallery.width) / 2
        return y + h > galleryTop - 8 && x + w > gx && x < gx + gallery.width
    }
    function anyUnder() {
        for (var i = 0; i < items.count; i++) { var b = box(i); if (under(b.x, b.y, b.w, b.h)) return true }
        return false
    }
    function save() {
        var out = []
        for (var i = 0; i < items.count; i++) { var w = items.get(i); out.push({ px: w.px, py: w.py, at: w.at, c: pila(i) }) }
        rev++
        dodge()
        if (editing) lift()
        exec.connectSource("python3 " + q(scriptDir + "/widgets.py") + " set " + Qt.btoa(JSON.stringify(out)) + " # " + Turno.s("widgetboard:161"))
    }
    ListModel { id: items }
    P5Support.DataSource {
        id: exec
        engine: "executable"
        onNewData: (source, data) => {
            disconnectSource(source)
            if (source.indexOf("stat -c ") === 0) { var t = (data["stdout"] || "").trim(); if (t !== board.wallStamp) { board.wallStamp = t; board.readWall() } return }
            if (source.indexOf(" fondo ") >= 0) { var u = (data["stdout"] || "").trim(); if (u !== board.wall) board.wall = u; return }
            if (source.indexOf(" extra ") >= 0) { try { board.extra = JSON.parse(data["stdout"]) } catch (e) { } return }
            if (source.indexOf(" sys ") >= 0) { try { board.sys = JSON.parse(data["stdout"]) } catch (e) { } return }
            if (source.indexOf(" fotos ") >= 0) {
                var key = decodeURIComponent(source.slice(source.lastIndexOf(" k=") + 3))
                var sets = Object.assign({}, board.photoSets)
                try { sets[key] = JSON.parse(data["stdout"]) } catch (e) { }
                board.photoSets = sets
                return
            }
            if (source.indexOf("kdialog ") === 0) {
                var out = (data["stdout"] || "").trim(), i = board.picking
                board.picking = -1
                if (out !== "" && i >= 0 && i < items.count) board.setSrc(i, (source.indexOf("# carpeta ") > 0 ? "dir:" : "files:") + out)
                board.editing = true
                return
            }
            if (source.indexOf(" get ") < 0 || board.loaded) return
            board.loaded = true
            var lista = []
            try { lista = JSON.parse(data["stdout"]) } catch (e) { }
            lista.forEach(function (w) {
                var c = w.c || [{ kind: String(w.kind), v: Number(w.v) || 0, src: String(w.src || "") }]
                var t = c[Math.min(Number(w.at) || 0, c.length - 1)]
                if (!t) return
                var m = Cat.size(t.kind, t.v)
                var p = Rej.libre(board.neighbours(-1), Number(w.px) || 0, Number(w.py) || 0, m[0], m[1], board.rej)
                board.nueva(c, p ? p.x : Number(w.px) || 0, p ? p.y : Number(w.py) || 0, Number(w.at) || 0)
            })
            board.rev++
            board.dodge()
            for (var j = 0; j < items.count; j++) board.pila(j).forEach(function (c) { if (c.kind === "photo") board.needPhotos(c.src) })
        }
    }
    Component.onCompleted: { exec.connectSource("python3 " + q(scriptDir + "/widgets.py") + " get # 0"); readWall() }

    // en el escritorio: cada uno en su propia ventana, detrás de todo
    Instantiator {
        model: items
        delegate: Window {
            id: w
            required property string cards
            required property int at
            required property real px
            required property real py
            required property int index
            readonly property real goal: board.shifts[index] || 0
            // Sale un instante después: al encender IslaStage se crean las miniaturas y se minimizan
            // las ventanas, y si el widget se mueve a la vez se salta cuadros. Arranca suave por lo mismo
            property real aside: 0
            Behavior on aside { NumberAnimation { duration: 560; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.42, 0, 0.2, 1.1, 1, 1] } }
            Timer { id: go; interval: 240; onTriggered: w.aside = w.goal }
            // La ventana no se mueve: se ensancha y el widget se desliza por dentro. Al mover la ventana
            // quedaban restos del cristal pegados donde había estado
            property real reach: 0
            readonly property int slack: 24        // margen para el rebote, a cada lado
            onGoalChanged: { reach = Math.max(reach, Math.ceil(goal * 1.12) + 8); go.restart(); settle.restart() }
            Component.onCompleted: {
                if (board.host && board.host.pinScreen) board.host.pinScreen(w)
                syncWidgetVisible()
                reach = Math.ceil(goal); aside = goal
            }
            Timer { id: settle; interval: 950; onTriggered: w.reach = Math.ceil(w.goal) }
            transientParent: null
            property bool _remapping: false
            property bool _sawPlaceholder: false
            visible: false
            function syncWidgetVisible() {
                // en el modo de edición, al acabar de irse la ventana se quita del todo: ni cristal ni clics
                var want = !editor.visible && !_remapping && board.host && board.host.targetScreen !== null
                    && !(board.host.editandoPlasma === true && w.ida >= 0.999)
                if (w.visible !== want) w.visible = want
            }
            function repinWidget() {
                if (!board.host || !board.host.targetScreen || !board.host.pinScreen) return
                var need = _sawPlaceholder || (board.host.needsRemap && board.host.needsRemap(w))
                _sawPlaceholder = false
                if (!need) { board.host.pinScreen(w); syncWidgetVisible(); return }
                _remapping = true
                syncWidgetVisible()
                board.host.pinScreen(w)
                wRemapBack.restart()
            }
            Timer { id: wRemapBack; interval: 60; onTriggered: { w._remapping = false; w.syncWidgetVisible() } }
            Timer { id: wRepinT; interval: 180; onTriggered: w.repinWidget() }
            Connections {
                target: editor
                function onVisibleChanged() { w.syncWidgetVisible() }
            }
            Connections {
                target: board.host
                function onTargetScreenChanged() {
                    if (!board.host || !board.host.targetScreen) w._sawPlaceholder = true
                    wRepinT.restart()
                }
            }
            Connections {
                target: Qt.application
                function onScreensChanged() {
                    if (!board.host || !board.host.targetScreen) w._sawPlaceholder = true
                    wRepinT.restart()
                }
            }
            // Entrada y salida en cascada (al iniciar sesión y al cambiar de monitor)
            property bool listo: false
            readonly property bool oculto: !listo || (!!board.host && (board.host.mudando === true || board.host.editandoPlasma === true))
            onIdaChanged: if (ida >= 0.999) syncWidgetVisible()
            readonly property bool apartado: !!board.host && board.host.editandoPlasma === true
            onApartadoChanged: syncWidgetVisible()
            property real ida: oculto ? 1 : 0            // 0 = en su sitio, 1 = fuera
            Behavior on ida {
                SequentialAnimation {
                    PauseAnimation { duration: Math.min(w.index, 4) * (w.oculto ? 55 : 90) }
                    NumberAnimation {
                        duration: w.oculto ? 340 : 640
                        easing.type: w.oculto ? Easing.InOutCubic : Easing.OutBack
                        easing.overshoot: 0.7
                    }
                }
            }
            Timer { id: entra; interval: 90; onTriggered: w.listo = true }
            Binding { target: w.contentItem; property: "opacity"; value: Math.max(0, Math.min(1, 1 - w.ida)) }
            onVisibleChanged: if (visible) { appear.restart(); entra.restart() }
            color: "transparent"
            flags: Qt.FramelessWindowHint
            width: shown.width + reach + slack * 2; height: shown.height
            LayerShell.Window.scope: "widgets"
            LayerShell.Window.layer: LayerShell.Window.LayerBottom
            LayerShell.Window.anchors: LayerShell.Window.AnchorTop | LayerShell.Window.AnchorLeft
            LayerShell.Window.margins.left: Math.round(w.px) - w.slack
            LayerShell.Window.margins.top: w.py
            LayerShell.Window.exclusionZone: -1
            LayerShell.Window.keyboardInteractivity: LayerShell.Window.KeyboardInteractivityNone
            Component {
                id: caraW
                WidgetFace {
                    readonly property var card: parent ? parent.card : null
                    kind: card ? card.kind : "clock"; v: card ? card.v : 0
                    host: board.host; solid: !frost.ok; sys: board.sys; extra: board.extra; photos: card ? board.photoSets[card.src || ""] || [] : []
                    wall: board.wall; screenW: editor.width; screenH: editor.height; at: Qt.point(Math.round(w.px + w.aside), w.py)
                }
            }
            Pila { id: shown; x: w.slack + Math.round(w.aside); scale: 1 - 0.22 * w.ida; transform: Translate { x: -w.slack * w.ida }
                cards: JSON.parse(w.cards); at: w.at; elegir: function (card) { return caraW }
                enabled: !board.editing; onMantenido: board.edit()
                onPasar: (n) => { items.setProperty(w.index, "at", n); board.save() } }
            NumberAnimation { id: appear; target: shown; property: "opacity"; from: 0.3; to: 1; duration: 320; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.32, 0.72, 0, 1, 1, 1] }
            Frost { id: frost; target: w.contentItem; running: w.visible; interval: settle.running || (w.ida !== 0 && w.ida !== 1) ? 16 : 100 }
        }
    }

    // modo de edición: pantalla completa, con la galería abajo (como en macOS Tahoe)
    property real reveal: editing ? 1 : 0
    Behavior on reveal { NumberAnimation { duration: board.editing ? 520 : 300; easing.type: Easing.BezierSpline; easing.bezierCurve: board.editing ? [0.04, 0, 0.08, 0.137, 0.12, 0.274, 0.173, 0.456, 0.227, 0.639, 0.28, 0.759, 0.347, 0.909, 0.413, 0.974, 0.48, 1.002, 0.56, 1.037, 0.64, 1.026, 0.72, 1.019, 0.813, 1.012, 0.907, 1, 1, 1] : [0.32, 0, 0.67, 0, 1, 1] } }
    property string filter: ""
    Window {
        id: editor
        transientParent: null
        visible: board.editing || board.reveal > 0.005
        color: "transparent"
        flags: Qt.FramelessWindowHint
        width: Screen.width; height: Screen.height
        LayerShell.Window.scope: "widgets-editor"
        LayerShell.Window.layer: LayerShell.Window.LayerOverlay
        LayerShell.Window.anchors: LayerShell.Window.AnchorTop | LayerShell.Window.AnchorBottom | LayerShell.Window.AnchorLeft | LayerShell.Window.AnchorRight
        LayerShell.Window.exclusionZone: -1
        LayerShell.Window.keyboardInteractivity: LayerShell.Window.KeyboardInteractivityOnDemand
        Component.onCompleted: if (board.host && board.host.pinScreen) board.host.pinScreen(editor)
        Connections {
            target: board.host
            function onTargetScreenChanged() { if (board.host && board.host.pinScreen) board.host.pinScreen(editor) }
        }
        Connections {
            target: Qt.application
            function onScreensChanged() { Qt.callLater(function () { if (board.host && board.host.pinScreen) board.host.pinScreen(editor) }) }
        }
        onVisibleChanged: if (visible) { if (board.host && board.host.pinScreen) board.host.pinScreen(editor); requestActivate() }
        Shortcut { sequence: "Escape"; onActivated: board.editing = false }
        Rectangle { anchors.fill: parent; color: "black"; opacity: 0.18 * Math.min(1, board.reveal) }

        Repeater {
            id: puestos
            model: items
            delegate: Item {
                id: e
                function recibir() { f.recibir() }
                function ceder() { f.ceder() }
                required property int index
                required property string cards
                required property int at
                required property real px
                required property real py
                readonly property var lista: JSON.parse(cards)
                readonly property var card: f.card
                property bool leaving: false
                readonly property point up: board.lifts[index] || Qt.point(0, 0)
                property bool dragged: false
                // al arrastrar la galería se aparta y todos vuelven a su sitio real, para alinear bien
                property real ux: dragged || board.moving ? 0 : up.x
                property real uy: dragged || board.moving ? 0 : up.y
                Behavior on ux { enabled: !move.pressed; NumberAnimation { duration: 460; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.04, 0, 0.08, 0.137, 0.12, 0.274, 0.173, 0.456, 0.227, 0.639, 0.28, 0.759, 0.347, 0.909, 0.413, 0.974, 0.48, 1.002, 0.56, 1.037, 0.64, 1.026, 0.72, 1.019, 0.813, 1.012, 0.907, 1, 1, 1] } }
                Behavior on uy { enabled: !move.pressed; NumberAnimation { duration: 460; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.04, 0, 0.08, 0.137, 0.12, 0.274, 0.173, 0.456, 0.227, 0.639, 0.28, 0.759, 0.347, 0.909, 0.413, 0.974, 0.48, 1.002, 0.56, 1.037, 0.64, 1.026, 0.72, 1.019, 0.813, 1.012, 0.907, 1, 1, 1] } }
                x: px + ux * Math.min(1, board.reveal); y: py + uy * Math.min(1, board.reveal); width: f.width; height: f.height
                z: move.pressed || board.chooser === index ? 8 : 1
                scale: leaving ? 0 : (move.pressed ? 1.05 : 1)
                opacity: leaving ? 0 : 1
                Behavior on scale { NumberAnimation { duration: 260; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.04, 0, 0.08, 0.222, 0.12, 0.422, 0.173, 0.688, 0.227, 0.909, 0.28, 1.006, 0.347, 1.128, 0.413, 1.1, 0.48, 1.07, 0.56, 1.034, 0.64, 1, 0.72, 0.993, 0.813, 0.986, 0.907, 1, 1, 1] } }
                Behavior on opacity { NumberAnimation { duration: 240 } }
                Timer { id: gone; interval: 260; onTriggered: board.quitar(e.index) }
                // el recién añadido vuela desde la galería hasta su sitio
                Component.onCompleted: if (board.born === index) flyIn.start()
                ParallelAnimation {
                    id: flyIn
                    NumberAnimation { target: hop; property: "x"; from: board.bornFrom.x - e.px; to: 0; duration: 670; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.04, 0, 0.08, 0.137, 0.12, 0.274, 0.173, 0.456, 0.227, 0.639, 0.28, 0.759, 0.347, 0.909, 0.413, 0.974, 0.48, 1.002, 0.56, 1.037, 0.64, 1.026, 0.72, 1.019, 0.813, 1.012, 0.907, 1, 1, 1] }
                    NumberAnimation { target: hop; property: "y"; from: board.bornFrom.y - e.py; to: 0; duration: 560; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.04, 0, 0.08, 0.137, 0.12, 0.274, 0.173, 0.456, 0.227, 0.639, 0.28, 0.759, 0.347, 0.909, 0.413, 0.974, 0.48, 1.002, 0.56, 1.037, 0.64, 1.026, 0.72, 1.019, 0.813, 1.012, 0.907, 1, 1, 1] }
                    NumberAnimation { target: f; property: "scale"; from: 0.4; to: 1; duration: 560; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.04, 0, 0.08, 0.222, 0.12, 0.422, 0.173, 0.688, 0.227, 0.909, 0.28, 1.006, 0.347, 1.128, 0.413, 1.1, 0.48, 1.07, 0.56, 1.034, 0.64, 1, 0.72, 0.993, 0.813, 0.986, 0.907, 1, 1, 1] }
                }
                transform: Translate { id: hop }
                // tiemblan mientras se editan, como en iOS
                SequentialAnimation on rotation {
                    running: board.editing && !move.pressed
                    loops: Animation.Infinite
                    NumberAnimation { to: e.index % 2 ? 0.7 : -0.7; duration: 130 }
                    NumberAnimation { to: e.index % 2 ? -0.7 : 0.7; duration: 130 }
                    onRunningChanged: if (!running) e.rotation = 0
                }
                Component {
                    id: caraE
                    WidgetFace {
                        readonly property var card: parent ? parent.card : null
                        kind: card ? card.kind : "clock"; v: card ? card.v : 0
                        host: board.host; solid: !glass.ok; sys: board.sys; extra: board.extra; photos: card ? board.photoSets[card.src || ""] || [] : []
                        wall: board.wall; screenW: editor.width; screenH: editor.height; at: Qt.point(e.x, e.y)
                    }
                }
                Pila { id: f; cards: e.lista; at: e.at; elegir: function (card) { return caraE }
                    onPasar: (n) => { items.setProperty(e.index, "at", n); board.save() } }
                // mover
                MouseArea {
                    id: move
                    anchors.fill: parent
                    cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                    property point from
                    property point estaba
                    onWheel: (w) => f.girar(w.angleDelta.y > 0 ? -1 : 1)
                    // se toma desde donde se ve (si estaba subido), para que no dé un salto
                    onPressed: (m) => {
                        from = mapToItem(editor.contentItem, m.x, m.y)
                        estaba = Qt.point(Math.round(e.x), Math.round(e.y))
                        board.origen = Qt.point(e.px, e.py)
                    }
                    onPositionChanged: (m) => {
                        var p = mapToItem(editor.contentItem, m.x, m.y)
                        // un clic sin arrastrar no cambia nada
                        if (!e.dragged && Math.abs(p.x - from.x) + Math.abs(p.y - from.y) < 5) return
                        e.dragged = true
                        board.moving = true
                        var x = Math.round(Math.max(0, Math.min(editor.width - e.width, estaba.x + p.x - from.x)))
                        var y = Math.round(Math.max(0, Math.min(editor.height - e.height, estaba.y + p.y - from.y)))
                        items.setProperty(e.index, "px", x)
                        items.setProperty(e.index, "py", y)
                        board.apuntar(e.index, x, y)
                    }
                    function drop() {
                        if (!e.dragged) return
                        e.dragged = false
                        board.moving = false
                        var tabla = board, i = e.index, d = tabla.destino
                        if (d) {
                            // se queda donde lo sueltas: si es donde va la galería, ella se pliega
                            if (tabla.under(d.x, d.y, d.w, d.h)) tabla.tucked = true
                            else if (tabla.tucked && !tabla.anyUnder()) tabla.tucked = false
                        }
                        tabla.dejar(i)
                        tabla.save()
                    }
                    onReleased: drop()
                    onCanceled: drop()
                }
                // elegir qué fotos muestra
                Rectangle {
                    visible: !!e.card && e.card.kind === "photo"
                    anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: 10
                    width: 110; height: 30; radius: 15; color: "#e6101014"; border.width: 1; border.color: "#40ffffff"
                    Text { anchors.centerIn: parent; text: "Elegir fotos"; color: "white"; font.pixelSize: 12; font.weight: Font.DemiBold }
                    MouseArea { anchors.fill: parent; onClicked: board.chooser = board.chooser === e.index ? -1 : e.index }
                }
                Rectangle {
                    visible: board.chooser === e.index
                    anchors.horizontalCenter: parent.horizontalCenter; anchors.top: parent.bottom; anchors.topMargin: 6
                    width: 180; height: opts.height + 12; radius: 18; color: "#f21c1c22"; border.width: 1; border.color: "#30ffffff"
                    scale: visible ? 1 : 0.7
                    Behavior on scale { NumberAnimation { duration: 260; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.04, 0, 0.08, 0.222, 0.12, 0.422, 0.173, 0.688, 0.227, 0.909, 0.28, 1.006, 0.347, 1.128, 0.413, 1.1, 0.48, 1.07, 0.56, 1.034, 0.64, 1, 0.72, 0.993, 0.813, 0.986, 0.907, 1, 1, 1] } }
                    Column {
                        id: opts
                        x: 6; y: 6
                        Repeater {
                            model: [["Todas las fotos", ""], ["Álbum Favoritas", "fav"], ["Una carpeta…", "dir"], ["Fotos sueltas…", "files"]]
                            delegate: Rectangle {
                                required property var modelData
                                width: 168; height: 32; radius: 12
                                color: om.containsMouse ? "#0a84ff" : "transparent"
                                Text { x: 12; anchors.verticalCenter: parent.verticalCenter; text: parent.modelData[0]; color: "white"; font.pixelSize: 12 }
                                MouseArea {
                                    id: om; anchors.fill: parent; hoverEnabled: true
                                    onClicked: {
                                        var v = parent.modelData[1]
                                        if (v === "dir" || v === "files") board.pick(e.index, v === "dir")
                                        else { board.chooser = -1; board.setSrc(e.index, v) }
                                    }
                                }
                            }
                        }
                    }
                }
                // quitar
                Rectangle {
                    x: -10; y: -10; width: 28; height: 28; radius: 14; color: "#f2f2f4"
                    Rectangle { anchors.centerIn: parent; width: 12; height: 2; radius: 1; color: "#1c1c1e" }
                    MouseArea { anchors.fill: parent; onClicked: { e.leaving = true; gone.start() } }
                }
                // otra forma
                Rectangle {
                    visible: !!e.card && Cat.nextVariant(e.card.kind, e.card.v, e.lista.length > 1) !== e.card.v
                    x: parent.width - 18; y: parent.height - 18; width: 28; height: 28; radius: 14; color: "#f2f2f4"
                    Text { anchors.centerIn: parent; text: "\u2194"; color: "#1c1c1e"; font.pixelSize: 15; font.bold: true }
                    MouseArea { anchors.fill: parent; onClicked: board.cambiarForma(e.index) }
                }
                // sacar de la pila
                Rectangle {
                    visible: e.lista.length > 1
                    anchors.right: parent.right; anchors.rightMargin: -8; y: -10
                    width: 76; height: 28; radius: 14; color: "#f2f2f4"
                    Text { anchors.centerIn: parent; text: "Separar"; color: "#1c1c1e"; font.pixelSize: 12; font.weight: Font.Bold }
                    MouseArea { anchors.fill: parent; onClicked: board.separar(e.index) }
                }
            }
        }

        // la casilla donde va a caer; con borde grueso si se va a apilar
        Rectangle {
            visible: board.destino !== null
            x: board.destino ? board.destino.x : 0; y: board.destino ? board.destino.y : 0
            width: board.destino ? board.destino.w : 0; height: board.destino ? board.destino.h : 0
            radius: 26; z: 7
            readonly property bool apila: !!board.destino && board.destino.apila >= 0
            color: Qt.alpha("#0a84ff", apila ? 0.30 : 0.10)
            border.width: apila ? 3 : 2; border.color: "#0a84ff"
            Behavior on x { NumberAnimation { duration: 140 } }
            Behavior on y { NumberAnimation { duration: 140 } }
        }

        Frost { id: glass; target: editor.contentItem; running: editor.visible; interval: 16 }

        Rectangle {
            id: gallery
            property bool isGlass: true
            z: 5
            width: Math.min(940, editor.width - 80); height: 420; radius: 34
            x: (editor.width - width) / 2
            property real away: board.moving || board.tucked ? 1 : 0
            Behavior on away { NumberAnimation { duration: 340; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.32, 0.72, 0, 1, 1, 1] } }
            y: editor.height - (height + 24) * board.reveal + (height - 40) * away
            color: Qt.alpha(Kirigami.Theme.backgroundColor, glass.ok ? 0.34 : 0.92)
            border.width: 1; border.color: Qt.alpha(Kirigami.Theme.textColor, 0.12)
            LiquidRim { radius: gallery.radius }
            MouseArea { anchors.fill: parent; onClicked: if (board.tucked) { board.tucked = false; board.lift() } }

            // barra lateral
            Flickable {
                x: 16; y: 18; width: 170; height: parent.height - 30; clip: true
                contentHeight: categorias.height + 8; boundsBehavior: Flickable.StopAtBounds
            Column {
                id: categorias
                width: 170; spacing: 2
                Text { text: "Widgets"; color: Kirigami.Theme.textColor; font.pixelSize: 20; font.weight: Font.Bold; leftPadding: 12; bottomPadding: 10 }
                Repeater {
                    model: [["", "Todos"]].concat(board.names)
                    delegate: Rectangle {
                        id: cat
                        required property var modelData
                        readonly property bool on: board.filter === modelData[0]
                        width: 170; height: 28; radius: 14
                        color: on ? "#0a84ff" : Qt.alpha(Kirigami.Theme.textColor, cm.containsMouse ? 0.10 : 0)
                        Behavior on color { ColorAnimation { duration: 180 } }
                        Text { x: 14; anchors.verticalCenter: parent.verticalCenter; text: cat.modelData[1]; color: cat.on ? "white" : Kirigami.Theme.textColor; font.pixelSize: 13; font.weight: cat.on ? Font.DemiBold : Font.Normal }
                        MouseArea { id: cm; anchors.fill: parent; hoverEnabled: true; onClicked: board.filter = cat.modelData[0] }
                    }
                }
            }
            }
            Rectangle { x: 200; y: 16; width: 1; height: parent.height - 32; color: Qt.alpha(Kirigami.Theme.textColor, 0.12) }

            Text {
                x: 220; y: 24
                text: "Suelta uno sobre otro para hacer una pila"
                color: Kirigami.Theme.textColor; opacity: 0.65; font.pixelSize: 12
            }
            // plegar o mostrar la galería
            Rectangle {
                anchors.right: parent.right; anchors.rightMargin: 110; y: 14; width: 96; height: 34; radius: 17
                color: Qt.alpha(Kirigami.Theme.textColor, fold.containsMouse ? 0.18 : 0.09)
                Text { anchors.centerIn: parent; text: board.tucked ? "\u25b4 Mostrar" : "\u25be Ocultar"; color: Kirigami.Theme.textColor; font.pixelSize: 12; font.weight: Font.DemiBold }
                MouseArea { id: fold; anchors.fill: parent; hoverEnabled: true; onClicked: { board.tucked = !board.tucked; board.lift() } }
            }
            Rectangle {
                anchors.right: parent.right; anchors.rightMargin: 18; y: 14; width: 84; height: 34; radius: 17; color: "#0a84ff"
                scale: done.pressed ? 0.93 : 1
                Text { anchors.centerIn: parent; text: "Listo"; color: "white"; font.pixelSize: 14; font.weight: Font.Bold }
                MouseArea { id: done; anchors.fill: parent; onClicked: board.editing = false }
            }

            // vista previa de cada widget: clic para ponerlo
            Flickable {
                id: shelf
                x: 214; y: 60; width: parent.width - 228; height: parent.height - 72
                contentHeight: flow.height + 12; clip: true
                // una categoría: todas sus variantes juntas y a la misma escala, sin cortarse
                readonly property var shown: board.filter === "" ? board.choices : board.choices.filter(function (c) { return c.kind === board.filter })
                readonly property real rowK: {
                    var w = 0, h = 1
                    shown.forEach(function (c) { w += c.w; h = Math.max(h, c.h) })
                    return Math.min(1, (width - 24 - 20 * shown.length) / Math.max(1, w), (height - 50) / h)
                }
                readonly property real rowH: {
                    var h = 0
                    shown.forEach(function (c) { h = Math.max(h, c.h) })
                    return h * rowK + 30
                }
                onShownChanged: contentY = 0
                Flow {
                    id: flow
                    width: parent.width; spacing: 14; leftPadding: 8
                    topPadding: board.filter === "" ? 8 : Math.max(8, (shelf.height - shelf.rowH) / 2)
                    Repeater {
                        model: shelf.shown
                        delegate: Item {
                            id: tile
                            required property var modelData
                            required property int index
                            // la vista previa siempre cabe
                            readonly property real fit: board.filter === "" ? Math.min(0.66, 216 / modelData.w, 128 / modelData.h)
                                                        : shelf.rowK
                            width: Math.max(board.filter === "" ? 150 : 118, modelData.w * fit)
                            height: board.filter === "" ? modelData.h * fit + 30 : shelf.rowH
                            opacity: 0
                            transform: Translate { id: rise; y: 24 }
                            ParallelAnimation {
                                running: true
                                SequentialAnimation {
                                    PauseAnimation { duration: Math.min(tile.index, 10) * 40 }
                                    ParallelAnimation {
                                        NumberAnimation { target: tile; property: "opacity"; to: 1; duration: 260 }
                                        NumberAnimation { target: rise; property: "y"; to: 0; duration: 420; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.04, 0, 0.08, 0.137, 0.12, 0.274, 0.173, 0.456, 0.227, 0.639, 0.28, 0.759, 0.347, 0.909, 0.413, 0.974, 0.48, 1.002, 0.56, 1.037, 0.64, 1.026, 0.72, 1.019, 0.813, 1.012, 0.907, 1, 1, 1] }
                                    }
                                }
                            }
                            WidgetFace {
                                id: preview
                                anchors.horizontalCenter: parent.horizontalCenter
                                y: (tile.height - 30 - height) / 2
                                kind: tile.modelData.kind; v: tile.modelData.v; k: tile.fit; host: board.host; solid: !glass.ok; sys: board.sys; extra: board.extra; photos: board.photoSets[""] || []
                                scale: pick.pressed ? 0.94 : (pick.containsMouse ? 1.05 : 1)
                                Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.04, 0, 0.08, 0.222, 0.12, 0.422, 0.173, 0.688, 0.227, 0.909, 0.28, 1.006, 0.347, 1.128, 0.413, 1.1, 0.48, 1.07, 0.56, 1.034, 0.64, 1, 0.72, 0.993, 0.813, 0.986, 0.907, 1, 1, 1] } }
                            }
                            Rectangle {
                                anchors.right: preview.right; anchors.top: preview.top; anchors.margins: -5
                                width: 24; height: 24; radius: 12; color: "#30d158"
                                Text { anchors.centerIn: parent; text: "+"; color: "white"; font.pixelSize: 17; font.weight: Font.Bold }
                            }
                            Text { y: parent.height - 22; width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight; text: tile.modelData.title; color: Kirigami.Theme.textColor; font.pixelSize: 12; font.weight: Font.DemiBold }
                            MouseArea {
                                id: pick; anchors.fill: parent; hoverEnabled: true
                                onClicked: board.add(tile.modelData.kind, tile.modelData.v, preview.mapToItem(editor.contentItem, 0, 0))
                            }
                        }
                    }
                }
            }
        }
    }
}
