// Fotos de Isla: barra lateral de cristal, biblioteca de borde a borde, años y meses, álbumes,
// selección, papelera y visor con tira de miniaturas.
import QtQuick
import "turno.js" as Turno
import QtQuick.Window
import QtQuick.Shapes
import QtQuick.Effects
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasma5support as P5Support
import "../scripts" as Isla

Window {
    id: g
    property var host: null
    property string scriptDir: ""
    Component.onCompleted: if (host && host.pinScreen) host.pinScreen(g)
    property var all: []                    // de la más antigua a la más reciente, como en Fotos
    property var trash: []
    property var albums: []
    property string section: "todas"        // todas | fav | recientes | videos | capturas | albumes | papelera | album:<nombre>
    property string mode: "todas"           // anos | meses | todas (solo en la biblioteca)
    property string search: ""
    property int zoomStep: 2
    readonly property var sizes: [84, 112, 148, 196, 260]
    property var shown: []
    property var cards: []                  // años, meses o álbumes
    property var picked: ({})
    property int pickedCount: 0
    property bool picking: false
    property int at: -1                     // foto abierta en el visor
    property bool loading: true
    property bool sure: false
    property bool info: false
    property bool playing: false
    property bool thumbsAsked: false
    property bool first: true
    property int n: 0

    readonly property bool inTrash: section === "papelera"
    readonly property bool showCards: section === "albumes" || (section === "todas" && mode !== "todas" && search === "")
    readonly property var current: at >= 0 && at < shown.length ? shown[at] : null
    property bool videoMuted: false
    property bool full: false               // video a pantalla completa
    property bool idle: false               // reproduciendo, los controles del video se esconden solos
    property bool wasMaximized: false
    // a pantalla completa o maximizada no hay esquinas redondas: dejarían ver huecos
    readonly property bool cuadrada: visibility === Window.Maximized || visibility === Window.FullScreen
    function setFull(on) {
        if (on === full) return
        if (on) { wasMaximized = visibility === Window.Maximized; full = true; idle = false; info = false; showFullScreen(); hideCtl.restart() }
        else { full = false; if (wasMaximized) showMaximized(); else showNormal() }
        keys.forceActiveFocus()
    }
    function wake() { idle = false; hideCtl.restart() }
    Timer { id: hideCtl; interval: 2500; onTriggered: g.idle = true }
    function clock(ms) { var s = Math.floor(ms / 1000), h = Math.floor(s / 3600), m = Math.floor(s / 60) % 60, r = s % 60
        return (h ? h + ":" + (m < 10 ? "0" : "") : "") + m + ":" + (r < 10 ? "0" : "") + r }

    title: "Fotos de Isla"
    width: Math.min(1180, Screen.width - 120); height: Math.min(760, Screen.height - 150)
    minimumWidth: 860; minimumHeight: 520
    color: "transparent"
    flags: Qt.Window | Qt.FramelessWindowHint
    transientParent: null

    readonly property color ink: Kirigami.Theme.textColor
    readonly property color soft: Qt.alpha(ink, 0.6)
    readonly property color accent: Kirigami.Theme.highlightColor

    function q(t) { return "'" + String(t).replace(/'/g, "'\\''") + "'" }
    function url(p) { return p ? "file://" + String(p).split("/").map(encodeURIComponent).join("/") : "" }
    function run(c) { exec.connectSource(c + " # " + Turno.s("gallery:67")) }
    function py(args) { run("python3 " + q(scriptDir + "/galeria.py") + " " + args) }
    function reload() { py("lista"); py("papelera") }
    property real reveal: 1
    function present() {
        if (host && host.pinScreen) host.pinScreen(g)
        // abrir y cerrar los anima KWin, igual que las demás ventanas
        if (!visible) first = true
        show(); raise(); requestActivate(); keys.forceActiveFocus(); reload()
    }
    function dismiss() { close() }

    function thumb(x) { return x.v ? url(x.t) : url(x.p) }
    function when(x) { return new Date(x.m * 1000) }
    function cap(t) { return t.charAt(0).toUpperCase() + t.slice(1) }
    function fecha(x, f) { return when(x).toLocaleDateString(Qt.locale("es_MX"), f) }

    // Ajustes de IslaUI: los videos se pueden dejar solo en su apartado
    readonly property bool withVideos: !(host && host.prefs && host.prefs.fotosVideos === false)
    onWithVideosChanged: if (visible) { at = -1; rebuild(false) }
    function filtered() {
        var list = inTrash ? trash : all, s = section
        if (s === "fav") list = list.filter(function (x) { return x.f })
        else if (s === "capturas") list = list.filter(function (x) { return x.c })
        else if (s === "videos") list = list.filter(function (x) { return x.v })
        else if (s === "todas" && !withVideos) list = list.filter(function (x) { return !x.v })
        else if (s === "recientes") { var limit = Date.now() / 1000 - 30 * 86400; list = list.filter(function (x) { return x.m >= limit }) }
        else if (s.indexOf("album:") === 0) list = list.filter(function (x) { return x.a === s.slice(6) })
        var t = search.toLowerCase().trim()
        if (t !== "") list = list.filter(function (x) { return (x.p.split("/").pop() + " " + x.a + " " + fecha(x, "d MMMM yyyy")).toLowerCase().indexOf(t) >= 0 })
        return list
    }
    function groups() {
        if (section === "albumes") return albums
        var out = [], last = ""
        for (var i = 0; i < shown.length; i++) {
            var k = fecha(shown[i], mode === "anos" ? "yyyy" : "MMMM yyyy")
            if (k !== last) { out.push({ title: cap(k), year: when(shown[i]).getFullYear(), first: i, count: 0, cover: shown[i] }); last = k }
            var c = out[out.length - 1]
            c.count++
            if (!shown[i].v && (c.cover.v || shown[i].f || !c.cover.f)) c.cover = shown[i]
        }
        return out
    }
    // keep: conservar por dónde iba
    function rebuild(keep) {
        var y = grid.contentY - grid.originY
        var open = current ? current.p : ""
        shown = filtered()
        cards = showCards ? groups() : []
        grid.model = showCards ? 0 : shown
        cardsView.model = cards
        if (open !== "") { at = -1; for (var i = 0; i < shown.length; i++) if (shown[i].p === open) at = i }
        grid.forceLayout(); cardsView.forceLayout()
        if (keep) grid.contentY = grid.originY + Math.max(-grid.topMargin, Math.min(y, grid.contentHeight + grid.bottomMargin - grid.height))
        else Qt.callLater(g.home)
    }
    // la biblioteca empieza abajo, en lo más reciente; lo demás arriba
    function home() {
        var newest = section === "todas" || section.indexOf("album:") === 0 || section === "capturas" || section === "videos" || section === "fav" || section === "recientes"
        if (newest) { grid.positionViewAtEnd(); cardsView.positionViewAtEnd() }
        else { grid.positionViewAtBeginning(); cardsView.positionViewAtBeginning() }
    }
    function go(s) {
        if (s === section) { home(); return }
        at = -1; picked = ({}); pickedCount = 0; picking = false; search = ""; field.text = ""
        section = s; rebuild(false); enter.restart()
    }
    function setMode(m, index) {
        mode = m; rebuild(false); enter.restart()
        if (index === undefined) return
        Qt.callLater(function () {
            if (m === "todas") grid.positionViewAtIndex(index, GridView.Beginning)
            else for (var i = 0; i < cards.length; i++) if (cards[i].first >= index) { cardsView.positionViewAtIndex(i, GridView.Beginning); break }
        })
    }
    property string listaPuesta: ""
    function parse(text) {
        // si nada cambió no se rehace la cuadrícula: rehacerla trababa la animación al abrir
        if (text === listaPuesta && !loading) { if (first) Qt.callLater(g.home); first = false; return }
        listaPuesta = text
        var list = []
        try { list = JSON.parse(text) } catch (e) { }
        list.reverse()
        var by = {}, names = [], pending = false
        list.forEach(function (x) {
            if (x.v && !x.t) pending = true
            if (x.a === "") return
            if (!by[x.a]) { by[x.a] = { name: x.a, title: x.a, count: 0 }; names.push(x.a) }
            by[x.a].count++; by[x.a].cover = x
        })
        albums = names.sort().map(function (k) { return by[k] })
        all = list
        loading = false
        rebuild(!first); first = false
        if (pending && !thumbsAsked) { thumbsAsked = true; py("miniaturas") }
    }

    function pick(p) {
        var s = Object.assign({}, picked)
        if (s[p]) delete s[p]; else s[p] = true
        picked = s; pickedCount = Object.keys(s).length
    }
    function targets() {
        if (at >= 0 && current) return [current.p]
        return shown.filter(function (x) { return picked[x.p] }).map(function (x) { return x.p })
    }
    function favorite() { targets().forEach(function (p) { py("favorita " + q(Qt.btoa(p))) }) }
    function share() { var l = targets(); if (l.length && host) host.sendToPhone(l.map(url)) }
    function remove() {
        var l = targets()
        if (!l.length) return
        if (!sure) { sure = true; unsure.restart(); return }
        sure = false
        run("gio trash -- " + l.map(q).join(" "))
        picked = ({}); pickedCount = 0; picking = false
    }
    function restore() {
        var l = targets()
        l.forEach(function (p) { py("restaurar " + q(Qt.btoa(p))) })
        at = -1; picked = ({}); pickedCount = 0; picking = false
    }
    // clic derecho: sobre una foto, lo suyo; en el hueco, adónde ir
    function menuFoto(desde, punto, x, indice, cara) {
        var p = desde.mapToItem(menuIsla, punto.x, punto.y)
        var ver = { t: "Abrir", g: "abrir", c: "#2f7bff", f: () => g.open(indice, cara) }
        if (g.inTrash) menuIsla.abrir(p.x, p.y, [ver,
            { t: "Restaurar", g: "actualizar", c: "#2e9d6a", f: () => g.py("restaurar " + g.q(Qt.btoa(x.p))) }], [])
        else menuIsla.abrir(p.x, p.y, [ver,
            { t: x.f ? "Quitar" : "Favorita", g: "corazon", c: "#e0489c", f: () => g.py("favorita " + g.q(Qt.btoa(x.p))) },
            { t: "Enviar", g: "enviar", c: "#2e9d6a", f: () => { if (g.host) g.host.sendToPhone([g.url(x.p)]) } },
            { t: "Papelera", g: "basura", c: "#e5484d", f: () => g.run("gio trash -- " + g.q(x.p)) }
        ], [[{ t: "Seleccionar", f: () => { g.picking = true; g.pick(x.p) } },
             { t: "Abrir con otra app", f: () => g.run("xdg-open " + g.q(x.p)) }]])
    }
    function menuGeneral(desde, punto) {
        var p = desde.mapToItem(menuIsla, punto.x, punto.y)
        var ir = (t, s) => ({ t: t, marcado: g.section === s, f: () => g.go(s) })
        menuIsla.abrir(p.x, p.y, [
            { t: "Biblioteca", g: "imagen", c: "#2f7bff", f: () => g.go("todas") },
            { t: "Favoritas", g: "corazon", c: "#e0489c", f: () => g.go("fav") },
            { t: "Videos", g: "video", c: "#8a4be8", f: () => g.go("videos") },
            { t: "Actualizar", g: "actualizar", c: "#5a6478", f: () => g.reload() }
        ], [[ir("Recientes", "recientes"), ir("Capturas", "capturas"), ir("Todos los álbumes", "albumes"), ir("Eliminadas", "papelera")]])
    }
    function open(i, item) {
        var f = item.mapToItem(viewer, 0, 0)
        viewer.from = Qt.rect(f.x, f.y, item.width, item.height)
        returning.stop(); at = i; opening.restart(); keys.forceActiveFocus()
    }
    // volver: la foto o el video regresan a su miniatura
    function back() {
        if (!current || returning.running) return
        setFull(false); playing = false; info = false; zoom.scale = 1
        if (video.item && video.item.playing) video.item.toggle()
        var item = null
        if (!showCards) { grid.positionViewAtIndex(at, GridView.Contain); grid.forceLayout(); item = grid.itemAtIndex(at) }
        if (item) { var f = item.mapToItem(viewer, 0, 0); viewer.from = Qt.rect(f.x, f.y, item.width, item.height) }
        else viewer.from = Qt.rect(viewer.width / 2 - 40, viewer.height / 2 - 40, 80, 80)
        opening.stop(); returning.restart()
    }
    function step(d) {
        if (!current || returning.running) return
        var next = Math.max(0, Math.min(shown.length - 1, at + d))
        if (next === at) return
        at = next; slide.from = d * 70; slide.restart()
    }
    onAtChanged: { sure = false; zoom.scale = 1; zoom.x = 0; zoom.y = 0; if (at < 0) { info = false; playing = false }
        if (full && (!current || !current.v)) setFull(false) }
    onClosing: { setFull(false); returning.stop(); viewer.p = 1; at = -1; playing = false; picking = false; picked = ({}); pickedCount = 0 }

    Timer { id: unsure; interval: 2500; onTriggered: g.sure = false }
    Timer { interval: 3200; repeat: true; running: g.playing && g.visible && !viewer.video; onTriggered: { if (g.at >= g.shown.length - 1) { g.at = 0; slide.from = 70; slide.restart() } else g.step(1) } }

    P5Support.DataSource {
        id: exec
        engine: "executable"
        onNewData: (source, data) => {
            disconnectSource(source)
            var out = data["stdout"] || ""
            if (source.indexOf("galeria.py' lista") >= 0) g.parse(out || "[]")
            else if (source.indexOf("galeria.py' papelera") >= 0) { try { g.trash = JSON.parse(out) } catch (e) { } if (g.inTrash) g.rebuild(true) }
            else if (source.indexOf("galeria.py' miniaturas") >= 0) { if (parseInt(out) > 0) g.py("lista") }
            else if (source.indexOf("galeria.py' favorita") >= 0 || source.indexOf("galeria.py' restaurar") >= 0 || source.indexOf("gio trash") === 0) g.reload()
        }
    }
    Connections { target: g.host ? g.host : null; ignoreUnknownSignals: true; function onGalleryDirty() { if (g.visible) g.reload() } }
    Frost { target: backdrop; running: g.visible; interval: 33 }

    // ---------- piezas ----------
    readonly property var glyphs: ({
        "library": "M4 6h13a2 2 0 0 1 2 2v9a2 2 0 0 1-2 2H4a2 2 0 0 1-2-2V8a2 2 0 0 1 2-2z M6 3h13a3 3 0 0 1 3 3v9 M2 16l5-5 4 4 3-3 5 5",
        "heart": "M12 20C5 15 3 12 3 8.8C3 6 5 4.5 7.3 4.5C9.3 4.5 11 5.7 12 7.4C13 5.7 14.7 4.5 16.7 4.5C19 4.5 21 6 21 8.8C21 12 19 15 12 20z",
        "clock": "M12 3a9 9 0 1 0 0.01 0z M12 7v5l3.5 2",
        "video": "M4 6h10a1.5 1.5 0 0 1 1.500 1.500v9a1.5 1.5 0 0 1-1.500 1.500H4a1.5 1.5 0 0 1-1.500-1.500v-9A1.500 1.500 0 0 1 4 6z M15.5 10.500l6-3.500v10l-6-3.500",
        "shot": "M3 8V5a2 2 0 0 1 2-2h3 M16 3h3a2 2 0 0 1 2 2v3 M21 16v3a2 2 0 0 1-2 2h-3 M8 21H5a2 2 0 0 1-2-2v-3",
        "album": "M3 6a2 2 0 0 1 2-2h4l2 2h8a2 2 0 0 1 2 2v9a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2z",
        "trash": "M4 7h16 M9 7V4h6v3 M6 7l1 13h10l1-13 M10 11v5 M14 11v5",
        "back": "M15 5l-7 7l7 7", "next": "M9 5l7 7l-7 7",
        "minus": "M5 12h14", "plus": "M5 12h14 M12 5v14",
        "search": "M11 4a7 7 0 1 0 0.01 0z M16 16l4.500 4.500",
        "info": "M12 3a9 9 0 1 0 0.01 0z M12 11v5.500 M12 7.500v0.300",
        "share": "M21 3L2.500 10.500l7.500 3l3 7.500z M10 13.500L21 3",
        "edit": "M4 20l1-4.500L16 4.500l3.500 3.500L8.500 19z M14 6.500l3.500 3.500",
        "play": "M8 5l11 7l-11 7z",
        "full": "M4 9V4h5 M15 4h5v5 M20 15v5h-5 M9 20H4v-5", "unfull": "M9 4v5H4 M20 9h-5V4 M15 20v-5h5 M4 15h5v5", "pause": "M8 5v14 M16 5v14",
        "sound": "M4 9h3l5-4v14l-5-4H4z M16 9a4.500 4.500 0 0 1 0 6 M18.500 6.500a8 8 0 0 1 0 11", "mute": "M4 9h3l5-4v14l-5-4H4z M16 9.500l5 5 M21 9.500l-5 5",
        "open": "M14 4h6v6 M20 4l-9 9 M10 5H5a1 1 0 0 0-1 1v13a1 1 0 0 0 1 1h13a1 1 0 0 0 1-1v-5",
        "restore": "M4 9h10a6 6 0 0 1 0 12H9 M8 5L4 9l4 4"
    })
    component Glifo: Item {
        id: gl
        property string name: ""
        property color tinta: g.ink
        property bool lleno: false
        width: 18; height: 18
        Shape {
            width: 24; height: 24; scale: parent.width / 24; transformOrigin: Item.TopLeft
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: gl.tinta; strokeWidth: 1.8
                fillColor: gl.lleno ? gl.tinta : "transparent"
                capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin
                PathSvg { path: g.glyphs[gl.name] || "" }
            }
        }
    }
    component Capsula: Rectangle {
        property bool isGlass: true
        property bool sobreFoto: false
        height: 38; radius: 19
        color: sobreFoto ? "#99222226" : Qt.alpha(Kirigami.Theme.backgroundColor, 0.74)
        border.width: 1; border.color: sobreFoto ? "#30ffffff" : Qt.alpha(g.ink, 0.14)
        LiquidRim { radius: parent.radius }
        MouseArea { anchors.fill: parent; z: -1 }
    }
    component Boton: Rectangle {
        property string icono: ""
        property string texto: ""
        property color tinta: g.ink
        property bool activo: false
        property bool lleno: false
        signal pulsado()
        width: texto === "" ? 34 : fila.implicitWidth + 24; height: 32; radius: 16
        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
        color: activo ? g.accent : Qt.alpha(tinta, m.containsMouse ? 0.16 : 0)
        scale: m.pressed ? 0.9 : 1
        Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.04, 0, 0.08, 0.222, 0.12, 0.422, 0.173, 0.688, 0.227, 0.909, 0.28, 1.006, 0.347, 1.128, 0.413, 1.1, 0.48, 1.07, 0.56, 1.034, 0.64, 1, 0.72, 0.993, 0.813, 0.986, 0.907, 1, 1, 1] } }
        Behavior on color { ColorAnimation { duration: 140 } }
        Row {
            id: fila; anchors.centerIn: parent; spacing: 6
            Glifo { visible: parent.parent.icono !== ""; name: parent.parent.icono; tinta: parent.parent.activo ? "white" : parent.parent.tinta; lleno: parent.parent.lleno }
            Text { visible: text !== ""; text: parent.parent.texto; color: parent.parent.activo ? "white" : parent.parent.tinta; font.pixelSize: 13; font.weight: Font.DemiBold; anchors.verticalCenter: parent.verticalCenter }
        }
        MouseArea { id: m; anchors.fill: parent; hoverEnabled: true; onClicked: parent.pulsado() }
    }
    component Foto: Image {
        fillMode: Image.PreserveAspectCrop
        sourceSize: Qt.size(400, 400)
        asynchronous: true
        autoTransform: true
        opacity: status === Image.Ready ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 220 } }
    }
    component Rueda: MouseArea {
        id: wheel
        property var view: null
        property bool zoomable: false
        property real goal: 0
        property real zoomed: 0
        acceptedButtons: Qt.NoButton
        function clamp(y) {
            var lo = view.originY - view.topMargin
            return Math.max(lo, Math.min(y, Math.max(lo, view.originY + view.contentHeight + view.bottomMargin - view.height)))
        }
        NumberAnimation { id: glide; target: wheel.view; property: "contentY"; duration: 260; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.32, 0.72, 0, 1, 1, 1] }
        onWheel: (w) => {
            if (w.modifiers & Qt.ControlModifier) {
                if (!zoomable) return
                zoomed += w.angleDelta.y || w.pixelDelta.y * 4
                if (Math.abs(zoomed) >= 120) { g.zoomStep = Math.max(0, Math.min(g.sizes.length - 1, g.zoomStep + (zoomed > 0 ? 1 : -1))); zoomed = 0 }
                return
            }
            view.cancelFlick()
            if (w.pixelDelta.y !== 0) { glide.stop(); view.contentY = clamp(view.contentY - w.pixelDelta.y * 1.6); return }
            goal = clamp((glide.running ? goal : view.contentY) - w.angleDelta.y / 120 * 190)
            glide.stop(); glide.from = view.contentY; glide.to = goal; glide.start()
        }
    }
    component Borde: MouseArea {
        property int lados: 0
        onPressed: g.startSystemResize(lados)
    }

    // ---------- ventana ----------
    Item {
        id: sheet
        width: parent.width; height: parent.height
        opacity: Math.min(1, g.reveal * 1.5)
        scale: 0.9 + 0.1 * g.reveal
    Item {
        id: backdrop
        anchors.fill: parent
        Rectangle {
            property bool isGlass: true
            anchors.fill: parent; radius: g.cuadrada ? 0 : 26
            color: Qt.alpha(Kirigami.Theme.backgroundColor, 0.80)
            // maximizada no lleva filo: en la orilla de la pantalla parecía una franja del fondo
            border.width: g.cuadrada ? 0 : 1; border.color: Qt.alpha(g.ink, 0.12)
            LiquidRim { radius: parent.radius; visible: !g.cuadrada }
        }
    }
    Item {
        id: keys
        anchors.fill: parent
        focus: true
        Keys.onPressed: (e) => {
            var k = e.key
            if (k === Qt.Key_Escape) {
                if (g.full) g.setFull(false)
                else if (g.playing) g.playing = false
                else if (g.at >= 0) g.back()
                else if (g.picking) { g.picking = false; g.picked = ({}); g.pickedCount = 0 }
                else g.dismiss()
            }
            else if (k === Qt.Key_Left) g.step(-1)
            else if (k === Qt.Key_Right) g.step(1)
            else if (k === Qt.Key_Space && g.at >= 0) { if (viewer.video && video.item) video.item.toggle(); else g.playing = !g.playing }
            else if (k === Qt.Key_M && g.at >= 0 && viewer.video) g.videoMuted = !g.videoMuted
            else if (k === Qt.Key_F11 && g.at >= 0 && viewer.video) g.setFull(!g.full)
            else if (k === Qt.Key_Delete && !g.inTrash) g.remove()
            else if (k === Qt.Key_F && g.at >= 0 && !g.inTrash) g.favorite()
            else return
            e.accepted = true
        }

        // ---------- barra lateral ----------
        Rectangle {
            id: side
            x: 8; y: 8; width: 212; height: parent.height - 16; radius: 20
            color: Qt.alpha(g.ink, 0.06); border.width: 1; border.color: Qt.alpha(g.ink, 0.10)
            LiquidRim { radius: parent.radius; k: 0.6 }
            MouseArea { anchors.fill: parent; onPressed: g.startSystemMove() }
            Flickable {
                x: 8; y: 42; width: parent.width - 16; height: parent.height - 50; clip: true
                contentHeight: menu.height; boundsBehavior: Flickable.StopAtBounds
                Column {
                    id: menu
                    width: parent.width; spacing: 2
                    Repeater {
                        model: [["", "Fotos"], ["todas", "Biblioteca", "library"],
                                ["", "Recopilaciones"], ["fav", "Favoritas", "heart"], ["recientes", "Recientes", "clock"],
                                ["videos", "Videos", "video"], ["capturas", "Capturas", "shot"], ["papelera", "Eliminadas", "trash"],
                                ["", "Álbumes"], ["albumes", "Todos los álbumes", "album"]]
                                   .concat(g.albums.map(function (a) { return ["album:" + a.name, a.name, "album"] }))
                        delegate: Rectangle {
                            id: item
                            required property var modelData
                            required property int index
                            readonly property bool head: modelData[0] === ""
                            readonly property bool on: !head && g.section === modelData[0]
                            width: menu.width; height: head ? (index === 0 ? 30 : 34) : 30; radius: 10
                            color: on ? g.accent : Qt.alpha(g.ink, !head && im.containsMouse ? 0.09 : 0)
                            Behavior on color { ColorAnimation { duration: 180 } }
                            Text {
                                visible: item.head
                                x: 8; anchors.bottom: parent.bottom; anchors.bottomMargin: 4
                                text: item.modelData[1]; color: item.index === 0 ? g.ink : g.soft
                                font.pixelSize: item.index === 0 ? 20 : 11; font.weight: Font.Bold
                            }
                            Glifo { visible: !item.head; x: 10; anchors.verticalCenter: parent.verticalCenter; width: 16; height: 16; name: item.modelData[2] || ""; tinta: item.on ? "white" : g.accent }
                            Text { visible: !item.head; x: 34; width: parent.width - 40; anchors.verticalCenter: parent.verticalCenter; elide: Text.ElideRight; text: item.head ? "" : item.modelData[1]; color: item.on ? "white" : g.ink; font.pixelSize: 13 }
                            MouseArea { id: im; anchors.fill: parent; enabled: !item.head; hoverEnabled: true; onClicked: g.go(item.modelData[0]) }
                        }
                    }
                }
            }
        }

        // ---------- contenido ----------
        Item {
            id: content
            x: side.width + 16; y: 8; width: parent.width - x - 8; height: parent.height - 16
            clip: true

            NumberAnimation { id: enter; target: views; property: "opacity"; from: 0; to: 1; duration: 300 }
            MouseArea { id: hueco; anchors.fill: parent; acceptedButtons: Qt.RightButton; onClicked: (m) => g.menuGeneral(hueco, m) }
            Item {
                id: views
                anchors.fill: parent

                // todas las fotos, de borde a borde
                GridView {
                    id: grid
                    anchors.fill: parent
                    visible: !g.showCards
                    topMargin: 62; bottomMargin: 58
                    readonly property int columns: Math.max(2, Math.floor(width / g.sizes[g.zoomStep]))
                    cellWidth: Math.floor(width / columns); cellHeight: cellWidth
                    boundsBehavior: Flickable.DragAndOvershootBounds
                    cacheBuffer: 1400
                    reuseItems: true
                    delegate: Item {
                        id: tile
                        required property var modelData
                        required property int index
                        readonly property bool on: g.picked[modelData.p] === true
                        width: grid.cellWidth; height: grid.cellHeight
                        Rectangle {
                            id: face
                            anchors.fill: parent; anchors.margins: 1
                            radius: g.zoomStep > 2 ? 6 : 3
                            color: Qt.alpha(g.ink, 0.08); clip: true
                            scale: tm.pressed ? 0.95 : 1
                            Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.04, 0, 0.08, 0.222, 0.12, 0.422, 0.173, 0.688, 0.227, 0.909, 0.28, 1.006, 0.347, 1.128, 0.413, 1.1, 0.48, 1.07, 0.56, 1.034, 0.64, 1, 0.72, 0.993, 0.813, 0.986, 0.907, 1, 1, 1] } }
                            Foto {
                                anchors.fill: parent; source: g.thumb(tile.modelData)
                                scale: tm.containsMouse ? 1.05 : 1
                                Behavior on scale { NumberAnimation { duration: 310; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.04, 0, 0.08, 0.137, 0.12, 0.274, 0.173, 0.456, 0.227, 0.639, 0.28, 0.759, 0.347, 0.909, 0.413, 0.974, 0.48, 1.002, 0.56, 1.037, 0.64, 1.026, 0.72, 1.019, 0.813, 1.012, 0.907, 1, 1, 1] } }
                            }
                            Glifo { visible: tile.modelData.v === true; x: parent.width - 22; y: parent.height - 22; width: 16; height: 16; name: "play"; tinta: "white"; lleno: true }
                            Glifo { visible: tile.modelData.f === true; x: 6; y: parent.height - 22; width: 16; height: 16; name: "heart"; tinta: "white"; lleno: true }
                            Rectangle { anchors.fill: parent; color: "white"; opacity: tile.on ? 0.28 : 0 }
                            Rectangle {
                                visible: g.picking || g.inTrash
                                x: parent.width - 28; y: 6; width: 22; height: 22; radius: 11
                                color: tile.on ? g.accent : "#55000000"; border.width: 2; border.color: "white"
                                scale: tile.on ? 1 : 0.85
                                Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.04, 0, 0.08, 0.222, 0.12, 0.422, 0.173, 0.688, 0.227, 0.909, 0.28, 1.006, 0.347, 1.128, 0.413, 1.1, 0.48, 1.07, 0.56, 1.034, 0.64, 1, 0.72, 0.993, 0.813, 0.986, 0.907, 1, 1, 1] } }
                                Text { anchors.centerIn: parent; visible: tile.on; text: "\u2713"; color: "white"; font.pixelSize: 13; font.weight: Font.Bold }
                            }
                        }
                        MouseArea {
                            id: tm; anchors.fill: parent; hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            onClicked: (m) => {
                                if (m.button === Qt.RightButton) { g.menuFoto(tm, m, tile.modelData, tile.index, face); return }
                                if (g.picking || g.inTrash || (m.modifiers & Qt.ControlModifier)) { g.picking = !g.inTrash; g.pick(tile.modelData.p) }
                                else g.open(tile.index, face)
                            }
                            onPressAndHold: { g.picking = !g.inTrash; g.pick(tile.modelData.p) }
                        }
                    }
                }

                Rueda { anchors.fill: grid; view: grid; visible: grid.visible; zoomable: true }

                // años, meses y álbumes
                GridView {
                    id: cardsView
                    anchors.fill: parent; anchors.leftMargin: 4
                    visible: g.showCards
                    topMargin: 62; bottomMargin: 58
                    readonly property int columns: Math.max(2, Math.floor(width / (g.section === "albumes" ? 210 : (g.mode === "anos" ? 420 : 300))))
                    cellWidth: Math.floor(width / columns)
                    cellHeight: g.section === "albumes" ? cellWidth + 34 : Math.round(cellWidth * 0.66)
                    delegate: Item {
                        id: card
                        required property var modelData
                        readonly property bool album: g.section === "albumes"
                        width: cardsView.cellWidth; height: cardsView.cellHeight
                        Item {
                            anchors.fill: parent; anchors.margins: 6
                            scale: cm.pressed ? 0.96 : (cm.containsMouse ? 1.02 : 1)
                            Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.04, 0, 0.08, 0.222, 0.12, 0.422, 0.173, 0.688, 0.227, 0.909, 0.28, 1.006, 0.347, 1.128, 0.413, 1.1, 0.48, 1.07, 0.56, 1.034, 0.64, 1, 0.72, 0.993, 0.813, 0.986, 0.907, 1, 1, 1] } }
                            Rectangle {
                                id: cover
                                width: parent.width; height: card.album ? width : parent.height
                                radius: 18; color: Qt.alpha(g.ink, 0.08); clip: true
                                Foto { anchors.fill: parent; source: g.thumb(card.modelData.cover); sourceSize: Qt.size(800, 800) }
                                Rectangle {
                                    visible: !card.album
                                    anchors.bottom: parent.bottom; width: parent.width; height: 70
                                    gradient: Gradient { GradientStop { position: 0; color: "#00000000" } GradientStop { position: 1; color: "#b0000000" } }
                                }
                                Text { visible: !card.album; x: 16; anchors.bottom: parent.bottom; anchors.bottomMargin: 12; text: card.modelData.title; color: "white"; font.pixelSize: 19; font.weight: Font.Bold }
                                Text { visible: !card.album; anchors.right: parent.right; anchors.rightMargin: 16; anchors.bottom: parent.bottom; anchors.bottomMargin: 15; text: card.modelData.count; color: "#d0ffffff"; font.pixelSize: 12 }
                            }
                            Text { visible: card.album; y: cover.height + 6; width: parent.width; elide: Text.ElideRight; text: card.modelData.title; color: g.ink; font.pixelSize: 13; font.weight: Font.DemiBold }
                            Text { visible: card.album; y: cover.height + 23; text: card.modelData.count; color: g.soft; font.pixelSize: 11 }
                        }
                        MouseArea {
                            id: cm; anchors.fill: parent; hoverEnabled: true
                            onClicked: {
                                if (card.album) g.go("album:" + card.modelData.name)
                                else g.setMode(g.mode === "anos" ? "meses" : "todas", card.modelData.first)
                            }
                        }
                    }
                }
            }

            Rueda { anchors.fill: parent; view: cardsView; visible: g.showCards }

            Column {
                anchors.centerIn: parent; spacing: 10
                visible: !g.shown.length && !g.showCards || g.showCards && !g.cards.length
                Glifo { anchors.horizontalCenter: parent.horizontalCenter; width: 52; height: 52; name: g.inTrash ? "trash" : "library"; tinta: g.soft }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter; color: g.soft; font.pixelSize: 14
                    text: g.loading ? "Cargando…" : (g.search !== "" ? "Sin resultados" : (g.section === "fav" ? "Aún no tienes favoritas" : (g.inTrash ? "No hay nada eliminado" : "No hay fotos aquí")))
                }
            }

            // velo para que los controles se lean sobre las fotos
            Rectangle {
                width: parent.width; height: 74
                gradient: Gradient {
                    GradientStop { position: 0; color: Qt.alpha(Kirigami.Theme.backgroundColor, 0.85) }
                    GradientStop { position: 1; color: Qt.alpha(Kirigami.Theme.backgroundColor, 0) }
                }
                MouseArea { anchors.fill: parent; onPressed: g.startSystemMove() }
            }
            // título y fechas a la vista
            Column {
                x: 12; y: 10; spacing: 0
                Text {
                    text: g.section === "todas" ? "Biblioteca" : (g.section.indexOf("album:") === 0 ? g.section.slice(6) : ({ fav: "Favoritas", recientes: "Recientes", videos: "Videos", capturas: "Capturas", albumes: "Álbumes", papelera: "Eliminadas" })[g.section])
                    color: g.ink; font.pixelSize: 20; font.weight: Font.Bold
                    width: Math.min(implicitWidth, content.width - tools.width - 36); elide: Text.ElideRight
                }
                Text {
                    color: g.soft; font.pixelSize: 12
                    text: {
                        if (g.picking) return g.pickedCount === 1 ? "1 seleccionada" : g.pickedCount + " seleccionadas"
                        if (g.showCards || !g.shown.length) return g.showCards ? "" : "0 elementos"
                        var top = grid.indexAt(grid.contentX + 5, grid.contentY + 70), bottom = grid.indexAt(grid.contentX + 5, grid.contentY + grid.height - 70)
                        var a = g.shown[Math.max(0, top)], b = g.shown[bottom < 0 ? g.shown.length - 1 : bottom]
                        if (!a || !b) return ""
                        var x = g.fecha(a, "d MMM yyyy"), y = g.fecha(b, "d MMM yyyy")
                        return x === y ? x : x + " – " + y
                    }
                }
            }
            Row {
                id: tools
                anchors.right: parent.right; anchors.rightMargin: 8; y: 10; spacing: 8
                Capsula {
                    width: zr.width + 8; visible: !g.showCards
                    Row { id: zr; anchors.centerIn: parent; height: parent.height
                        Boton { icono: "minus"; onPulsado: g.zoomStep = Math.max(0, g.zoomStep - 1) }
                        Boton { icono: "plus"; onPulsado: g.zoomStep = Math.min(g.sizes.length - 1, g.zoomStep + 1) }
                    }
                }
                Capsula {
                    width: 170
                    Glifo { x: 12; anchors.verticalCenter: parent.verticalCenter; width: 15; height: 15; name: "search"; tinta: g.soft }
                    TextInput {
                        id: field
                        x: 34; width: parent.width - 44; anchors.verticalCenter: parent.verticalCenter
                        color: g.ink; font.pixelSize: 13; clip: true; selectByMouse: true
                        onTextEdited: { g.search = text; g.rebuild(false) }
                        Keys.onEscapePressed: { text = ""; g.search = ""; g.rebuild(false); keys.forceActiveFocus() }
                        Text { visible: !field.text && !field.activeFocus; text: "Buscar"; color: g.soft; font.pixelSize: 13 }
                    }
                }
                Capsula {
                    width: sel.width + 8; visible: !g.showCards && !g.inTrash
                    Row { id: sel; anchors.centerIn: parent; height: parent.height
                        Boton { texto: g.picking ? "Listo" : "Seleccionar"; activo: g.picking; onPulsado: { g.picking = !g.picking; g.picked = ({}); g.pickedCount = 0 } }
                    }
                }
            }

            // Años · Meses · Todas
            Capsula {
                anchors.horizontalCenter: parent.horizontalCenter
                y: parent.height - height - 10
                width: 252
                visible: g.section === "todas" && !g.picking && g.search === ""
                Rectangle {
                    x: 4 + 82 * ["anos", "meses", "todas"].indexOf(g.mode); y: 4; width: 80; height: 30; radius: 15
                    color: Qt.alpha(g.ink, 0.16)
                    Behavior on x { NumberAnimation { duration: 320; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.04, 0, 0.08, 0.137, 0.12, 0.274, 0.173, 0.456, 0.227, 0.639, 0.28, 0.759, 0.347, 0.909, 0.413, 0.974, 0.48, 1.002, 0.56, 1.037, 0.64, 1.026, 0.72, 1.019, 0.813, 1.012, 0.907, 1, 1, 1] } }
                }
                Repeater {
                    model: [["anos", "Años"], ["meses", "Meses"], ["todas", "Todas"]]
                    Text {
                        required property var modelData
                        required property int index
                        x: 4 + 82 * index; width: 80; height: 38; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                        text: modelData[1]; color: g.ink; font.pixelSize: 13; font.weight: g.mode === modelData[0] ? Font.Bold : Font.Normal
                        MouseArea { anchors.fill: parent; onClicked: g.setMode(parent.modelData[0]) }
                    }
                }
            }
            // acciones sobre lo seleccionado
            Capsula {
                anchors.horizontalCenter: parent.horizontalCenter
                y: parent.height - (g.pickedCount > 0 ? height + 10 : -10)
                Behavior on y { NumberAnimation { duration: 320; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.04, 0, 0.08, 0.137, 0.12, 0.274, 0.173, 0.456, 0.227, 0.639, 0.28, 0.759, 0.347, 0.909, 0.413, 0.974, 0.48, 1.002, 0.56, 1.037, 0.64, 1.026, 0.72, 1.019, 0.813, 1.012, 0.907, 1, 1, 1] } }
                visible: y < parent.height
                width: acts.width + 12
                Row {
                    id: acts; anchors.centerIn: parent; height: parent.height; spacing: 4
                    Boton { visible: !g.inTrash; icono: "heart"; texto: "Favorita"; onPulsado: g.favorite() }
                    Boton { visible: !g.inTrash; icono: "share"; texto: "IslaDrop"; onPulsado: g.share() }
                    Boton { visible: !g.inTrash; icono: "trash"; texto: g.sure ? "¿Borrar " + g.pickedCount + "?" : "Borrar"; tinta: "#ff6961"; onPulsado: g.remove() }
                    Boton { visible: g.inTrash; icono: "restore"; texto: "Restaurar"; onPulsado: g.restore() }
                }
            }
        }

        // ---------- semáforo (izquierda o derecha, según tus ajustes) ----------
        Row {
            readonly property bool derecha: !!(g.host && g.host.prefs && g.host.prefs.botones === "derecha")
            x: derecha ? parent.width - width - 22 : 22
            y: derecha ? 26 : 22
            spacing: 8
            onDerechaChanged: tools.anchors.rightMargin = derecha ? 78 : 8
            Component.onCompleted: tools.anchors.rightMargin = derecha ? 78 : 8
            // como en las demás apps: el símbolo aparece al pasar el cursor por el grupo
            HoverHandler { id: semaforo }
            Repeater {
                model: parent.derecha ? [1, 2, 0] : [0, 1, 2]
                Rectangle {
                    required property int modelData
                    width: 13; height: 13; radius: 6.5; color: ["#ff5f57", "#febc2e", "#28c840"][modelData]
                    Canvas {
                        anchors.fill: parent
                        visible: semaforo.hovered
                        onPaint: {
                            var c = getContext("2d"), m = width / 2, k = parent.modelData
                            c.reset()
                            c.strokeStyle = c.fillStyle = "rgba(0,0,0,0.55)"
                            c.lineWidth = 1.2; c.lineCap = "round"
                            if (k === 0) {
                                c.beginPath(); c.moveTo(m - 2.6, m - 2.6); c.lineTo(m + 2.6, m + 2.6)
                                c.moveTo(m + 2.6, m - 2.6); c.lineTo(m - 2.6, m + 2.6); c.stroke()
                            } else if (k === 1) {
                                c.beginPath(); c.moveTo(m - 3, m); c.lineTo(m + 3, m); c.stroke()
                            } else {
                                c.beginPath(); c.moveTo(m - 3.2, m + 0.2); c.lineTo(m - 3.2, m - 3.2); c.lineTo(m + 0.2, m - 3.2); c.closePath(); c.fill()
                                c.beginPath(); c.moveTo(m + 3.2, m - 0.2); c.lineTo(m + 3.2, m + 3.2); c.lineTo(m - 0.2, m + 3.2); c.closePath(); c.fill()
                            }
                        }
                    }
                    MouseArea {
                        anchors.fill: parent; anchors.margins: -4
                        onClicked: {
                            if (parent.modelData === 0) g.dismiss()
                            else if (parent.modelData === 1) g.showMinimized()
                            else if (g.visibility === Window.Maximized) g.showNormal()
                            else g.showMaximized()
                        }
                    }
                }
            }
        }

        // ---------- visor ----------
        Item {
            id: viewer
            anchors.fill: parent
            visible: g.current !== null
            property rect from: Qt.rect(width / 2, height / 2, 10, 10)
            property real p: 1                 // 0 = miniatura, 1 = ventana completa
            readonly property bool video: g.current !== null && g.current.v === true
            NumberAnimation { id: opening; target: viewer; property: "p"; from: 0; to: 1; duration: 420; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.32, 0.72, 0, 1, 1, 1] }
            SequentialAnimation {
                id: returning
                NumberAnimation { target: viewer; property: "p"; from: 1; to: 0; duration: 340; easing.type: Easing.InOutCubic }
                ScriptAction { script: { g.at = -1; viewer.p = 1 } }
            }
            Rectangle { anchors.fill: parent; radius: g.cuadrada ? 0 : 26; color: g.full ? "black" : "#0b0b0d"; opacity: viewer.p }
            // Qt repite el aviso en cada fotograma aunque el ratón esté quieto: solo cuenta si se movió
            HoverHandler {
                property point last
                onPointChanged: {
                    var at = point.position
                    if (Math.abs(at.x - last.x) + Math.abs(at.y - last.y) < 2) return
                    last = at
                    if (viewer.video) g.wake()
                }
            }
            Connections { target: video.item; ignoreUnknownSignals: true; function onPlayingChanged() { g.wake() } }
            MouseArea { anchors.fill: parent; onWheel: (w) => zoom.scale = Math.max(1, Math.min(6, zoom.scale * (w.angleDelta.y > 0 ? 1.15 : 1 / 1.15))) }
            Item {
                id: stageArea
                readonly property real arriba: g.full ? 0 : (g.playing ? 8 : 60)
                readonly property real abajo: g.full ? 0 : (g.playing ? 8 : 78)
                property real lado: g.full ? 0 : (g.info ? 268 : 8)
                Behavior on lado { enabled: !g.full; NumberAnimation { duration: 340; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.04, 0, 0.08, 0.137, 0.12, 0.274, 0.173, 0.456, 0.227, 0.639, 0.28, 0.759, 0.347, 0.909, 0.413, 0.974, 0.48, 1.002, 0.56, 1.037, 0.64, 1.026, 0.72, 1.019, 0.813, 1.012, 0.907, 1, 1, 1] } }
                x: viewer.from.x * (1 - viewer.p) + (g.full ? 0 : 8) * viewer.p
                y: viewer.from.y * (1 - viewer.p) + arriba * viewer.p
                width: viewer.from.width + (viewer.width - (g.full ? 0 : 8) - lado - viewer.from.width) * viewer.p
                height: viewer.from.height + (viewer.height - arriba - abajo - viewer.from.height) * viewer.p
                clip: true
                Item {
                    id: zoom
                    width: parent.width; height: parent.height
                    onScaleChanged: if (scale <= 1) { x = 0; y = 0 }
                    Image {
                        id: big
                        anchors.fill: parent
                        source: g.current ? g.thumb(g.current) : ""
                        sourceSize.width: 2400
                        fillMode: Image.PreserveAspectFit
                        asynchronous: true
                        autoTransform: true
                        transform: Translate { id: shift }
                        NumberAnimation { id: slide; target: shift; property: "x"; to: 0; duration: 380; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.04, 0, 0.08, 0.137, 0.12, 0.274, 0.173, 0.456, 0.227, 0.639, 0.28, 0.759, 0.347, 0.909, 0.413, 0.974, 0.48, 1.002, 0.56, 1.037, 0.64, 1.026, 0.72, 1.019, 0.813, 1.012, 0.907, 1, 1, 1] }
                    }
                    MouseArea {
                        anchors.fill: parent
                        drag.target: zoom.scale > 1 ? zoom : null
                        onClicked: if (viewer.video && video.item) video.item.toggle()
                        onDoubleClicked: if (!viewer.video) zoom.scale = zoom.scale > 1 ? 1 : 2.5
                        onWheel: (w) => zoom.scale = Math.max(1, Math.min(6, zoom.scale * (w.angleDelta.y > 0 ? 1.15 : 1 / 1.15)))
                    }
                }
                // los videos se ven aquí mismo
                Loader {
                    id: video
                    anchors.fill: parent
                    active: viewer.video && g.visible
                    source: "VideoView.qml"
                    onLoaded: {
                        item.source = Qt.binding(function () { return viewer.video ? g.url(g.current.p) : "" })
                        item.muted = Qt.binding(function () { return g.videoMuted })
                        item.finished.connect(function () { if (g.playing) { if (g.at >= g.shown.length - 1) g.at = 0; else g.step(1) } })
                    }
                }
                MouseArea {
                    anchors.fill: parent; enabled: viewer.video && video.item !== null
                    cursorShape: g.full && g.idle ? Qt.BlankCursor : Qt.ArrowCursor
                    onClicked: video.item.toggle()
                    onDoubleClicked: { video.item.toggle(); g.setFull(!g.full) }   // el primer clic ya pausó
                }
                Rectangle {
                    anchors.centerIn: parent; width: 68; height: 68; radius: 34; color: "#99000000"; border.width: 1; border.color: "#60ffffff"
                    visible: viewer.video && video.item !== null && !video.item.playing && video.item.error === ""
                    Glifo { anchors.centerIn: parent; anchors.horizontalCenterOffset: 2; width: 30; height: 30; name: "play"; tinta: "white"; lleno: true }
                }
                // sin QtMultimedia o sin el códec: queda el reproductor del sistema
                Column {
                    anchors.centerIn: parent; spacing: 10
                    visible: viewer.video && (video.status === Loader.Error || (video.item !== null && video.item.error !== ""))
                    Text { anchors.horizontalCenter: parent.horizontalCenter; color: "white"; font.pixelSize: 14; text: video.status === Loader.Error ? "Falta QtMultimedia para ver videos aquí" : "No se puede reproducir este video aquí" }
                    Capsula { sobreFoto: true; anchors.horizontalCenter: parent.horizontalCenter; width: other.width + 8
                        Row { id: other; anchors.centerIn: parent; height: parent.height
                            Boton { icono: "open"; texto: "Abrir en el reproductor"; tinta: "white"; onPulsado: g.run("xdg-open " + g.q(g.current.p)) }
                        }
                    }
                }
                // controles
                Capsula {
                    id: controls
                    sobreFoto: true
                    color: "#66222226"
                    visible: viewer.video && video.item !== null && video.item.error === "" && viewer.p > 0.99 && opacity > 0.01
                    opacity: g.idle && !overControls.hovered && video.item && video.item.playing ? 0 : 1
                    HoverHandler { id: overControls }
                    // desenfoque del video que queda detrás: el de KWin solo alcanza lo que hay tras la ventana
                    ShaderEffectSource {
                        id: under
                        anchors.fill: parent; visible: false
                        sourceItem: controls.visible ? video : null
                        sourceRect: Qt.rect(controls.x, controls.y, controls.width, controls.height)
                        textureSize: Qt.size(Math.max(1, controls.width / 3), Math.max(1, controls.height / 3))
                    }
                    Rectangle { id: pill; anchors.fill: parent; radius: controls.radius; visible: false; layer.enabled: true }
                    MultiEffect {
                        z: -2; anchors.fill: parent; source: under
                        autoPaddingEnabled: false
                        blurEnabled: true; blur: 1; blurMax: 32; saturation: 0.25
                        maskEnabled: true; maskSource: pill; maskThresholdMin: 0.5; maskSpreadAtMin: 1
                    }
                    Behavior on opacity { NumberAnimation { duration: 250 } }
                    anchors.horizontalCenter: parent.horizontalCenter; y: parent.height - height - 10
                    width: Math.min(520, parent.width - 24)
                    Row {
                        id: ctl; x: 4; height: parent.height; spacing: 8
                        Boton { icono: video.item && video.item.playing ? "pause" : "play"; lleno: !(video.item && video.item.playing); tinta: "white"; onPulsado: video.item.toggle() }
                        Text { anchors.verticalCenter: parent.verticalCenter; color: "white"; font.pixelSize: 11; text: video.item ? g.clock(video.item.position) : "" }
                    }
                    Item {
                        anchors.left: ctl.right; anchors.leftMargin: 10; anchors.right: tail.left; anchors.rightMargin: 10; height: parent.height
                        readonly property real f: video.item && video.item.duration > 0 ? video.item.position / video.item.duration : 0
                        Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 5; radius: 2.5; color: "#40ffffff"
                            Rectangle { width: parent.width * parent.parent.f; height: 5; radius: 2.5; color: "white" }
                        }
                        Rectangle { x: parent.width * parent.f - 6; anchors.verticalCenter: parent.verticalCenter; width: 12; height: 12; radius: 6; color: "white" }
                        MouseArea {
                            anchors.fill: parent; preventStealing: true
                            onPressed: (m) => video.item.seek(m.x / width)
                            onPositionChanged: (m) => video.item.seek(m.x / width)
                        }
                    }
                    Row {
                        id: tail; anchors.right: parent.right; anchors.rightMargin: 4; height: parent.height; spacing: 4
                        Text { anchors.verticalCenter: parent.verticalCenter; color: "#b0ffffff"; font.pixelSize: 11; text: video.item ? g.clock(video.item.duration) : "" }
                        Boton { icono: g.videoMuted ? "mute" : "sound"; tinta: "white"; onPulsado: g.videoMuted = !g.videoMuted }
                        Boton { icono: g.full ? "unfull" : "full"; tinta: "white"; onPulsado: g.setFull(!g.full) }
                    }
                }
            }

            Item {
                anchors.fill: parent
                opacity: g.playing || g.full ? 0 : viewer.p
                visible: opacity > 0.01
                Behavior on opacity { enabled: !opening.running && !returning.running; NumberAnimation { duration: 240 } }
                MouseArea { width: parent.width; height: 56; onPressed: g.startSystemMove() }
                Capsula {
                    sobreFoto: true; x: 14; y: 12; width: br.width + 8
                    Row { id: br; anchors.centerIn: parent; height: parent.height
                        Boton { icono: "back"; tinta: "white"; onPulsado: g.back() }
                    }
                }
                Column {
                    anchors.horizontalCenter: parent.horizontalCenter; y: 12
                    Text { anchors.horizontalCenter: parent.horizontalCenter; color: "white"; font.pixelSize: 14; font.weight: Font.Bold; text: g.current ? g.fecha(g.current, "d 'de' MMMM yyyy") : "" }
                    Text { anchors.horizontalCenter: parent.horizontalCenter; color: "#a0ffffff"; font.pixelSize: 11; text: g.current ? g.when(g.current).toLocaleTimeString(Qt.locale(), "h:mm ap") + "  ·  " + (g.at + 1) + " de " + g.shown.length : "" }
                }
                Capsula {
                    sobreFoto: true; anchors.right: parent.right; anchors.rightMargin: 14; y: 12; width: vr.width + 10
                    Row {
                        id: vr; anchors.centerIn: parent; height: parent.height; spacing: 2
                        Boton { icono: "info"; tinta: "white"; activo: g.info; onPulsado: g.info = !g.info }
                        Boton { visible: !g.inTrash; icono: "heart"; lleno: g.current !== null && g.current.f === true; tinta: lleno ? "#ff453a" : "white"; onPulsado: g.favorite() }
                        Boton { visible: !g.inTrash; icono: "share"; tinta: "white"; onPulsado: g.share() }
                        Boton { visible: !g.inTrash && !viewer.video; icono: "edit"; tinta: "white"; onPulsado: if (g.host) g.host.editImage(g.url(g.current.p)) }
                        Boton { icono: "open"; tinta: "white"; onPulsado: g.run("xdg-open " + g.q(g.current.p)) }
                        Boton { icono: "play"; tinta: "white"; onPulsado: { zoom.scale = 1; g.info = false; g.playing = true; keys.forceActiveFocus() } }
                        Boton { visible: !g.inTrash; icono: "trash"; texto: g.sure ? "¿Borrar?" : ""; tinta: "#ff6961"; onPulsado: g.remove() }
                        Boton { visible: g.inTrash; icono: "restore"; texto: "Restaurar"; tinta: "white"; onPulsado: g.restore() }
                    }
                }
                Repeater {
                    model: [-1, 1]
                    delegate: Capsula {
                        id: arrow
                        required property int modelData
                        sobreFoto: true; width: 38
                        x: modelData < 0 ? 16 : viewer.width - 54 - (g.info ? 260 : 0)
                        y: (viewer.height - height) / 2
                        visible: g.at + modelData >= 0 && g.at + modelData < g.shown.length
                        Item { anchors.centerIn: parent; width: 34; height: 32
                            Boton { icono: arrow.modelData < 0 ? "back" : "next"; tinta: "white"; onPulsado: g.step(arrow.modelData) }
                        }
                    }
                }
                // tira de miniaturas
                ListView {
                    id: strip
                    x: 14; width: parent.width - 28; height: 56; y: parent.height - 66
                    orientation: ListView.Horizontal; spacing: 3; clip: true
                    model: viewer.visible ? g.shown : []
                    currentIndex: g.at
                    highlightRangeMode: ListView.StrictlyEnforceRange
                    preferredHighlightBegin: width / 2 - 28; preferredHighlightEnd: width / 2 + 28
                    highlightMoveDuration: 260
                    onMovementEnded: if (currentIndex !== g.at) g.at = currentIndex
                    delegate: Item {
                        required property var modelData
                        required property int index
                        readonly property bool on: g.at === index
                        width: on ? 56 : 34; height: 56
                        Behavior on width { NumberAnimation { duration: 260; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.04, 0, 0.08, 0.137, 0.12, 0.274, 0.173, 0.456, 0.227, 0.639, 0.28, 0.759, 0.347, 0.909, 0.413, 0.974, 0.48, 1.002, 0.56, 1.037, 0.64, 1.026, 0.72, 1.019, 0.813, 1.012, 0.907, 1, 1, 1] } }
                        Rectangle {
                            anchors.fill: parent; anchors.topMargin: on ? 0 : 6; anchors.bottomMargin: on ? 0 : 6
                            radius: on ? 8 : 4; color: "#222226"; clip: true
                            Foto { anchors.fill: parent; source: g.thumb(modelData) }
                        }
                        MouseArea { anchors.fill: parent; onClicked: g.step(parent.index - g.at) }
                    }
                }
            }

            // información
            Capsula {
                sobreFoto: true
                y: 62; width: 250; height: details.height + 32; radius: 20
                x: g.info ? viewer.width - width - 14 : viewer.width + 10
                Behavior on x { NumberAnimation { duration: 340; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.04, 0, 0.08, 0.137, 0.12, 0.274, 0.173, 0.456, 0.227, 0.639, 0.28, 0.759, 0.347, 0.909, 0.413, 0.974, 0.48, 1.002, 0.56, 1.037, 0.64, 1.026, 0.72, 1.019, 0.813, 1.012, 0.907, 1, 1, 1] } }
                visible: x < viewer.width
                Image { id: probe; visible: false; asynchronous: true; autoTransform: true; source: g.info && g.current && !g.current.v ? g.url(g.current.p) : "" }
                Column {
                    id: details
                    x: 16; y: 16; width: parent.width - 32; spacing: 10
                    Repeater {
                        model: !g.current ? [] : [
                            ["Nombre", g.current.p.split("/").pop()],
                            ["Fecha", g.when(g.current).toLocaleString(Qt.locale("es_MX"), "d MMM yyyy, h:mm ap")],
                            ["Dimensiones", probe.status === Image.Ready ? probe.implicitWidth + " × " + probe.implicitHeight : "—"],
                            ["Tamaño", g.current.s > 1048576 ? (g.current.s / 1048576).toFixed(1) + " MB" : Math.max(1, Math.round(g.current.s / 1024)) + " KB"],
                            ["Carpeta", g.current.p.slice(0, g.current.p.lastIndexOf("/"))]]
                        Column {
                            required property var modelData
                            width: details.width
                            Text { text: modelData[0]; color: "#90ffffff"; font.pixelSize: 11; font.weight: Font.Bold }
                            Text { width: parent.width; text: modelData[1]; color: "white"; font.pixelSize: 13; wrapMode: Text.WrapAnywhere }
                        }
                    }
                }
            }
        }
    }

    }

    // cambiar el tamaño desde los bordes (la ventana no tiene marco)
    Borde { visible: !g.full; width: 5; height: parent.height - 40; y: 20; cursorShape: Qt.SizeHorCursor; lados: Qt.LeftEdge }
    Borde { visible: !g.full; width: 5; height: parent.height - 40; y: 20; x: parent.width - 5; cursorShape: Qt.SizeHorCursor; lados: Qt.RightEdge }
    Borde { visible: !g.full; height: 5; width: parent.width - 40; x: 20; cursorShape: Qt.SizeVerCursor; lados: Qt.TopEdge }
    Borde { visible: !g.full; height: 5; width: parent.width - 40; x: 20; y: parent.height - 5; cursorShape: Qt.SizeVerCursor; lados: Qt.BottomEdge }
    Borde { visible: !g.full; width: 16; height: 16; x: parent.width - 16; y: parent.height - 16; cursorShape: Qt.SizeFDiagCursor; lados: Qt.RightEdge | Qt.BottomEdge }
    Borde { visible: !g.full; width: 16; height: 16; y: parent.height - 16; cursorShape: Qt.SizeBDiagCursor; lados: Qt.LeftEdge | Qt.BottomEdge }
    Isla.MenuIsla { id: menuIsla; oscuro: Kirigami.Theme.backgroundColor.hslLightness < 0.5; detras: sheet }
}
