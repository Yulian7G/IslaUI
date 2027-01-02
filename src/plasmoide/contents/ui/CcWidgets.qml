// Los widgets del centro de control, en el hueco del medio. Con «Editar» se arrastran (caen en la rejilla; uno
// sobre otro hace una pila), se quitan, cambian de forma y se añaden: los del escritorio y tres propios.
import QtQuick
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasma5support as P5Support
import "catalog.js" as Cat
import "rejilla.js" as Rej

Item {
    id: col
    property var host
    property bool appear: false
    property bool frosted: false
    property bool editing: false
    property real linea: 0              // a qué altura empiezan de fábrica
    readonly property color fg: Kirigami.Theme.textColor
    readonly property string scriptDir: Qt.resolvedUrl("../scripts").toString().replace("file://", "")
    readonly property bool hayClima: !!(host && host.wxTemp > -900)
    property var aparatos: []
    property var sys: null
    property var extra: null
    property var fotos: []
    property bool cargado: false
    property int rev: 0

    // los propios del centro de control
    readonly property var disponibles: [["ccCal", "Calendario grande"], ["ccWx", "Clima detallado"], ["ccDev", "Dispositivos"]].concat(Cat.kinds)
    // la rejilla: sus columnas coinciden con el acomodo de fábrica, que va centrado
    readonly property var rej: ({ ox: Rej.primera(width / 2 - (width >= 674 ? 337 : 165), Rej.PX), oy: Rej.primera(linea, Rej.PY), w: width, h: height })
    property var destino: null          // dónde caería lo que se arrastra: {x, y, w, h, apila}
    property int nacido: -1             // el que se acaba de sacar de una pila, y desde dónde sale volando
    property point nacidoDe

    function q(t) { return "'" + String(t).replace(/'/g, "'\\''") + "'" }
    function pila(i) { return JSON.parse(items.get(i).cards) }
    function tiene(kind) {
        var r = rev
        for (var i = 0; i < items.count; i++) if (pila(i).some(function (c) { return c.kind === kind })) return true
        return false
    }
    function correr(c) { orden.connectSource(c) }
    // las casillas ocupadas, menos la de "salvo"
    function cajas(salvo) {
        var out = []
        for (var i = 0; i < items.count; i++) {
            if (i === salvo) continue
            var c = pila(i), w = items.get(i), t = c[Math.min(w.at, c.length - 1)], m = Cat.size(t.kind, t.v)
            out.push({ i: i, x: Math.max(0, Math.min(width - m[0], width / 2 + w.px)), y: Math.max(0, Math.min(height - m[1], w.py)), w: m[0], h: m[1] })
        }
        return out
    }
    function guardar() {
        var out = []
        for (var i = 0; i < items.count; i++) { var w = items.get(i); out.push({ px: w.px, py: w.py, at: w.at, c: pila(i) }) }
        rev++
        correr("kwriteconfig6 --file dynamicislandrc --group ControlCenter --key widgets3 " + q(Qt.btoa(JSON.stringify(out))))
    }
    function nueva(cards, x, y, at) { items.append({ cards: JSON.stringify(cards), px: Math.round(x - width / 2), py: Math.round(y), at: at || 0 }) }
    // sin nada guardado: centrados, en dos columnas si caben
    function deFabrica() {
        var dos = width >= 674
        function w(kind, x, y) { return { px: x, py: linea + y, at: 0, c: [{ kind: kind, v: 0 }] } }
        return dos ? [w("ccCal", -337, 0), w("ccWx", 7, 0), w("ccDev", 7, 172)]
                   : [w("ccCal", -165, 0), w("ccWx", -165, 344), w("ccDev", -165, 516)]
    }
    function poner(lista) {
        items.clear()
        lista.forEach(function (w) {
            if (!w.c || !w.c.length) return
            items.append({ cards: JSON.stringify(w.c), px: Number(w.px) || 0, py: Number(w.py) || 0, at: Number(w.at) || 0 })
        })
        rev++
    }
    // primer hueco libre, empezando arriba y por el centro
    function anadir(kind) {
        var o = cajas(-1), i, m, p
        // en su forma normal o, si no cabe, en otra más chica
        for (i = 0; i < Cat.variants[kind].length; i++) {
            m = Cat.size(kind, i); p = Rej.libre(o, width / 2 - m[0] / 2, linea, m[0], m[1], rej)
            if (p) { nueva([{ kind: kind, v: i }], p.x, p.y); guardar(); return }
        }
        // sin sitio: encima de uno que mida igual
        for (i = 0; i < o.length; i++) {
            var una = Cat.fit([{ kind: kind, v: 0 }], o[i].w, o[i].h)
            if (!una) continue
            var c = pila(o[i].i)
            items.setProperty(o[i].i, "cards", JSON.stringify(c.concat(una))); items.setProperty(o[i].i, "at", c.length)
            guardar(); return
        }
    }
    // quita la tarjeta que se ve; la última se lleva su casilla
    function quitar(i) {
        var c = pila(i), at = Math.min(items.get(i).at, c.length - 1)
        c.splice(at, 1)
        if (!c.length) items.remove(i)
        else { items.setProperty(i, "cards", JSON.stringify(c)); items.setProperty(i, "at", 0) }
        guardar()
    }
    function separar(i) {
        var c = pila(i), at = Math.min(items.get(i).at, c.length - 1), una = c.splice(at, 1)[0]
        items.setProperty(i, "cards", JSON.stringify(c)); items.setProperty(i, "at", 0)
        var m = Cat.size(una.kind, una.v), o = cajas(-1), yo = o[i]
        var p = Rej.libre(o, yo.x, yo.y, m[0], m[1], rej)
        if (!p) { c.splice(at, 0, una); items.setProperty(i, "cards", JSON.stringify(c)); items.setProperty(i, "at", at); return }
        var de = piezas.itemAt(i)
        nacidoDe = Qt.point(de.x, de.y)
        de.ceder()
        nacido = items.count
        nueva([una], p.x, p.y)
        nacido = -1
        guardar()
    }
    function cambiarForma(i) {
        var c = pila(i), at = Math.min(items.get(i).at, c.length - 1), o = cajas(i), w = items.get(i), p = null, m
        // la siguiente forma que quepa
        for (var n = 0; n < Cat.variants[c[at].kind].length && !p; n++) {
            c[at].v = Cat.nextVariant(c[at].kind, c[at].v, c.length > 1)
            m = Cat.size(c[at].kind, c[at].v)
            p = Rej.libre(o, width / 2 + w.px, w.py, m[0], m[1], rej)
        }
        if (!p) return
        items.setProperty(i, "cards", JSON.stringify(c))
        items.setProperty(i, "px", Math.round(p.x - width / 2)); items.setProperty(i, "py", p.y)
        guardar()
    }
    // mientras se arrastra: dónde caería
    function apuntar(i, x, y) {
        var c = pila(i), t = c[Math.min(items.get(i).at, c.length - 1)], m = Cat.size(t.kind, t.v)
        var s = Rej.soltar(cajas(i), { x: x, y: y, w: m[0], h: m[1] }, rej)
        if (s.encima && Cat.fit(c, s.encima.w, s.encima.h)) destino = { x: s.encima.x, y: s.encima.y, w: s.encima.w, h: s.encima.h, apila: s.encima.i }
        else destino = s.sitio ? { x: s.sitio.x, y: s.sitio.y, w: m[0], h: m[1], apila: -1 } : null
    }
    function dejar(i) {
        var d = destino
        destino = null
        if (!d) return
        if (d.apila < 0) {
            items.setProperty(i, "px", Math.round(d.x - width / 2)); items.setProperty(i, "py", d.y)
        } else {
            var abajo = pila(d.apila), arriba = Cat.fit(pila(i), d.w, d.h)
            items.setProperty(d.apila, "cards", JSON.stringify(abajo.concat(arriba)))
            items.setProperty(d.apila, "at", abajo.length)      // se ve la que se acaba de soltar
            var queda = d.apila > i ? d.apila - 1 : d.apila
            items.remove(i)
            piezas.itemAt(queda).recibir()
        }
        guardar()
    }

    ListModel { id: items }
    P5Support.DataSource {
        id: orden
        engine: "executable"
        onNewData: (source, data) => disconnectSource(source)
    }
    // se carga la primera vez que se abre, cuando ya se sabe cuánto sitio hay
    onAppearChanged: if (appear && !cargado) lee.connectSource("kreadconfig6 --file dynamicislandrc --group ControlCenter --key widgets3")
    P5Support.DataSource {
        id: lee
        engine: "executable"
        onNewData: (source, data) => {
            disconnectSource(source)
            var t = (data["stdout"] || "").trim(), lista = null
            try { if (t !== "") lista = JSON.parse(Qt.atob(t)) } catch (e) { }
            col.cargado = true
            col.poner(lista || col.deFabrica())
        }
    }
    // cada dato se consulta solo si hay un widget que lo use y está a la vista
    P5Support.DataSource {
        engine: "executable"
        interval: 15000
        connectedSources: col.appear && col.tiene("ccDev") ? ["python3 \"" + col.scriptDir + "/dispositivos.py\""] : []
        onNewData: (source, data) => { try { col.aparatos = JSON.parse(data["stdout"]) } catch (e) { } }
    }
    P5Support.DataSource {
        engine: "executable"
        interval: 4000
        connectedSources: col.appear && col.tiene("system") ? ["python3 \"" + col.scriptDir + "/widgets.py\" sys"] : []
        onNewData: (source, data) => { try { col.sys = JSON.parse(data["stdout"]) } catch (e) { } }
    }
    P5Support.DataSource {
        engine: "executable"
        interval: 15000
        connectedSources: col.appear && (col.tiene("note") || col.tiene("world")) ? ["python3 \"" + col.scriptDir + "/widgets.py\" extra"] : []
        onNewData: (source, data) => { try { col.extra = JSON.parse(data["stdout"]) } catch (e) { } }
    }
    P5Support.DataSource {
        engine: "executable"
        connectedSources: col.appear && col.tiene("photo") ? ["python3 \"" + col.scriptDir + "/galeria.py\" fotos \"\""] : []
        onNewData: (source, data) => { try { col.fotos = JSON.parse(data["stdout"]) } catch (e) { } }
    }

    Cascade { id: c; on: col.appear }

    component Tarjeta: Rectangle {
        id: tar
        radius: 26
        color: Qt.tint(Qt.alpha(Kirigami.Theme.backgroundColor, col.frosted ? 0.30 : 0.92), Qt.alpha(col.fg, 0.08))
        border.width: 1
        border.color: Qt.alpha(col.fg, 0.14)
        LiquidRim { radius: tar.radius }
        MouseArea { anchors.fill: parent }          // tocar la tarjeta no cierra el centro de control
    }
    component Texto: Text {
        color: col.fg
        font.pixelSize: 12
        renderType: Screen.devicePixelRatio <= 1.05 ? Text.NativeRendering : Text.QtRendering
    }
    component Boton: Rectangle {
        id: bt
        property string text: ""
        signal clicked()
        width: etiqueta.implicitWidth + 22; height: 28; radius: 14
        color: Qt.alpha(col.fg, bm.pressed ? 0.28 : (bm.containsMouse ? 0.20 : 0.12))
        scale: bm.pressed ? 0.95 : 1
        Behavior on scale { NumberAnimation { duration: 110 } }
        LiquidRim { radius: 14 }
        Texto { id: etiqueta; anchors.centerIn: parent; text: bt.text; font.weight: Font.DemiBold; font.pixelSize: 11 }
        MouseArea { id: bm; anchors.fill: parent; hoverEnabled: true; onClicked: bt.clicked() }
    }

    // ---------- Clima ----------
    component Clima: Tarjeta {
        id: clima
        width: 330; height: 158
        WeatherGlyph {
            id: grande
            x: 20; y: 12; width: 42; height: 42
            code: col.host ? col.host.wxCode : 0
            day: col.host ? col.host.wxDay : true
        }
        Texto {
            id: temp
            x: 74; anchors.verticalCenter: grande.verticalCenter
            text: col.hayClima ? col.host.wxTemp + "°" : "--"
            font.pixelSize: 34; font.weight: Font.Light
        }
        Column {
            anchors.left: temp.right; anchors.leftMargin: 12
            anchors.right: parent.right; anchors.rightMargin: 18
            anchors.verticalCenter: grande.verticalCenter
            Texto { width: parent.width; horizontalAlignment: Text.AlignRight; elide: Text.ElideRight
                    text: col.host && col.host.wxCity ? col.host.wxCity : "Clima"; font.weight: Font.Bold }
            Texto { width: parent.width; horizontalAlignment: Text.AlignRight; opacity: 0.75; font.pixelSize: 11
                    text: col.hayClima ? "Sensación " + col.host.wxFeels + "°" : "" }
        }
        Row {
            id: horas
            x: 12; y: 66; width: parent.width - 24
            Repeater {
                model: col.host && col.host.wxHourly ? col.host.wxHourly.slice(0, 6) : []
                delegate: Column {
                    required property var modelData
                    width: horas.width / 6
                    spacing: 5
                    Texto { anchors.horizontalCenter: parent.horizontalCenter; text: modelData.h + "h"; opacity: 0.7; font.pixelSize: 11 }
                    WeatherGlyph { anchors.horizontalCenter: parent.horizontalCenter; width: 24; height: 24; code: modelData.c; day: modelData.d !== 0 }
                    Texto { anchors.horizontalCenter: parent.horizontalCenter; text: modelData.t + "°"; font.weight: Font.DemiBold }
                }
            }
        }
    }

    // ---------- Dispositivos ----------
    component Aparatos: Tarjeta {
        id: disp
        width: 330; height: 158
        clip: true
        Texto { x: 20; y: 12; text: "Dispositivos"; font.pixelSize: 14; font.weight: Font.Bold }
        Texto {
            x: 20; y: 46
            visible: col.aparatos.length === 0
            opacity: 0.65
            text: "Nada conectado"
        }
        Column {
            id: lista
            x: 12; y: 38; width: parent.width - 24
            spacing: 4
            Repeater {
                model: col.aparatos.slice(0, 2)
                delegate: Item {
                    id: fila
                    required property var modelData
                    width: lista.width
                    height: modelData.telefono ? 74 : 40
                    Dispositivo { width: 42; height: 42; kind: fila.modelData.clase; activo: col.appear }
                    Texto {
                        x: 52; y: 5; width: parent.width - 60
                        text: fila.modelData.nombre; font.weight: Font.DemiBold; elide: Text.ElideRight
                        textFormat: Text.PlainText
                    }
                    Texto {
                        x: 52; y: 23; opacity: 0.7; font.pixelSize: 11
                        text: fila.modelData.bateria < 0 ? "Conectado"
                              : "Batería " + fila.modelData.bateria + "%" + (fila.modelData.cargando ? " · Cargando" : "")
                    }
                    Row {
                        visible: fila.modelData.telefono
                        x: 52; y: 43; spacing: 8
                        Boton {
                            text: "Hacer sonar"
                            onClicked: orden.connectSource("kdeconnect-cli -d '" + fila.modelData.id + "' --ring")
                        }
                        Boton {
                            text: "Enviar archivos"
                            onClicked: if (col.host) { col.host.ccOpen = false; col.host.openDrop() }
                        }
                    }
                }
            }
        }
    }
    Component { id: dCal; Calendar { width: 330; height: 330; justo: true; appear: col.appear; frosted: col.frosted } }
    Component { id: dWx; Clima { } }
    Component { id: dDev; Aparatos { } }
    Component {
        id: dCara
        WidgetFace {
            readonly property var w: parent ? parent.card : null
            kind: w ? w.kind : "clock"
            v: w ? w.v : 0
            host: col.host
            solid: !col.frosted
            sys: col.sys; extra: col.extra; photos: col.fotos
            screenW: col.width; screenH: col.height
        }
    }
    function elegir(card) { return card.kind === "ccCal" ? dCal : card.kind === "ccWx" ? dWx : card.kind === "ccDev" ? dDev : dCara }

    // dónde va a caer lo que se arrastra; con borde grueso si se va a apilar
    Rectangle {
        visible: col.destino !== null
        x: col.destino ? col.destino.x : 0; y: col.destino ? col.destino.y : 0
        width: col.destino ? col.destino.w : 0; height: col.destino ? col.destino.h : 0
        radius: 26; z: 9
        readonly property bool apila: !!col.destino && col.destino.apila >= 0
        color: Qt.alpha(Kirigami.Theme.highlightColor, apila ? 0.28 : 0.10)
        border.width: apila ? 3 : 2; border.color: Qt.alpha(Kirigami.Theme.highlightColor, 0.9)
        Behavior on x { NumberAnimation { duration: 140 } }
        Behavior on y { NumberAnimation { duration: 140 } }
        Texto { visible: parent.apila; anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: 8; text: "Apilar"; font.weight: Font.Bold }
    }

    Repeater {
        id: piezas
        model: items
        delegate: Item {
            id: pieza
            required property int index
            required property string cards
            required property int at
            required property real px
            required property real py
            readonly property var lista: JSON.parse(cards)
            readonly property real entra: c.reveal(40 + index * 45)
            property point arrastre: Qt.point(0, 0)
            function recibir() { monton.recibir() }
            function ceder() { monton.ceder() }
            width: monton.width; height: monton.height
            // se guardan respecto al centro del hueco; nunca se salen de él
            x: mueve.movido ? arrastre.x : Math.max(0, Math.min(col.width - width, col.width / 2 + px))
            y: mueve.movido ? arrastre.y : Math.max(0, Math.min(col.height - height, py))
            z: mueve.pressed ? 10 : 1
            scale: mueve.pressed ? 1.04 : 1
            Behavior on x { enabled: !mueve.pressed && col.editing; NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
            Behavior on y { enabled: !mueve.pressed && col.editing; NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
            Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
            opacity: c.fade(entra) * c.alpha
            transform: [ Translate { y: -(1 - pieza.entra) * 36 }, Translate { id: salto } ]
            // recién sacado de una pila: vuela desde ella hasta su casilla
            Component.onCompleted: if (col.nacido === index) vuela.start()
            ParallelAnimation {
                id: vuela
                NumberAnimation { target: salto; property: "x"; from: col.nacidoDe.x - pieza.x; to: 0; duration: 520; easing.type: Easing.OutBack; easing.overshoot: 1.1 }
                NumberAnimation { target: salto; property: "y"; from: col.nacidoDe.y - pieza.y; to: 0; duration: 520; easing.type: Easing.OutBack; easing.overshoot: 1.1 }
                NumberAnimation { target: monton; property: "scale"; from: 0.82; to: 1; duration: 520; easing.type: Easing.OutBack }
            }

            MouseArea { anchors.fill: parent }             // tocar un widget no cierra el centro de control
            Pila {
                id: monton
                cards: pieza.lista
                at: pieza.at
                elegir: col.elegir
                enabled: !col.editing
                onMantenido: if (col.host && col.host.ccItem) col.host.ccItem.editing = true
                onPasar: (n) => { items.setProperty(pieza.index, "at", n); col.guardar() }
            }
            MouseArea {
                id: mueve
                anchors.fill: parent
                visible: col.editing
                preventStealing: true
                cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                property point desde
                property point estaba
                property bool movido: false
                onPressed: (m) => { desde = mapToItem(col, m.x, m.y); estaba = Qt.point(pieza.x, pieza.y) }
                onPositionChanged: (m) => {
                    var p = mapToItem(col, m.x, m.y)
                    if (!movido && Math.abs(p.x - desde.x) + Math.abs(p.y - desde.y) < 5) return
                    pieza.arrastre = Qt.point(Math.max(0, Math.min(col.width - pieza.width, estaba.x + p.x - desde.x)),
                                              Math.max(0, Math.min(col.height - pieza.height, estaba.y + p.y - desde.y)))
                    movido = true
                    col.apuntar(pieza.index, pieza.arrastre.x, pieza.arrastre.y)
                }
                function soltar() {
                    if (!movido) return
                    movido = false
                    col.dejar(pieza.index)
                }
                onReleased: soltar()
                onCanceled: soltar()
                onWheel: (w) => monton.girar(w.angleDelta.y > 0 ? -1 : 1)
            }
            // quitar (de una pila, solo la que se ve)
            Rectangle {
                visible: col.editing
                x: -6; y: -6; width: 26; height: 26; radius: 13
                color: "#e5484d"
                border.width: 2; border.color: Qt.rgba(1, 1, 1, 0.9)
                Rectangle { anchors.centerIn: parent; width: 11; height: 2; radius: 1; color: "white" }
                MouseArea { anchors.fill: parent; anchors.margins: -4; onClicked: col.quitar(pieza.index) }
            }
            // sacar de la pila
            Rectangle {
                visible: col.editing && pieza.lista.length > 1
                anchors.right: parent.right; anchors.rightMargin: -6; y: -6
                width: etq.implicitWidth + 20; height: 26; radius: 13
                color: Kirigami.Theme.highlightColor
                border.width: 2; border.color: Qt.rgba(1, 1, 1, 0.9)
                Text { id: etq; anchors.centerIn: parent; text: "Separar"; color: "white"; font.pixelSize: 11; font.weight: Font.Bold }
                MouseArea { anchors.fill: parent; anchors.margins: -4; onClicked: col.separar(pieza.index) }
            }
            // otra forma
            Rectangle {
                readonly property var t: monton.card
                visible: col.editing && !!t && Cat.nextVariant(t.kind, t.v, pieza.lista.length > 1) !== t.v
                x: parent.width - 20; y: parent.height - 20; width: 26; height: 26; radius: 13
                color: Kirigami.Theme.highlightColor
                border.width: 2; border.color: Qt.rgba(1, 1, 1, 0.9)
                Text { anchors.centerIn: parent; anchors.verticalCenterOffset: -1; text: "↔"; color: "white"; font.pixelSize: 14; font.weight: Font.Bold }
                MouseArea { anchors.fill: parent; anchors.margins: -4; onClicked: col.cambiarForma(pieza.index) }
            }
        }
    }

    // ---------- Añadir (al editar) ----------
    Rectangle {
        visible: col.editing
        width: Math.min(col.width, 620)
        height: lista2.height + 44
        x: (col.width - width) / 2
        y: col.height - height
        z: 20
        radius: 26
        color: Qt.tint(Qt.alpha(Kirigami.Theme.backgroundColor, 0.86), Qt.alpha(col.fg, 0.08))
        border.width: 1; border.color: Qt.alpha(col.fg, 0.16)
        MouseArea { anchors.fill: parent }
        Texto { x: 18; y: 12; text: "Añadir widgets · suelta uno sobre otro para apilarlos"; font.pixelSize: 13; font.weight: Font.Bold }
        Boton {
            anchors.right: parent.right; anchors.rightMargin: 12; y: 7
            text: "Restablecer"
            onClicked: { col.poner(col.deFabrica()); col.guardar() }
        }
        Flow {
            id: lista2
            x: 16; y: 36; width: parent.width - 32
            spacing: 6
            Repeater {
                model: col.disponibles
                delegate: Boton {
                    required property var modelData
                    text: "+ " + modelData[1]
                    onClicked: col.anadir(modelData[0])
                }
            }
        }
    }
}
