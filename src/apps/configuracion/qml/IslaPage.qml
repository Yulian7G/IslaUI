import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import Cristal
import CristalBackend

// Apartado IslaUI: las opciones del escritorio IslaUI. Las guarda ajustes.py (el mismo
// archivo que lee la barra) y se avisa a la barra para que las aplique al momento.
ColumnLayout {
    id: isla
    spacing: 12

    readonly property string script: Backend.homePath() + "/.local/share/plasma/plasmoids/org.local.dynamicisland/contents/scripts/ajustes.py"
    readonly property bool hay: Backend.fileExists(script)
    property var o: ({})
    property var equipo: ({})
    property var pantallas: ({ monitores: [], monitor: 0 })
    readonly property var nombres: ({ completo: "Completo", equilibrado: "Equilibrado", ligero: "Ligero" })
    readonly property var perfiles: ({ completo: [], equilibrado: ["ahorro", "fondosQuietos"], ligero: ["ahorro", "blurSuave", "animRapidas", "fondosQuietos", "sinBlur"] })
    readonly property string perfil: {
        var puestas = ["ahorro", "blurSuave", "animRapidas", "fondosQuietos"].filter(k => o[k] === true).join()
        return Object.keys(perfiles).find(n => perfiles[n].slice().sort().join() === puestas.split(",").filter(Boolean).sort().join()) || ""
    }
    property bool dnd: false
    property string aviso: ""
    property int tab: 0
    property var pendientes: ({})
    signal entrar()

    // respaldo de ajustes
    readonly property string respaldos: script.replace("ajustes.py", "respaldo.py")
    property var copia: ({})          // el más reciente que hay en Descargas
    property string copiaNota: ""
    property bool confirmar: false
    Timer { id: olvidar; interval: 4000; onTriggered: isla.confirmar = false }
    function buscarCopia() { copia = parse(Backend.run("python3", [respaldos, "buscar"])) || ({}) }
    function guardarCopia() {
        var r = parse(Backend.run("python3", [respaldos, "guardar"])) || ({ error: "No se pudo guardar." })
        copiaNota = r.error || ("Guardado en Descargas: " + r.archivo)
        buscarCopia()
    }
    function restaurarCopia() {
        if (!confirmar) { confirmar = true; olvidar.restart(); return }
        confirmar = false
        var r = parse(Backend.run("python3", [respaldos, "restaurar", copia.ruta], 30000)) || ({ error: "No se pudo restaurar." })
        copiaNota = r.error || "Listo. La barra se está reiniciando."
        if (!r.error) { o = parse(Backend.run("python3", [script, "get"])) || o; orden("@prefs") }
    }
    function parse(salida) {
        var l = salida.split("\n").filter(t => t.charAt(0) === "{")
        if (!l.length) return null
        try { return JSON.parse(l[l.length - 1]) } catch (e) { return null }
    }
    function orden(t) {
        Backend.launch("busctl", ["--user", "call", "org.kde.krunner", "/org/islaui", "org.islaui.Spotlight", "Assistant", "s", t])
    }
    function ask(args, clave) { pendientes[Backend.runAsync("python3", [script].concat(args))] = clave }
    function put(k, v) {
        var c = Object.assign({}, o), t = typeof c[k]
        c[k] = t === "boolean" ? String(v) === "1" : t === "number" ? Number(v) : String(v)
        o = c
        if (k === "ventanas") Theme.glass = Number(v) / 100
        if (k === "botones") Theme.derecha = v === "derecha"
        ask(["set", k, String(v)], k)
    }
    function moverA(n) {
        pantallas = { monitores: pantallas.monitores, monitor: n }
        ask(["set", "monitor", String(n)], "monitor")
    }
    function concentrar(min) { dnd = min >= 0; orden(min >= 0 ? "@focus:" + min : "@focusoff") }

    Connections {
        target: Backend
        function onProcessFinished(id, code, salida) {
            var clave = isla.pendientes[id]
            if (clave === undefined) return
            delete isla.pendientes[id]
            var r = isla.parse(salida)
            if (!r) { isla.aviso = "No se pudo guardar el ajuste."; return }
            isla.o = r
            if (clave === "perfil" || clave === "betterblur") isla.equipo = isla.parse(Backend.run("python3", [isla.script, "equipo"])) || isla.equipo
            isla.orden("@prefs")
        }
    }
    onTabChanged: { confirmar = false; if (tab === 5 && hay) buscarCopia(); entrar() }
    Component.onCompleted: {
        if (!hay) return
        o = parse(Backend.run("python3", [script, "get"])) || ({})
        equipo = parse(Backend.run("python3", [script, "equipo"])) || ({})
        dnd = String(Backend.readConfig("dynamicislandrc", ["General"], "dnd", "false")) === "true"
        pantallas = parse(Backend.run("python3", [script, "monitores"])) || pantallas
        buscarCopia()
        entrar()
    }

    // tarjeta que entra deslizándose, una detrás de otra
    component Tarjeta: Card {
        id: t
        anima: false
        property int orden: 0
        property int de: 0
        property real e: 1
        Layout.fillWidth: true
        visible: isla.tab === de
        opacity: e
        transform: Translate { y: (1 - t.e) * 22 }
        SequentialAnimation {
            id: llega
            PropertyAction { target: t; property: "e"; value: 0 }
            PauseAnimation { duration: 30 + t.orden * 70 }
            NumberAnimation { target: t; property: "e"; to: 1; duration: 340; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.32, 0.72, 0, 1, 1, 1] }
        }
        Connections { target: isla; function onEntrar() { llega.restart() } }
    }
    component Deslizar: TextRow {
        id: d
        property real desde: 0
        property real hasta: 1
        property real valor: 0
        property real paso: 1
        property string unidad: ""
        property real mul: 1
        readonly property alias actual: s.value
        signal cambiado(real v)
        width: parent.width
        Label { anchors.verticalCenter: parent.verticalCenter; text: Math.round(s.value * d.mul) + d.unidad; color: Theme.sub }
        GSlider { id: s; width: 200; from: d.desde; to: d.hasta; stepSize: d.paso; value: d.valor; onPressedChanged: if (!pressed) d.cambiado(value) }
    }
    component Si: TextRow {
        id: si
        property bool activo: false
        signal cambiar(bool v)
        width: parent.width
        GSwitch { checked: si.activo; onToggled: si.cambiar(checked) }
    }

    Label { visible: !isla.hay; text: "IslaUI no está instalado en este usuario."; color: Theme.sub; Layout.fillWidth: true; horizontalAlignment: Text.AlignHCenter }

    Flow {
        visible: isla.hay
        Layout.fillWidth: true
        spacing: 6
        Repeater {
            model: ["Apariencia", "Dock", "Escritorio", "Fotos", "Concentración", "Sistema", "Rendimiento", "Animaciones", "Centro de control"]
            delegate: Rectangle {
                required property string modelData
                required property int index
                width: tx.implicitWidth + 28; height: 32; radius: 16
                color: isla.tab === index ? Theme.accent : (m.containsMouse ? Theme.ctlHover : Theme.ctl)
                scale: m.pressed ? 0.93 : 1
                Behavior on color { ColorAnimation { duration: 180 } }
                Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.04, 0, 0.08, 0.222, 0.12, 0.422, 0.173, 0.688, 0.227, 0.909, 0.28, 1.006, 0.347, 1.128, 0.413, 1.1, 0.48, 1.07, 0.56, 1.034, 0.64, 1, 0.72, 0.993, 0.813, 0.986, 0.907, 1, 1, 1] } }
                Label { id: tx; anchors.centerIn: parent; text: modelData; color: isla.tab === index ? Theme.onAccent : Theme.text }
                MouseArea { id: m; anchors.fill: parent; hoverEnabled: true; onClicked: isla.tab = index }
            }
        }
    }

    Label { visible: isla.aviso !== ""; text: isla.aviso; color: Theme.sub; Layout.fillWidth: true; wrapMode: Text.WordWrap }

    // ----- Rendimiento -----
    Tarjeta {
        de: 6; visible: isla.hay && isla.tab === 6
        TextRow {
            width: parent.width; first: true
            label: "Recomendado para este equipo: " + (isla.nombres[isla.equipo.recomendado] || "—")
            sub: [isla.equipo.cpu, isla.equipo.hilos ? isla.equipo.hilos + " hilos" : "", isla.equipo.ram ? isla.equipo.ram + " GB" : ""].filter(Boolean).join(" · ")
        }
        Repeater {
            model: [["completo", "Todos los efectos"], ["equilibrado", "Igual de bonito, con menos trabajo en segundo plano"], ["ligero", "Para equipos modestos"]]
            delegate: TextRow {
                required property var modelData
                width: parent.width; clickable: true
                label: isla.nombres[modelData[0]]; sub: modelData[1]
                onClicked: { isla.ask(["perfil", modelData[0]], "perfil") }
                Label { anchors.verticalCenter: parent.verticalCenter; text: isla.perfil === modelData[0] ? "✓" : ""; color: Theme.accent; font.pixelSize: 17; font.weight: Font.Bold }
            }
        }
    }
    Tarjeta {
        de: 6; orden: 1; visible: isla.hay && isla.tab === 6
        Si { first: true; label: "Ahorro en segundo plano"; sub: "La barra revisa la música y el desenfoque con menos frecuencia."; activo: isla.o.ahorro === true; onCambiar: v => isla.put("ahorro", v ? "1" : "0") }
        Si { label: "Sin desenfoque"; sub: "Fondos casi opacos. Es lo que más aligera."; activo: isla.o.sinBlur === true; onCambiar: v => isla.put("sinBlur", v ? "1" : "0") }
        Si { label: "Desenfoque suave"; sub: "Menos trabajo para la gráfica."; activo: isla.o.blurSuave === true; onCambiar: v => isla.put("blurSuave", v ? "1" : "0") }
        Si { label: "Animaciones más rápidas"; activo: isla.o.animRapidas === true; onCambiar: v => isla.put("animRapidas", v ? "1" : "0") }
        TextRow {
            width: parent.width; label: "Mar animado"
            sub: isla.o.mar === "ahorro" ? "30 cuadros por segundo: gasta menos gráfica."
                 : isla.o.mar === "quieto" ? "Sin movimiento: lo más ligero." : "A la velocidad de tu pantalla: el que más gráfica usa."
            GSeg {
                pairs: [["Fluido", "fluido"], ["Ahorro", "ahorro"], ["Quieto", "quieto"]]
                value: isla.o.mar || "fluido"; onPicked: v => isla.put("mar", v)
            }
        }
        Si { label: "Fondos quietos en la Terminal"; sub: "Se aplica al abrirla de nuevo."; activo: isla.o.fondosQuietos === true; onCambiar: v => isla.put("fondosQuietos", v ? "1" : "0") }
    }

    // ----- Centro de control -----
    Tarjeta {
        de: 8; visible: isla.hay && isla.tab === 8
        TextRow { width: parent.width; first: true; label: "Estilo"; sub: "Toca el que quieras usar." }
        Item {
            width: parent.width; height: 222
            Row {
                anchors.centerIn: parent; spacing: 18
                Repeater {
                    model: [["Nuevo de IslaUI", false, "Pantalla completa, con widgets"], ["Clásico", true, "Tarjeta bajo la barra"]]
                    delegate: Column {
                        id: centro
                        required property var modelData
                        readonly property bool clasico: modelData[1]
                        readonly property bool sel: (isla.o.ccClasico === true) === clasico
                        spacing: 6
                        Rectangle {
                            width: 248; height: 160; radius: 18; color: "transparent"
                            border.width: 3; border.color: centro.sel ? Theme.accent : "transparent"
                            scale: toca.pressed ? 0.95 : toca.containsMouse ? 1.03 : 1
                            Behavior on border.color { ColorAnimation { duration: 220 } }
                            Behavior on scale { NumberAnimation { duration: 240; easing.type: Easing.OutBack } }
                            MuestraCentro {
                                anchors.fill: parent; anchors.margins: 7
                                clasico: centro.clasico
                                movimiento: isla.o.ccAnimaciones !== false
                                iconos: isla.o.ccIconos !== false
                                activa: isla.tab === 8 && isla.visible
                            }
                            MouseArea { id: toca; anchors.fill: parent; hoverEnabled: true; onClicked: if (!centro.sel) isla.put("ccClasico", centro.clasico ? "1" : "0") }
                        }
                        Label { anchors.horizontalCenter: parent.horizontalCenter; text: centro.modelData[0] + (centro.sel ? "  ✓" : ""); color: centro.sel ? Theme.text : Theme.sub; font.weight: centro.sel ? Font.DemiBold : Font.Normal }
                        Label { anchors.horizontalCenter: parent.horizontalCenter; text: centro.modelData[2]; color: Theme.sub; font.pointSize: Qt.application.font.pointSize * 0.85 }
                    }
                }
            }
        }
    }
    Tarjeta {
        de: 8; orden: 1; visible: isla.hay && isla.tab === 8
        Si { first: true; label: "Animación al abrir"; sub: "Los controles llegan con movimiento. Apagada, aparecen de golpe."; activo: isla.o.ccAnimaciones !== false; onCambiar: v => isla.put("ccAnimaciones", v ? "1" : "0") }
        Si { visible: isla.o.ccClasico !== true; label: "Iconos animados"; sub: "Cada icono hace su gesto al aparecer y al tocarlo."; activo: isla.o.ccIconos !== false; onCambiar: v => isla.put("ccIconos", v ? "1" : "0") }
    }

    // ----- Animaciones -----
    Tarjeta {
        de: 7; visible: isla.hay && isla.tab === 7
        TextRow { width: parent.width; first: true; label: "Animaciones de las ventanas"; sub: "Al abrir, cerrar, minimizar y maximizar." }
        Item {
            width: parent.width; height: 190
            Row {
                anchors.centerIn: parent; spacing: 18
                Repeater {
                    model: [["IslaUI premium", "isla", "Con rebote y cristal"], ["Plasma", "plasma", "Las de KDE, discretas"]]
                    delegate: Column {
                        id: estilo
                        required property var modelData
                        readonly property bool premium: modelData[1] === "isla"
                        readonly property bool sel: (isla.o.animaciones || "isla") === modelData[1]
                        spacing: 6
                        Rectangle {
                            width: 190; height: 128; radius: 18; color: "transparent"
                            border.width: 3; border.color: estilo.sel ? Theme.accent : "transparent"
                            scale: zona.pressed ? 0.95 : zona.containsMouse ? 1.03 : 1
                            Behavior on border.color { ColorAnimation { duration: 220 } }
                            Behavior on scale { NumberAnimation { duration: 240; easing.type: Easing.OutBack } }
                            // pantalla de muestra: la ventanita se abre y se cierra con ese estilo
                            Rectangle {
                                anchors.fill: parent; anchors.margins: 7; radius: 13; clip: true
                                gradient: Gradient {
                                    GradientStop { position: 0; color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.45) }
                                    GradientStop { position: 1; color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.12) }
                                }
                                Rectangle {
                                    id: mini
                                    property real baja: 0
                                    x: 38; y: 24 + baja; width: 100; height: 66; radius: 9
                                    color: Theme.dark ? "#e62a2a2e" : "#eef2f2f6"
                                    Row { x: 8; y: 7; spacing: 4; Repeater { model: ["#ff5f57", "#febc2e", "#28c840"]; Rectangle { required property string modelData; width: 7; height: 7; radius: 3.5; color: modelData } } }
                                    Rectangle { x: 8; y: 24; width: 62; height: 6; radius: 3; color: Theme.line }
                                    Rectangle { x: 8; y: 36; width: 80; height: 6; radius: 3; color: Theme.line }
                                    Rectangle { x: 8; y: 48; width: 44; height: 6; radius: 3; color: Theme.line }
                                }
                                SequentialAnimation {
                                    running: isla.tab === 7 && isla.visible; loops: Animation.Infinite
                                    ParallelAnimation {
                                        NumberAnimation { target: mini; property: "scale"; from: estilo.premium ? 0.7 : 0.9; to: 1; duration: estilo.premium ? 480 : 200; easing.type: estilo.premium ? Easing.OutBack : Easing.OutCubic; easing.overshoot: 2.2 }
                                        NumberAnimation { target: mini; property: "opacity"; from: 0; to: 1; duration: estilo.premium ? 380 : 200 }
                                        PropertyAction { target: mini; property: "baja"; value: 0 }
                                    }
                                    PauseAnimation { duration: 1300 }
                                    ParallelAnimation {
                                        NumberAnimation { target: mini; property: "scale"; to: estilo.premium ? 0.6 : 0.9; duration: estilo.premium ? 340 : 200; easing.type: estilo.premium ? Easing.InBack : Easing.InCubic }
                                        NumberAnimation { target: mini; property: "baja"; to: estilo.premium ? 16 : 0; duration: estilo.premium ? 340 : 200; easing.type: Easing.InCubic }
                                        NumberAnimation { target: mini; property: "opacity"; to: 0; duration: estilo.premium ? 340 : 200; easing.type: estilo.premium ? Easing.InExpo : Easing.Linear }
                                    }
                                    PauseAnimation { duration: 450 }
                                }
                            }
                            MouseArea { id: zona; anchors.fill: parent; hoverEnabled: true; onClicked: if (!estilo.sel) isla.put("animaciones", estilo.modelData[1]) }
                        }
                        Label { anchors.horizontalCenter: parent.horizontalCenter; text: estilo.modelData[0] + (estilo.sel ? "  ✓" : ""); color: estilo.sel ? Theme.text : Theme.sub; font.weight: estilo.sel ? Font.DemiBold : Font.Normal }
                        Label { anchors.horizontalCenter: parent.horizontalCenter; text: estilo.modelData[2]; color: Theme.sub; font.pointSize: Qt.application.font.pointSize * 0.85 }
                    }
                }
            }
        }
    }

    Tarjeta {
        de: 7; orden: 2; visible: isla.hay && isla.tab === 7 && !!isla.o.arranque
        TextRow {
            width: parent.width; first: true; label: "Sonidos de sesión"; sub: "Al entrar y al salir."
            GSeg {
                pairs: [["IslaUI", "isla"], ["Plasma", "plasma"], ["Ninguno", "no"]]
                value: isla.o.sonidoInicio || "isla"; onPicked: v => isla.put("sonidoInicio", v)
            }
        }
    }
    Tarjeta {
        de: 7; orden: 1; visible: isla.hay && isla.tab === 7
        Si { first: true; label: "Animaciones de los iconos"; sub: "Los iconos de Isla y de KDE se mueven al abrirlos en el dock."; activo: isla.o.dockIconos !== false; onCambiar: v => isla.put("dockIconos", v ? "1" : "0") }
        TextRow {
            width: parent.width; label: "Efecto al abrir las demás apps"; sub: "Con Salto o Flotar."
            GSeg {
                pairs: [["Onda", "onda"], ["Destello", "destello"], ["Ninguno", "nada"]]
                value: isla.o.dockEfecto || "onda"; onPicked: v => isla.put("dockEfecto", v)
            }
        }
    }

    // ----- Apariencia -----
    Tarjeta {
        de: 0; visible: isla.hay && isla.tab === 0
        Item {
            width: parent.width; height: 134
            Row {
                anchors.centerIn: parent; spacing: 18
                Repeater {
                    model: [["Oscuras", "oscuro", "#1c1c20", "#1c1c20"], ["Claras (Beta)", "claro", "#f2f2f6", "#f2f2f6"], ["Automático", "auto", "#f2f2f6", "#1c1c20"]]
                    delegate: Column {
                        id: modo
                        required property var modelData
                        readonly property bool sel: isla.o.apariencia === modelData[1]
                        spacing: 8
                        Rectangle {
                            width: 116; height: 80; radius: 15; color: "transparent"
                            border.width: 3; border.color: modo.sel ? Theme.accent : "transparent"
                            scale: e.pressed ? 0.94 : e.containsMouse ? 1.04 : 1
                            Behavior on border.color { ColorAnimation { duration: 220 } }
                            Behavior on scale { NumberAnimation { duration: 240; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.04, 0, 0.08, 0.222, 0.12, 0.422, 0.173, 0.688, 0.227, 0.909, 0.28, 1.006, 0.347, 1.128, 0.413, 1.1, 0.48, 1.07, 0.56, 1.034, 0.64, 1, 0.72, 0.993, 0.813, 0.986, 0.907, 1, 1, 1] } }
                            Row {
                                x: 6; y: 6
                                Rectangle { width: 52; height: 68; color: modo.modelData[2]; topLeftRadius: 10; bottomLeftRadius: 10 }
                                Rectangle { width: 52; height: 68; color: modo.modelData[3]; topRightRadius: 10; bottomRightRadius: 10 }
                            }
                            Rectangle { x: 20; y: 22; width: 76; height: 38; radius: 8; color: "#80808890"
                                Rectangle { x: 8; y: 10; width: 40; height: 6; radius: 3; color: Theme.accent }
                                Rectangle { x: 8; y: 22; width: 58; height: 6; radius: 3; color: "#90ffffff" }
                            }
                            MouseArea { id: e; anchors.fill: parent; hoverEnabled: true; onClicked: isla.put("apariencia", modo.modelData[1]) }
                        }
                        Label { anchors.horizontalCenter: parent.horizontalCenter; text: modo.modelData[0]; color: modo.sel ? Theme.text : Theme.sub; font.weight: modo.sel ? Font.DemiBold : Font.Normal }
                    }
                }
            }
        }
        TextRow {
            width: parent.width; label: "Color de acento"
            Repeater {
                model: ["#0a84ff", "#bf5af2", "#ff375f", "#ff9f0a", "#30d158", "#8e8e93"]
                delegate: Rectangle {
                    required property string modelData
                    readonly property bool sel: (isla.o.acento || "#0a84ff") === modelData
                    width: 24; height: 24; radius: 12; color: modelData
                    border.width: sel ? 3 : 0; border.color: Theme.text
                    scale: p.containsMouse ? 1.15 : 1
                    Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.04, 0, 0.08, 0.222, 0.12, 0.422, 0.173, 0.688, 0.227, 0.909, 0.28, 1.006, 0.347, 1.128, 0.413, 1.1, 0.48, 1.07, 0.56, 1.034, 0.64, 1, 0.72, 0.993, 0.813, 0.986, 0.907, 1, 1, 1] } }
                    MouseArea { id: p; anchors.fill: parent; hoverEnabled: true; onClicked: isla.put("acento", modelData) }
                }
            }
        }
        TextRow {
            width: parent.width; label: "Monitor de la isla y el dock"
            visible: isla.pantallas.monitores.length > 1
            GSeg {
                pairs: isla.pantallas.monitores.map(m => [(m.n === 0 ? "Principal" : "Monitor " + (m.n + 1)) + " · " + m.medida, String(m.n)])
                value: String(isla.pantallas.monitor); onPicked: v => isla.moverA(Number(v))
            }
        }
        TextRow {
            width: parent.width; label: "Botones de ventana"
            GSeg { pairs: [["Izquierda", "izquierda"], ["Derecha", "derecha"]]; value: isla.o.botones || "izquierda"; onPicked: v => isla.put("botones", v) }
        }
        Deslizar { label: "Opacidad de ventanas"; desde: 20; hasta: 100; valor: isla.o.ventanas || 62; unidad: " %"; onCambiado: v => isla.put("ventanas", Math.round(v)) }
    }
    Label {
        visible: isla.hay && isla.tab === 0
        Layout.fillWidth: true; wrapMode: Text.WordWrap; color: Theme.sub; leftPadding: 8
        font.pointSize: Qt.application.font.pointSize * 0.9
        text: isla.o.tema === false ? "Para el modo claro instala el «Tema Isla en las aplicaciones»."
              : "Automático: claras de " + isla.o.claroDesde + ":00 a " + isla.o.claroHasta + ":00. La barra, el dock y las apps GTK siguen oscuros."
    }

    // ----- Dock -----
    Tarjeta {
        de: 1; visible: isla.hay && isla.tab === 1
        Item {
            id: previa
            width: parent.width; height: 122
            property real raton: -1
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: 14
                width: iconos.width + 20; height: tam.actual + 16; radius: height * 0.34
                color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.06 + cristal.actual * 0.3); border.color: Theme.line
                Row {
                    id: iconos
                    x: 10; anchors.bottom: parent.bottom; anchors.bottomMargin: 8; spacing: 8
                    Repeater {
                        model: ["c-temas", "c-fondo", "c-wifi", "c-sonido", "c-pantalla"]
                        delegate: Item {
                            id: hueco
                            required property string modelData
                            readonly property real cerca: previa.raton < 0 ? 0 : Math.max(0, 1 - Math.abs(previa.raton - (parent.parent.x + 10 + x + width / 2)) / (tam.actual * 2.2))
                            property real z_: cerca * zoom.actual
                            Behavior on z_ { NumberAnimation { duration: 90 } }
                            width: tam.actual * (1 + z_ * 0.55); height: tam.actual
                            Image { anchors.bottom: parent.bottom; width: hueco.width; height: width; source: "image://icon/" + hueco.modelData; sourceSize: Qt.size(128, 128); mipmap: true }
                        }
                    }
                }
            }
            MouseArea { anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.NoButton; onPositionChanged: m => previa.raton = m.x; onExited: previa.raton = -1 }
        }
        Deslizar { id: tam; label: "Tamaño de iconos"; desde: 36; hasta: 64; valor: isla.o.dockTamano || 52; unidad: " px"; onCambiado: v => isla.put("dockTamano", Math.round(v)) }
        Deslizar { id: zoom; label: "Ampliación"; desde: 0; hasta: 1; paso: 0.01; mul: 100; unidad: " %"; valor: isla.o.dockZoom === undefined ? 0.55 : isla.o.dockZoom; onCambiado: v => isla.put("dockZoom", v.toFixed(2)) }
        Deslizar { id: cristal; label: "Opacidad del cristal"; desde: 0.1; hasta: 0.9; paso: 0.01; mul: 100; unidad: " %"; valor: isla.o.dockCristal || 0.3; onCambiado: v => isla.put("dockCristal", v.toFixed(2)) }
        TextRow {
            width: parent.width; label: "Al pasar el cursor"
            GSeg {
                pairs: [["Lupa", "lupa"], ["Ola", "ola"], ["Vivo", "vivo"], ["Luz", "luz"]]
                value: isla.o.dockHover || "lupa"; onPicked: v => isla.put("dockHover", v)
            }
        }
        TextRow {
            width: parent.width; label: "Animación al abrir apps"
            GSeg {
                pairs: [["Brincos", "brincos"], ["Flotar", "flotar"], ["Salto", "salto"], ["Gelatina", "gelatina"]]
                value: isla.o.dockAnim || "salto"; onPicked: v => isla.put("dockAnim", v)
            }
        }
        Si { label: "Siempre visible"; sub: "Las ventanas maximizadas se acomodan encima del dock."; activo: isla.o.dockFijo === true; onCambiar: v => isla.put("dockFijo", v ? "1" : "0") }
        Si { visible: isla.o.dockFijo !== true; label: "Esquivar ventanas"; sub: "Se esconde si una ventana lo tapa."; activo: isla.o.dockEsquivar === true; onCambiar: v => isla.put("dockEsquivar", v ? "1" : "0") }
    }

    // ----- Escritorio -----
    Tarjeta {
        de: 2; visible: isla.hay && isla.tab === 2
        Si { first: true; label: "Miniatura de capturas"; activo: isla.o.capturas === true; onCambiar: v => isla.put("capturas", v ? "1" : "0") }
        Si { label: "Sonidos de IslaUI"; activo: isla.o.sonidos !== false; onCambiar: v => isla.put("sonidos", v ? "1" : "0") }
        TextRow { width: parent.width; label: "Widgets"; GButton { text: "Editar widgets"; onClicked: { isla.orden("@widgets"); isla.Window.window.showMinimized() } } }
        TextRow {
            width: parent.width; label: "Unidades del clima"
            GSeg { pairs: [["°C y km/h", "metrico"], ["°F y millas", "ingles"]]; value: isla.o.unidades || "metrico"; onPicked: v => isla.put("unidades", v) }
        }
    }
    Tarjeta {
        de: 2; orden: 1; visible: isla.hay && isla.tab === 2
        TextRow { width: parent.width; first: true; label: "Esquinas activas"; sub: "Toca una esquina para cambiar lo que hace." }
        Item {
            width: parent.width; height: 204
            Rectangle {
                id: pantalla
                anchors.fill: parent; anchors.margins: 12; anchors.topMargin: 0; radius: 14
                gradient: Gradient {
                    GradientStop { position: 0; color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.32) }
                    GradientStop { position: 1; color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.08) }
                }
                border.color: Theme.line
                Repeater {
                    model: ["esq_tl", "esq_tr", "esq_bl", "esq_br"]
                    delegate: Rectangle {
                        id: esq
                        required property string modelData
                        required property int index
                        readonly property var acciones: ["nada", "mission", "escritorio", "bloquear", "stage", "spotlight"]
                        readonly property var nombres: ["Nada", "Mission Control", "Mostrar escritorio", "Bloquear", "IslaStage", "Faro"]
                        readonly property int actual: Math.max(0, acciones.indexOf(isla.o[modelData] || "nada"))
                        width: et.implicitWidth + 28; height: 32; radius: 16
                        x: index % 2 === 1 ? pantalla.width - width - 14 : 14
                        y: index > 1 ? pantalla.height - height - 14 : 14
                        color: actual > 0 ? Theme.accent : (mm.containsMouse ? Theme.ctlHover : Theme.ctl)
                        scale: mm.pressed ? 0.93 : 1
                        Behavior on width { NumberAnimation { duration: 260; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.04, 0, 0.08, 0.137, 0.12, 0.274, 0.173, 0.456, 0.227, 0.639, 0.28, 0.759, 0.347, 0.909, 0.413, 0.974, 0.48, 1.002, 0.56, 1.037, 0.64, 1.026, 0.72, 1.019, 0.813, 1.012, 0.907, 1, 1, 1] } }
                        Behavior on color { ColorAnimation { duration: 180 } }
                        Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.04, 0, 0.08, 0.222, 0.12, 0.422, 0.173, 0.688, 0.227, 0.909, 0.28, 1.006, 0.347, 1.128, 0.413, 1.1, 0.48, 1.07, 0.56, 1.034, 0.64, 1, 0.72, 0.993, 0.813, 0.986, 0.907, 1, 1, 1] } }
                        Label { id: et; anchors.centerIn: parent; text: esq.nombres[esq.actual]; color: esq.actual > 0 ? Theme.onAccent : Theme.text }
                        MouseArea { id: mm; anchors.fill: parent; hoverEnabled: true; onClicked: isla.put(esq.modelData, esq.acciones[(esq.actual + 1) % esq.acciones.length]) }
                    }
                }
            }
        }
    }

    // ----- Fotos -----
    Tarjeta {
        de: 3; visible: isla.hay && isla.tab === 3
        Si { first: true; label: "Videos en la biblioteca"; sub: "Apagado: solo salen en el apartado Videos."; activo: isla.o.fotosVideos !== false; onCambiar: v => isla.put("fotosVideos", v ? "1" : "0") }
        TextRow { width: parent.width; label: "Tus fotos y videos"; GButton { text: "Abrir Fotos de Isla"; onClicked: isla.orden("@galeria") } }
    }

    // ----- Concentración -----
    Tarjeta {
        de: 4; visible: isla.hay && isla.tab === 4
        Si { first: true; label: "No molestar"; sub: isla.dnd ? "Activo: sin avisos" : "Los avisos llegan normalmente"; activo: isla.dnd; onCambiar: v => isla.concentrar(v ? 0 : -1) }
        TextRow {
            width: parent.width; label: "Silenciar durante"
            GButton { text: "30 min"; onClicked: isla.concentrar(30) }
            GButton { text: "1 hora"; onClicked: isla.concentrar(60) }
            GButton { text: "2 horas"; onClicked: isla.concentrar(120) }
        }
    }

    // ----- Sistema -----
    Tarjeta {
        de: 5; visible: isla.hay && isla.tab === 5
        Si { first: true; label: "Avisos de dispositivos"; sub: "Audífonos, bocinas, controles, mouse, teclado, celular y laptop."; activo: isla.o.avisoDispositivos !== false; onCambiar: v => isla.put("avisoDispositivos", v ? "1" : "0") }
        Si { label: "IslaStage"; sub: "Tus ventanas recientes, a un lado."; activo: isla.o.stage === true; onCambiar: v => isla.put("stage", v ? "1" : "0") }
        TextRow {
            width: parent.width; label: "Monitores de IslaStage"
            GSeg {
                pairs: [["Solo el de IslaUI", "0"], ["Usar todos", "1"]]
                value: isla.o.stageTodas === true ? "1" : "0"; onPicked: v => isla.put("stageTodas", v)
            }
        }
        TextRow {
            width: parent.width; label: "Bloqueo y apagado de IslaUI"
            sub: isla.o.bloqueo === true ? "Instalado" : "No instalado"
            GButton { visible: isla.o.bloqueo === true; text: "Quitar"; onClicked: isla.put("bloqueo", "0") }
        }
        TextRow {
            width: parent.width; label: "Reportar un problema"
            sub: "Crea un archivo en Descargas y lo abre. Revísalo antes de enviarlo."
            GButton { text: "Crear reporte"; onClicked: Backend.launch("sh", [isla.script.replace("ajustes.py", "reporte.sh"), "abrir"]) }
        }
    }
    Tarjeta {
        de: 5; orden: 1; visible: isla.hay && isla.tab === 5
        TextRow {
            width: parent.width; first: true
            label: "Guardar mis ajustes"
            sub: "Apariencia, dock, widgets y centro de control, en un archivo en Descargas."
            GButton { text: "Guardar"; onClicked: isla.guardarCopia() }
        }
        TextRow {
            width: parent.width
            label: "Restaurar ajustes"
            sub: isla.copia.archivo ? "Más reciente: " + isla.copia.archivo : "Copia un respaldo a Descargas para usarlo."
            GButton { visible: !!isla.copia.ruta; text: isla.confirmar ? "¿Seguro?" : "Restaurar"; onClicked: isla.restaurarCopia() }
        }
    }
    Label { visible: isla.copiaNota !== "" && isla.tab === 5; text: isla.copiaNota; color: Theme.sub; Layout.fillWidth: true; wrapMode: Text.WordWrap; leftPadding: 8 }
}
