import QtQuick
import QtQuick.Window
import QtQuick.Controls.Basic
import QtQuick.Layouts
import QtQuick.Shapes

ApplicationWindow {
    id: win
    width: 760; height: 580
    minimumWidth: 680; minimumHeight: 520
    visible: true
    flags: Qt.Window | Qt.FramelessWindowHint
    color: "transparent"
    title: "Reloj"

    readonly property bool maxed: visibility === Window.Maximized || visibility === Window.FullScreen
    readonly property int r: maxed ? 0 : 18
    readonly property bool derecha: Puente.botonesDerecha()

    SystemPalette { id: pal }
    readonly property bool oscuro: pal.window.hslLightness < 0.5
    readonly property color texto: pal.windowText
    readonly property color sub: Qt.rgba(texto.r, texto.g, texto.b, 0.6)
    readonly property color suave: Qt.rgba(texto.r, texto.g, texto.b, 0.07)
    readonly property color linea: Qt.rgba(texto.r, texto.g, texto.b, 0.11)
    readonly property color naranja: "#ff9f0a"
    readonly property color azul: "#0a84ff"
    readonly property var dias: ["L", "M", "X", "J", "V", "S", "D"]
    readonly property var diasLargos: ["lun", "mar", "mié", "jue", "vie", "sáb", "dom"]
    readonly property bool de12: Qt.locale().timeFormat(Locale.ShortFormat).toLowerCase().indexOf("a") >= 0

    function cristal() { Puente.desenfocar(win, width, height, r) }
    onWidthChanged: Qt.callLater(cristal)
    onHeightChanged: Qt.callLater(cristal)
    onVisibilityChanged: Qt.callLater(cristal)

    // ---------- lo guardado ----------
    property int pagina: 0
    property var datos: ({ alarmas: [], temporizadores: [], ciudades: [], crono: { inicio: 0, suma: 0, vueltas: [] } })
    property var relojes: ({ local: 0, ciudades: [] })
    property double ahora: Date.now()
    function recargar() {
        datos = JSON.parse(Puente.estado())
        relojes = JSON.parse(Puente.relojes())
        ajustar(listaAlarmas, datos.alarmas, "id")
        ajustar(listaTiempos, datos.temporizadores, "id")
        ajustar(listaCiudades, relojes.ciudades, "zona")
    }
    // la lista se ajusta sin rehacerla: las filas entran, salen y se deslizan
    function ajustar(modelo, nuevos, clave) {
        var ids = nuevos.map(function (x) { return x[clave] })
        for (var i = modelo.count - 1; i >= 0; i--) if (ids.indexOf(modelo.get(i).clave) < 0) modelo.remove(i)
        for (var j = 0; j < nuevos.length; j++) {
            var donde = -1
            for (var k = j; k < modelo.count; k++) if (modelo.get(k).clave === ids[j]) { donde = k; break }
            var fila = { clave: ids[j], json: JSON.stringify(nuevos[j]) }
            if (donde < 0) modelo.insert(j, fila)
            else { if (donde !== j) modelo.move(donde, j, 1); modelo.set(j, fila) }
        }
    }
    ListModel { id: listaAlarmas }
    ListModel { id: listaTiempos }
    ListModel { id: listaCiudades }
    Connections { target: Puente; function onCambiado() { win.recargar(); crono.leer() } }
    Timer { interval: 1000; repeat: true; running: win.visible; onTriggered: win.ahora = Date.now() }
    // el desfase de las ciudades cambia con los horarios de verano
    Timer { interval: 300000; repeat: true; running: win.visible; onTriggered: win.recargar() }
    Component.onCompleted: { recargar(); crono.leer() }
    function guardarYa() { crono.guardar() }
    onClosing: guardarYa()

    function dos(v) { return v < 10 ? "0" + v : "" + v }
    function horaTexto(h, m) { return de12 ? ((h % 12) || 12) + ":" + dos(m) + (h < 12 ? " a. m." : " p. m.") : dos(h) + ":" + dos(m) }
    function duracion(ms) {
        var s = Math.max(0, Math.ceil(ms / 1000)), h = Math.floor(s / 3600), m = Math.floor(s / 60) % 60
        return (h ? h + ":" + dos(m) : dos(m)) + ":" + dos(s % 60)
    }
    function repite(d) {
        if (!d.length) return "Una vez"
        if (d.length === 7) return "Todos los días"
        if (d.join() === "0,1,2,3,4") return "Entre semana"
        if (d.join() === "5,6") return "Fines de semana"
        return d.map(function (i) { return diasLargos[i] }).join(", ")
    }

    Shortcut { sequences: [StandardKey.Close, StandardKey.Quit]; onActivated: win.close() }
    Shortcut { sequence: "Escape"; enabled: editor.abierto || buscador.abierto; onActivated: { editor.abierto = false; buscador.abierto = false } }
    Shortcut { sequences: [StandardKey.New]; onActivated: win.anadir() }
    Shortcut { sequence: "Ctrl+1"; onActivated: win.pagina = 0 }
    Shortcut { sequence: "Ctrl+2"; onActivated: win.pagina = 1 }
    Shortcut { sequence: "Ctrl+3"; onActivated: win.pagina = 2 }
    Shortcut { sequence: "Ctrl+4"; onActivated: win.pagina = 3 }
    Shortcut { sequence: "Space"; enabled: win.pagina === 2 && !editor.abierto && !buscador.abierto; onActivated: crono.alternar() }
    function anadir() {
        if (pagina === 0) buscador.abrir()
        else if (pagina === 1) editor.abrir(null)
    }

    // ---------- clic derecho ----------
    MouseArea {
        anchors.fill: parent; z: 900      // solo el botón derecho: lo demás pasa a la ventana
        enabled: !editor.abierto && !buscador.abierto
        acceptedButtons: Qt.RightButton
        onClicked: (m) => menuIsla.abrir(m.x, m.y, [
            { t: "Alarma", g: "alarma", c: "#ff9f0a", f: () => { win.pagina = 1; editor.abrir(null) } },
            { t: "Ciudad", g: "mundo", c: "#2f7bff", f: () => { win.pagina = 0; buscador.abrir() } },
            { t: "Cronómetro", g: "cronometro", c: "#2e9d6a", f: () => { win.pagina = 2; crono.alternar() } },
            { t: "Temporizador", g: "temporizador", c: "#8a4be8", f: () => win.pagina = 3 }
        ], [
            ["Reloj mundial", "Alarmas", "Cronómetro", "Temporizadores"].map((t, i) => ({ t: t, atajo: "Ctrl+" + (i + 1), marcado: win.pagina === i, f: () => win.pagina = i }))
        ])
    }
    MenuIsla { id: menuIsla; oscuro: win.oscuro; detras: marco }

    // ---------- piezas ----------
    component Boton: AbstractButton {
        id: bt
        property color tono: "transparent"
        property color letra: tono.a > 0 ? "white" : win.texto
        implicitHeight: 32; leftPadding: 14; rightPadding: 14
        hoverEnabled: true
        opacity: enabled ? 1 : 0.4
        scale: down ? 0.93 : 1
        Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutBack } }
        contentItem: Label { text: bt.text; color: bt.letra; font.weight: Font.DemiBold; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
        background: Rectangle {
            radius: height / 2
            color: bt.tono.a > 0 ? (bt.hovered ? Qt.lighter(bt.tono, 1.12) : bt.tono) : (bt.hovered ? win.linea : win.suave)
            Behavior on color { ColorAnimation { duration: 160 } }
        }
    }
    component Redondo: Boton {
        implicitWidth: 92; implicitHeight: 92
        background: Rectangle {
            radius: width / 2
            color: parent.tono.a > 0 ? Qt.alpha(parent.tono, parent.hovered ? 0.34 : 0.24) : (parent.hovered ? win.linea : win.suave)
            border.width: 2; border.color: parent.tono.a > 0 ? Qt.alpha(parent.tono, 0.5) : win.linea
            Behavior on color { ColorAnimation { duration: 180 } }
        }
    }
    component Interruptor: Rectangle {
        id: sw
        property bool activo: false
        signal cambiar(bool v)
        width: 46; height: 27; radius: 13.5
        color: activo ? "#30d158" : win.linea
        Behavior on color { ColorAnimation { duration: 220 } }
        Rectangle {
            y: 3; width: toque.pressed ? 25 : 21; height: 21; radius: 10.5; color: "white"
            x: sw.activo ? sw.width - width - 3 : 3
            Behavior on x { NumberAnimation { duration: 280; easing.type: Easing.OutBack; easing.overshoot: 1.1 } }
            Behavior on width { NumberAnimation { duration: 140 } }
        }
        MouseArea { id: toque; anchors.fill: parent; onClicked: sw.cambiar(!sw.activo) }
    }
    // rueda de números: se arrastra, se gira con la rueda del ratón o con las flechas
    component Rueda: Item {
        id: rd
        property int maximo: 60
        property alias valor: ruta.currentIndex
        property string unidad: ""
        width: 86; height: 150
        PathView {
            id: ruta
            anchors.fill: parent; clip: true
            model: rd.maximo
            pathItemCount: 5
            preferredHighlightBegin: 0.5; preferredHighlightEnd: 0.5
            highlightMoveDuration: 180
            flickDeceleration: 500
            activeFocusOnTab: true
            Keys.onUpPressed: decrementCurrentIndex()
            Keys.onDownPressed: incrementCurrentIndex()
            path: Path { startX: ruta.width / 2; startY: -15; PathLine { x: ruta.width / 2; y: ruta.height + 15 } }
            delegate: Text {
                required property int index
                height: 36; verticalAlignment: Text.AlignVCenter
                text: win.dos(index); color: win.texto
                font.pixelSize: PathView.isCurrentItem ? 30 : 21
                font.weight: PathView.isCurrentItem ? Font.DemiBold : Font.Normal
                font.features: { "tnum": 1 }
                opacity: PathView.isCurrentItem ? 1 : 0.35
                Behavior on font.pixelSize { NumberAnimation { duration: 120 } }
                TapHandler { onTapped: ruta.currentIndex = parent.index }
            }
        }
        WheelHandler {
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            property real suma: 0
            onWheel: (e) => {
                suma += e.angleDelta.y
                while (suma >= 90) { ruta.decrementCurrentIndex(); suma -= 120 }
                while (suma <= -90) { ruta.incrementCurrentIndex(); suma += 120 }
            }
        }
        Label { anchors.top: parent.bottom; anchors.horizontalCenter: parent.horizontalCenter; visible: rd.unidad !== ""; text: rd.unidad; color: win.sub; font.pixelSize: 11 }
    }
    component Semaforo: Row {
        id: sem
        spacing: 8
        HoverHandler { id: sobre }
        Repeater {
            model: win.derecha ? [["#febc2e", "–", 1], ["#28c840", "+", 2], ["#ff5f57", "×", 0]] : [["#ff5f57", "×", 0], ["#febc2e", "–", 1], ["#28c840", "+", 2]]
            delegate: Rectangle {
                required property var modelData
                width: 13; height: 13; radius: 6.5
                color: win.active || sobre.hovered ? modelData[0] : win.linea
                Text { anchors.centerIn: parent; anchors.verticalCenterOffset: -0.5; visible: sobre.hovered; text: parent.modelData[1]; color: "#99000000"; font.pixelSize: 11; font.weight: Font.Bold }
                MouseArea {
                    anchors.fill: parent; anchors.margins: -3
                    onClicked: { var k = parent.modelData[2]; if (k === 0) win.close(); else if (k === 1) win.showMinimized(); else win.maxed ? win.showNormal() : win.showMaximized() }
                }
            }
        }
    }
    component Lista: ListView {
        clip: true; spacing: 8
        boundsBehavior: Flickable.DragOverBounds
        add: Transition { ParallelAnimation {
            NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 220 }
            NumberAnimation { property: "scale"; from: 0.86; to: 1; duration: 380; easing.type: Easing.OutBack } } }
        remove: Transition { ParallelAnimation {
            NumberAnimation { property: "opacity"; to: 0; duration: 180 }
            NumberAnimation { property: "x"; to: 80; duration: 240; easing.type: Easing.InCubic } } }
        displaced: Transition { NumberAnimation { properties: "y"; duration: 320; easing.type: Easing.OutCubic } NumberAnimation { properties: "opacity,scale"; to: 1; duration: 150 } }
        ScrollBar.vertical: ScrollBar {}
    }
    component Pagina: Item {
        property int n: 0
        width: parent.width; height: parent.height
        visible: opacity > 0.01
        enabled: win.pagina === n
        opacity: win.pagina === n ? 1 : 0
        x: win.pagina === n ? 0 : (win.pagina < n ? 60 : -60)
        Behavior on opacity { NumberAnimation { duration: 220 } }
        Behavior on x { NumberAnimation { duration: 380; easing.type: Easing.OutCubic } }
    }
    component Vacio: Label {
        anchors.centerIn: parent; horizontalAlignment: Text.AlignHCenter
        color: win.sub; font.pixelSize: 15; lineHeight: 1.4
    }
    component Hoja: Item {
        id: hj
        property bool abierto: false
        default property alias dentro: cuerpo.data
        property int ancho: 400
        property int alto: 420
        anchors.fill: parent; z: 10
        visible: velo.opacity > 0.01
        Rectangle {
            id: velo
            anchors.fill: parent; radius: win.r; color: "#66000000"
            opacity: hj.abierto ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 200 } }
            MouseArea { anchors.fill: parent; hoverEnabled: true; onClicked: hj.abierto = false; onWheel: (w) => w.accepted = true }
        }
        Rectangle {
            id: cuerpo
            anchors.horizontalCenter: parent.horizontalCenter
            width: hj.ancho; height: Math.min(hj.alto, parent.height - 40); radius: 22
            y: hj.abierto ? (parent.height - height) / 2 : parent.height
            Behavior on y { NumberAnimation { duration: 420; easing.type: Easing.OutBack; easing.overshoot: 0.7 } }
            color: win.oscuro ? "#f22c2c30" : "#f8f4f4f6"
            border.width: 1; border.color: win.oscuro ? "#2effffff" : "#80ffffff"
            MouseArea { anchors.fill: parent }
        }
    }

    Rectangle {
        id: marco
        anchors.fill: parent
        radius: win.r
        color: Qt.rgba(pal.window.r, pal.window.g, pal.window.b, Puente.vidrio() / 100)
        border.width: win.maxed ? 0 : 1
        border.color: win.oscuro ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.65)

        MouseArea {
            anchors.fill: parent
            DragHandler { target: null; onActiveChanged: if (active) win.startSystemMove() }
            onDoubleClicked: win.maxed ? win.showNormal() : win.showMaximized()
        }
        Semaforo { z: 3; x: win.derecha ? marco.width - width - 16 : 18; y: 20 }

        // ---------- pestañas ----------
        Rectangle {
            id: barra
            anchors.horizontalCenter: parent.horizontalCenter; y: 10
            width: 464; height: 34; radius: 17; color: win.suave
            Rectangle {
                y: 3; height: 28; radius: 14; width: (barra.width - 6) / 4
                x: 3 + win.pagina * width
                color: win.oscuro ? "#3dffffff" : "#ffffff"
                Behavior on x { NumberAnimation { duration: 340; easing.type: Easing.OutBack; easing.overshoot: 0.9 } }
            }
            Row {
                x: 3; y: 3
                Repeater {
                    model: ["Mundial", "Alarmas", "Cronómetro", "Temporizador"]
                    delegate: Item {
                        required property int index
                        required property string modelData
                        width: (barra.width - 6) / 4; height: 28
                        Label { anchors.centerIn: parent; text: parent.modelData; color: win.texto; font.weight: win.pagina === parent.index ? Font.DemiBold : Font.Normal }
                        MouseArea { anchors.fill: parent; onClicked: win.pagina = parent.index }
                    }
                }
            }
        }
        Boton {
            z: 3; text: "+"; font.pixelSize: 18; leftPadding: 0; rightPadding: 0; width: 32
            x: win.derecha ? 18 : marco.width - width - 16; y: 11
            opacity: win.pagina < 2 ? 1 : 0; visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: 180 } }
            onClicked: win.anadir()
        }

        Item {
            id: paginas
            x: 24; y: 60; width: parent.width - 48; height: parent.height - 76
            clip: true

            // ---------- reloj mundial ----------
            Pagina {
                n: 0
                Column {
                    id: aqui
                    width: parent.width; spacing: 0
                    Label {
                        anchors.horizontalCenter: parent.horizontalCenter
                        readonly property var d: new Date(win.ahora)
                        text: win.horaTexto(d.getHours(), d.getMinutes()); color: win.texto
                        font.pixelSize: 62; font.weight: Font.Light; font.features: { "tnum": 1 }
                    }
                    Label {
                        anchors.horizontalCenter: parent.horizontalCenter; color: win.sub
                        text: { var t = new Date(win.ahora).toLocaleDateString(Qt.locale("es_MX"), "dddd d 'de' MMMM"); return t.charAt(0).toUpperCase() + t.slice(1) }
                    }
                }
                Lista {
                    anchors { top: aqui.bottom; topMargin: 18; bottom: parent.bottom; left: parent.left; right: parent.right }
                    model: listaCiudades
                    delegate: Rectangle {
                        id: ciudad
                        required property string json
                        readonly property var c: JSON.parse(json)
                        readonly property int dif: c.desfase - win.relojes.local
                        readonly property var alla: new Date(win.ahora + c.desfase * 60000)     // se lee en UTC
                        readonly property int dia: Math.floor((win.ahora + c.desfase * 60000) / 86400000) - Math.floor((win.ahora + win.relojes.local * 60000) / 86400000)
                        readonly property bool noche: alla.getUTCHours() < 6 || alla.getUTCHours() >= 19
                        width: ListView.view.width; height: 68; radius: 16; color: win.suave
                        HoverHandler { id: encima }
                        Rectangle {
                            id: esfera
                            x: 12; anchors.verticalCenter: parent.verticalCenter; width: 46; height: 46; radius: 23
                            color: ciudad.noche ? "#1c1c1e" : "#f5f5f7"; border.width: 1; border.color: win.linea
                            readonly property color aguja: ciudad.noche ? "white" : "#1c1c1e"
                            Rectangle {   // horas
                                x: 21.5; y: 12; width: 3; height: 12; radius: 1.5; color: esfera.aguja
                                transform: Rotation { origin.x: 1.5; origin.y: 11; angle: (ciudad.alla.getUTCHours() % 12 + ciudad.alla.getUTCMinutes() / 60) * 30 }
                            }
                            Rectangle {   // minutos
                                x: 22; y: 6; width: 2; height: 18; radius: 1; color: esfera.aguja
                                transform: Rotation { origin.x: 1; origin.y: 17; angle: ciudad.alla.getUTCMinutes() * 6 }
                            }
                            Rectangle { anchors.centerIn: parent; width: 5; height: 5; radius: 2.5; color: win.naranja }
                        }
                        Column {
                            x: 72; anchors.verticalCenter: parent.verticalCenter; spacing: 1
                            Label { text: ciudad.c.nombre; color: win.texto; font.pixelSize: 16; font.weight: Font.DemiBold }
                            Label {
                                color: win.sub; font.pixelSize: 12
                                text: (ciudad.dia === 0 ? "Hoy" : ciudad.dia > 0 ? "Mañana" : "Ayer") + ", "
                                      + (ciudad.dif === 0 ? "misma hora" : (ciudad.dif > 0 ? "+" : "−") + Math.floor(Math.abs(ciudad.dif) / 60)
                                         + (Math.abs(ciudad.dif) % 60 ? ":" + win.dos(Math.abs(ciudad.dif) % 60) : "") + " h")
                            }
                        }
                        Label {
                            anchors.right: parent.right; anchors.rightMargin: encima.hovered ? 52 : 16; anchors.verticalCenter: parent.verticalCenter
                            Behavior on anchors.rightMargin { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
                            text: win.horaTexto(ciudad.alla.getUTCHours(), ciudad.alla.getUTCMinutes()); color: win.texto
                            font.pixelSize: 30; font.weight: Font.Light; font.features: { "tnum": 1 }
                        }
                        Boton {
                            anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter
                            width: 30; implicitHeight: 30; leftPadding: 0; rightPadding: 0; text: "✕"
                            opacity: encima.hovered ? 1 : 0; visible: opacity > 0
                            Behavior on opacity { NumberAnimation { duration: 160 } }
                            onClicked: { Puente.quitarCiudad(ciudad.c.zona); win.recargar() }
                        }
                    }
                    Vacio { visible: listaCiudades.count === 0; text: "Pulsa + para ver la hora\nde otras ciudades." }
                }
            }

            // ---------- alarmas ----------
            Pagina {
                n: 1
                Lista {
                    anchors.fill: parent
                    model: listaAlarmas
                    delegate: Rectangle {
                        id: al
                        required property string json
                        readonly property var a: JSON.parse(json)
                        width: ListView.view.width; height: 76; radius: 16; color: encimaAl.hovered ? win.linea : win.suave
                        Behavior on color { ColorAnimation { duration: 160 } }
                        HoverHandler { id: encimaAl }
                        TapHandler { onTapped: editor.abrir(al.a) }
                        Column {
                            x: 18; anchors.verticalCenter: parent.verticalCenter
                            opacity: al.a.activa || al.a.pospuesta > win.ahora / 1000 ? 1 : 0.42
                            Behavior on opacity { NumberAnimation { duration: 220 } }
                            Label {
                                readonly property var p: al.a.hora.split(":")
                                text: win.horaTexto(Number(p[0]), Number(p[1])); color: win.texto
                                font.pixelSize: 34; font.weight: Font.Light; font.features: { "tnum": 1 }
                            }
                            Label {
                                color: al.a.pospuesta > win.ahora / 1000 ? win.naranja : win.sub; font.pixelSize: 12
                                text: (al.a.etiqueta || "Alarma") + " · " + (al.a.pospuesta > win.ahora / 1000 ? "pospuesta" : win.repite(al.a.dias))
                            }
                        }
                        Interruptor {
                            anchors.right: parent.right; anchors.rightMargin: 18; anchors.verticalCenter: parent.verticalCenter
                            activo: al.a.activa
                            onCambiar: (v) => { Puente.activarAlarma(al.a.id, v); win.recargar() }
                        }
                    }
                    Vacio { visible: listaAlarmas.count === 0; text: "No tienes alarmas.\nPulsa + para crear una." }
                }
            }

            // ---------- cronómetro ----------
            Pagina {
                id: crono
                n: 2
                property double inicio: 0       // 0 = parado
                property double suma: 0
                property var vueltas: []        // milisegundos de cada vuelta, la primera primero
                property double pasado: 0
                readonly property bool corre: inicio > 0
                readonly property double enVueltas: vueltas.reduce(function (s, v) { return s + v }, 0)
                readonly property double mejor: vueltas.length > 1 ? Math.min.apply(null, vueltas) : -1
                readonly property double peor: vueltas.length > 1 ? Math.max.apply(null, vueltas) : -1
                function medir() { pasado = suma + (corre ? Date.now() - inicio : 0) }
                function leer() {
                    var c = win.datos.crono
                    inicio = c.inicio || 0; suma = c.suma || 0
                    if (JSON.stringify(c.vueltas || []) !== JSON.stringify(vueltas)) {
                        vueltas = c.vueltas || []
                        filas.clear()
                        for (var i = 0; i < vueltas.length; i++) filas.insert(0, { ms: vueltas[i], num: i + 1 })
                    }
                    medir()
                }
                function guardar() { Puente.guardarCrono(JSON.stringify({ inicio: inicio, suma: suma, vueltas: vueltas })) }
                function alternar() {
                    if (corre) { suma += Date.now() - inicio; inicio = 0 } else inicio = Date.now()
                    medir(); guardar()
                }
                function vuelta() {
                    medir()
                    var v = pasado - enVueltas
                    vueltas = vueltas.concat([v]); filas.insert(0, { ms: v, num: vueltas.length }); guardar()
                }
                function reiniciar() { inicio = 0; suma = 0; vueltas = []; filas.clear(); medir(); guardar() }
                function marca(ms) {
                    var c = Math.floor(ms / 10), s = Math.floor(c / 100), h = Math.floor(s / 3600)
                    return (h ? h + ":" : "") + win.dos(Math.floor(s / 60) % 60) + ":" + win.dos(s % 60) + "," + win.dos(c % 100)
                }
                // solo se redibuja deprisa mientras corre y se está viendo
                FrameAnimation { running: crono.corre && crono.visible && win.visible; onTriggered: crono.medir() }
                ListModel { id: filas }
                Column {
                    id: cabeza
                    width: parent.width; spacing: 14; topPadding: 14
                    Label {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: crono.marca(crono.pasado); color: win.texto
                        font.pixelSize: 76; font.weight: Font.ExtraLight; font.features: { "tnum": 1 }
                    }
                    Row {
                        anchors.horizontalCenter: parent.horizontalCenter; spacing: 60
                        Redondo {
                            text: crono.corre || crono.pasado === 0 ? "Vuelta" : "Reiniciar"
                            enabled: crono.pasado > 0 || crono.corre
                            onClicked: crono.corre ? crono.vuelta() : crono.reiniciar()
                        }
                        Redondo {
                            tono: crono.corre ? "#ff453a" : "#30d158"; letra: tono
                            text: crono.corre ? "Parar" : "Iniciar"
                            onClicked: crono.alternar()
                        }
                    }
                }
                Lista {
                    anchors { top: cabeza.bottom; topMargin: 18; bottom: parent.bottom; left: parent.left; right: parent.right }
                    spacing: 0
                    model: filas
                    delegate: Item {
                        id: fv
                        required property double ms
                        required property int num
                        width: ListView.view.width; height: 34
                        readonly property color tinta: crono.mejor === crono.peor ? win.texto : ms === crono.mejor ? "#30d158" : ms === crono.peor ? "#ff453a" : win.texto
                        Label { x: 14; anchors.verticalCenter: parent.verticalCenter; text: "Vuelta " + fv.num; color: fv.tinta }
                        Label { anchors.right: parent.right; anchors.rightMargin: 14; anchors.verticalCenter: parent.verticalCenter; text: crono.marca(fv.ms); color: fv.tinta; font.features: { "tnum": 1 } }
                        Rectangle { anchors.bottom: parent.bottom; x: 14; width: parent.width - 28; height: 1; color: win.linea }
                    }
                }
            }

            // ---------- temporizadores ----------
            Pagina {
                n: 3
                Column {
                    id: nuevoT
                    width: parent.width; spacing: 14
                    Row {
                        anchors.horizontalCenter: parent.horizontalCenter; spacing: 10; bottomPadding: 12
                        Rueda { id: th; maximo: 24; unidad: "horas" }
                        Rueda { id: tm; maximo: 60; unidad: "min"; Component.onCompleted: valor = 5 }
                        Rueda { id: ts; maximo: 60; unidad: "s" }
                    }
                    Row {
                        anchors.horizontalCenter: parent.horizontalCenter; spacing: 8
                        Repeater {
                            model: [1, 3, 5, 10, 15, 30]
                            delegate: Boton {
                                required property int modelData
                                text: modelData + " min"
                                onClicked: { th.valor = 0; tm.valor = modelData; ts.valor = 0 }
                            }
                        }
                    }
                    Row {
                        anchors.horizontalCenter: parent.horizontalCenter; spacing: 10
                        TextField {
                            id: etiquetaT
                            width: 220; height: 34; leftPadding: 14
                            placeholderText: "Nombre (opcional)"; color: win.texto; placeholderTextColor: win.sub
                            background: Rectangle { radius: 17; color: win.suave; border.color: etiquetaT.activeFocus ? win.azul : win.linea }
                            onAccepted: iniciarT.clicked()
                        }
                        Boton {
                            id: iniciarT
                            implicitHeight: 34; leftPadding: 26; rightPadding: 26
                            text: "Iniciar"; tono: win.naranja
                            enabled: th.valor + tm.valor + ts.valor > 0
                            onClicked: { Puente.temporizador(th.valor * 3600 + tm.valor * 60 + ts.valor, etiquetaT.text); etiquetaT.clear(); win.ahora = Date.now(); win.recargar() }
                        }
                    }
                }
                Lista {
                    anchors { top: nuevoT.bottom; topMargin: 18; bottom: parent.bottom; left: parent.left; right: parent.right }
                    model: listaTiempos
                    delegate: Rectangle {
                        id: tf
                        required property string json
                        readonly property var t: JSON.parse(json)
                        readonly property double falta: t.resto ? t.resto * 1000 : Math.max(0, t.hasta * 1000 - win.ahora)
                        width: ListView.view.width; height: 72; radius: 16; color: win.suave
                        Shape {
                            x: 12; anchors.verticalCenter: parent.verticalCenter; width: 48; height: 48
                            preferredRendererType: Shape.CurveRenderer
                            ShapePath {
                                strokeColor: win.linea; strokeWidth: 4; fillColor: "transparent"
                                PathAngleArc { centerX: 24; centerY: 24; radiusX: 21; radiusY: 21; startAngle: 0; sweepAngle: 360 }
                            }
                            ShapePath {
                                strokeColor: win.naranja; strokeWidth: 4; fillColor: "transparent"; capStyle: ShapePath.RoundCap
                                PathAngleArc {
                                    centerX: 24; centerY: 24; radiusX: 21; radiusY: 21; startAngle: -90
                                    sweepAngle: 360 * Math.max(0, Math.min(1, tf.falta / (tf.t.total * 1000)))
                                    Behavior on sweepAngle { enabled: !tf.t.resto; NumberAnimation { duration: 1000 } }
                                }
                            }
                        }
                        Column {
                            x: 74; anchors.verticalCenter: parent.verticalCenter
                            Label { text: tf.falta > 0 ? win.duracion(tf.falta) : "¡Tiempo!"; color: win.texto; font.pixelSize: 30; font.weight: Font.Light; font.features: { "tnum": 1 } }
                            Label { text: (tf.t.etiqueta || "Temporizador") + (tf.t.resto ? " · en pausa" : ""); color: win.sub; font.pixelSize: 12 }
                        }
                        Row {
                            anchors.right: parent.right; anchors.rightMargin: 14; anchors.verticalCenter: parent.verticalCenter; spacing: 8
                            Boton {
                                visible: tf.falta > 0
                                text: tf.t.resto ? "Seguir" : "Pausa"
                                onClicked: { Puente.orden(tf.t.resto ? "seguir" : "pausar", tf.t.id); win.ahora = Date.now(); win.recargar() }
                            }
                            Boton { width: 32; leftPadding: 0; rightPadding: 0; text: "✕"; onClicked: { Puente.orden("quitar", tf.t.id); win.recargar() } }
                        }
                    }
                }
            }
        }

        // ---------- crear o cambiar una alarma ----------
        Hoja {
            id: editor
            ancho: 420; alto: 404
            property var a: null
            property var elegidos: []
            function abrir(alarma) {
                a = alarma
                var d = new Date()
                var p = alarma ? alarma.hora.split(":") : [d.getHours(), d.getMinutes()]
                eh.valor = Number(p[0]); em.valor = Number(p[1])
                elegidos = alarma ? alarma.dias.slice() : []
                nombre.text = alarma ? alarma.etiqueta : ""
                abierto = true
                eh.forceActiveFocus()
            }
            function listo() {
                Puente.guardarAlarma(JSON.stringify({ id: a ? a.id : "", h: eh.valor, m: em.valor, dias: elegidos, etiqueta: nombre.text }))
                abierto = false; win.recargar()
            }
            Column {
                anchors.fill: parent; anchors.margins: 22; spacing: 18
                Label { anchors.horizontalCenter: parent.horizontalCenter; text: editor.a ? "Editar alarma" : "Nueva alarma"; color: win.texto; font.pixelSize: 17; font.weight: Font.Bold }
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter; spacing: 6
                    Rueda { id: eh; maximo: 24 }
                    Label { anchors.verticalCenter: parent.verticalCenter; text: ":"; color: win.texto; font.pixelSize: 30 }
                    Rueda { id: em; maximo: 60 }
                }
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter; spacing: 8
                    Repeater {
                        model: 7
                        delegate: Boton {
                            required property int index
                            readonly property bool puesto: editor.elegidos.indexOf(index) >= 0
                            width: 36; implicitHeight: 36; leftPadding: 0; rightPadding: 0
                            text: win.dias[index]; tono: puesto ? win.azul : "transparent"
                            onClicked: editor.elegidos = puesto ? editor.elegidos.filter(x => x !== index) : editor.elegidos.concat([index]).sort()
                        }
                    }
                }
                Label { anchors.horizontalCenter: parent.horizontalCenter; text: win.repite(editor.elegidos); color: win.sub; font.pixelSize: 12 }
                TextField {
                    id: nombre
                    width: parent.width; height: 36; leftPadding: 14; maximumLength: 60
                    placeholderText: "Nombre (opcional)"; color: win.texto; placeholderTextColor: win.sub
                    background: Rectangle { radius: 18; color: win.suave; border.color: nombre.activeFocus ? win.azul : win.linea }
                    onAccepted: editor.listo()
                }
                RowLayout {
                    width: parent.width; spacing: 8
                    Boton {
                        visible: editor.a !== null; text: "Borrar"; letra: "#ff453a"
                        onClicked: { Puente.borrarAlarma(editor.a.id); editor.abierto = false; win.recargar() }
                    }
                    Item { Layout.fillWidth: true }
                    Boton { text: "Cancelar"; onClicked: editor.abierto = false }
                    Boton { text: "Guardar"; tono: win.azul; onClicked: editor.listo() }
                }
            }
        }

        // ---------- añadir ciudad ----------
        Hoja {
            id: buscador
            ancho: 400; alto: 440
            property var hallados: []
            function abrir() { campo.clear(); hallados = JSON.parse(Puente.buscarCiudades("")); abierto = true; campo.forceActiveFocus() }
            function elegir(zona) { Puente.ponerCiudad(zona); abierto = false; win.recargar() }
            ColumnLayout {
                anchors.fill: parent; anchors.margins: 16; spacing: 10
                Label { Layout.alignment: Qt.AlignHCenter; text: "Añadir ciudad"; color: win.texto; font.pixelSize: 17; font.weight: Font.Bold }
                TextField {
                    id: campo
                    Layout.fillWidth: true; implicitHeight: 36; leftPadding: 14
                    placeholderText: "Buscar ciudad"; color: win.texto; placeholderTextColor: win.sub
                    background: Rectangle { radius: 18; color: win.suave; border.color: campo.activeFocus ? win.azul : win.linea }
                    onTextEdited: buscador.hallados = JSON.parse(Puente.buscarCiudades(text))
                    onAccepted: if (buscador.hallados.length) buscador.elegir(buscador.hallados[0].zona)
                }
                ListView {
                    Layout.fillWidth: true; Layout.fillHeight: true; clip: true
                    model: buscador.hallados
                    delegate: ItemDelegate {
                        id: op
                        required property var modelData
                        width: ListView.view.width; height: 38; hoverEnabled: true
                        background: Rectangle { radius: 10; color: op.hovered ? win.azul : "transparent" }
                        contentItem: RowLayout {
                            Label { text: op.modelData.nombre; color: op.hovered ? "white" : win.texto; Layout.fillWidth: true; elide: Text.ElideRight }
                            Label { text: op.modelData.region; color: op.hovered ? "#ccffffff" : win.sub; font.pixelSize: 11 }
                        }
                        onClicked: buscador.elegir(modelData.zona)
                    }
                    ScrollBar.vertical: ScrollBar {}
                }
            }
        }
    }

    // bordes para cambiar el tamaño
    Repeater {
        model: [Qt.LeftEdge, Qt.RightEdge, Qt.TopEdge, Qt.BottomEdge, Qt.LeftEdge | Qt.TopEdge, Qt.RightEdge | Qt.TopEdge, Qt.LeftEdge | Qt.BottomEdge, Qt.RightEdge | Qt.BottomEdge]
        delegate: MouseArea {
            required property int modelData
            readonly property bool l: modelData & Qt.LeftEdge
            readonly property bool rr: modelData & Qt.RightEdge
            readonly property bool t: modelData & Qt.TopEdge
            readonly property bool b: modelData & Qt.BottomEdge
            readonly property bool esquina: (l || rr) && (t || b)
            z: esquina ? 101 : 100
            enabled: !win.maxed
            x: l ? 0 : rr ? win.width - width : 10
            y: t ? 0 : b ? win.height - height : 10
            width: esquina ? 12 : (l || rr) ? 5 : win.width - 20
            height: esquina ? 12 : (t || b) ? 5 : win.height - 20
            cursorShape: esquina ? ((l && t) || (rr && b) ? Qt.SizeFDiagCursor : Qt.SizeBDiagCursor) : (l || rr) ? Qt.SizeHorCursor : Qt.SizeVerCursor
            onPressed: win.startSystemResize(modelData)
        }
    }
}
