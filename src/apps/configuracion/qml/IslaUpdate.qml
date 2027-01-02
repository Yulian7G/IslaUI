import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Window
import Cristal
import CristalBackend

// Actualizaciones de IslaUI: la versión en cristal sobre el agua, que se eleva mientras trabaja, y debajo qué está pasando.
// La actualización se hace aquí mismo, en segundo plano: no se abre el instalador.
Column {
    id: u
    spacing: 16

    readonly property string script: Backend.homePath() + "/.local/share/plasma/plasmoids/org.local.dynamicisland/contents/scripts/ajustes.py"
    property var o: ({})
    property string estado: "reposo"      // reposo | buscando | alDia | nueva | beta | descargando | instalando | listo | error
    property string aviso: ""
    property string pagina: ""
    property var respuesta: null
    property var cosas: []                // novedades de la versión que se ofrece
    property string cuidado: ""
    property string cosasDe: ""
    property bool todas: false
    function anotar(r) { cosas = r.cosas || []; cuidado = r.cuidado || ""; cosasDe = r.de || ""; todas = false }
    property bool minimo: false           // la animación dura al menos un momento
    property int pedido: -1
    readonly property bool buscando: estado === "buscando" || estado === "descargando"
    property int bajada: -1
    property int paso: 0
    property int total: 0
    property string detalle: ""
    property var avisos: []
    property bool hayNovedades: false
    property real arrastre: 0             // el anillo avanza poco a poco dentro de cada paso
    property real desdePaso: 0            // cuándo empezó el paso (ms)
    readonly property real progreso: estado === "listo" ? 1 : total > 0 ? Math.min(0.98, (Math.max(0, paso - 1) + arrastre) / total) : 0.02
    readonly property bool trabajando: buscando || estado === "instalando"

    function parse(salida) {
        var l = salida.split("\n").filter(t => t.charAt(0) === "{")
        try { return JSON.parse(l[l.length - 1]) } catch (e) { return null }
    }
    function comprobar() {
        if (trabajando) return
        var r = repo.text.trim()
        aviso = ""; pagina = ""; anotar({}); respuesta = null; minimo = false; estado = "buscando"
        // primero se guarda el repositorio escrito y luego se consulta
        if (r !== (o.repo || "")) { var g = parse(Backend.run("python3", [script, "set", "repo", r])); if (g) o = g }
        pedido = Backend.runAsync("python3", [script, "actualizar"])
        espera.restart()
    }
    function instalar(beta) {
        if (trabajando) return
        paso = 0; total = 0; arrastre = 0; desdePaso = 0; avisos = []
        estado = "descargando"
        bajada = Backend.runAsync("python3", beta ? [script, "instalar", "beta"] : [script, "instalar"])
    }
    function terminar() {
        if (!minimo || respuesta === null) return
        var r = respuesta
        aviso = r.aviso || "No se pudo comprobar."
        pagina = r.pagina || ""
        anotar(r)
        estado = pagina !== "" ? (r.prueba ? "beta" : "nueva") : aviso.indexOf("última") >= 0 ? "alDia" : "error"
    }
    function seguir() {
        var a = parse(Backend.run("python3", [script, "avance"]))
        if (!a) return                    // mientras se copia IslaUI el guion no está un momento
        if (a.estado === "instalando") {
            if (a.paso !== paso || desdePaso === 0) { arrastre = 0; desdePaso = Date.now() }
            paso = a.paso || 0; total = a.total || 0; detalle = a.texto || ""
            // no se sabe cuánto tarda compilar: avanza cada vez más despacio pero sin llegar a clavarse
            var s = (Date.now() - desdePaso) / 1000
            arrastre = 0.96 * s / (s + 50)
            return
        }
        avisos = a.avisos || []
        if (a.estado === "listo") {
            hayNovedades = !!a.novedades
            var g = parse(Backend.run("python3", [script, "get"])); if (g) o = g
            aviso = "Ya tienes IslaUI " + a.version + (o.en_beta ? " beta" : "")
            estado = "listo"
            confeti.restart()
            if (hayNovedades) relevo.restart()
        } else {
            aviso = a.texto || "No se pudo actualizar."
            estado = "error"
        }
    }
    Timer { interval: 600; repeat: true; running: u.estado === "instalando"; onTriggered: u.seguir() }
    // con novedades se abre la Configuración recién instalada, que da la bienvenida
    Timer {
        id: relevo; interval: 2200
        onTriggered: {
            if (Backend.launch(Backend.homePath() + "/.local/bin/cristal-settings", ["islaupdate"]))
                u.Window.window.dismiss()
        }
    }
    Timer { id: espera; interval: 2800; onTriggered: { u.minimo = true; u.terminar() } }
    Connections {
        target: Backend
        function onProcessFinished(id, code, salida) {
            if (id === u.bajada) {
                var b = u.parse(salida) || ({})
                if (b.actualizando) { u.estado = "instalando"; u.detalle = "Preparando…"; return }
                u.aviso = b.aviso || "No se pudo descargar la actualización."
                u.estado = "error"
                return
            }
            if (id !== u.pedido) return
            var r = u.parse(salida)
            if (r) u.o = r
            u.respuesta = r || ({})
            u.terminar()
        }
    }
    Component.onCompleted: {
        o = parse(Backend.run("python3", [script, "get"])) || ({})
        var a = parse(Backend.run("python3", [script, "avance"]))     // ¿seguía una en marcha?
        if (a && a.estado === "instalando") { estado = "instalando"; seguir(); return }
        var p = parse(Backend.run("python3", [script, "pendiente"]))   // si vienes del aviso, ya está a la vista
        if (p && p.pagina) { aviso = p.aviso; pagina = p.pagina; anotar(p); estado = p.prueba ? "beta" : "nueva" }
    }

    // ---------- la versión sobre el agua ----------
    readonly property bool verde: estado === "alDia" || estado === "listo"
    property string destino: ""          // versión que se ofrece o se instala
    onEstadoChanged: if (estado === "nueva" || estado === "beta") { var m = aviso.match(/\d+(\.\d+)+/); destino = m ? m[0] : "" }
    readonly property bool conDestino: (estado === "nueva" || estado === "beta" || estado === "descargando" || estado === "instalando") && destino !== ""
    readonly property string numero: conDestino ? destino : (o.version || "—")
    readonly property string titulo: estado === "descargando" ? "Descargando" : estado === "instalando" ? "Actualizando IslaUI"
        : estado === "buscando" ? "Buscando actualizaciones" : estado === "nueva" ? "Hay una versión nueva" : estado === "beta" ? "Versión de prueba (beta)" : estado === "alDia" ? "IslaUI está al día"
        : estado === "listo" ? "¡Listo!" : estado === "error" ? "Algo no salió bien" : "Actualizaciones"
    readonly property string subtitulo: estado === "instalando" ? detalle : estado === "buscando" || estado === "descargando" ? "Un momento."
        : estado === "nueva" ? (destino !== "" ? "IslaUI " + destino + " está disponible" : aviso)
        : estado === "beta" ? "Se encontró IslaUI " + destino + " beta"
        : estado === "alDia" ? (o.en_beta ? "Tienes la beta más reciente" : "Tienes la versión " + numero + ".") : estado === "listo" ? aviso
        : estado === "error" ? "Mira el detalle abajo" : o.en_beta ? "Tu versión actual (beta)" : "Tienes la versión " + numero + "."

    // la versión sobre el agua, qué está pasando y lo que se puede hacer, sin tarjeta y centrado
    Marea {
        anchors.horizontalCenter: parent.horizontalCenter
        width: Math.min(520, u.width); height: width / 2
        version: u.numero
        buscando: u.trabajando
        ahorrar: !!u.o.fondosQuietos
    }
    Column {
        width: parent.width; spacing: 5
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            Behavior on width { NumberAnimation { duration: 350; easing.type: Easing.OutCubic } }
            Item {   // palomita de «al día»
                anchors.verticalCenter: parent.verticalCenter
                width: u.verde ? 38 : 0; height: 28
                Behavior on width { NumberAnimation { duration: 350; easing.type: Easing.OutCubic } }
                Rectangle {
                    width: 28; height: 28; radius: 14
                    color: "#22cdb8ff"; border.width: 1.5; border.color: Theme.dark ? "#cdb8ff" : "#6d4fd0"
                    opacity: u.verde ? 1 : 0; scale: u.verde ? 1 : 0.4
                    Behavior on opacity { NumberAnimation { duration: 350 } }
                    Behavior on scale { NumberAnimation { duration: 450; easing.type: Easing.OutBack } }
                    TextoCristal { anchors.centerIn: parent; texto: "✓"; tam: 17 }
                }
            }
            TextoCristal {
                anchors.verticalCenter: parent.verticalCenter
                texto: u.titulo; tam: 26
                scale: Math.min(1, (u.width - 70) / implicitWidth)
            }
        }
        Label { width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight; text: u.subtitulo; color: Theme.sub; font.pixelSize: 15 }
    }
    Item {   // botón o barra, en el mismo sitio
        width: parent.width; height: 52
        BotonIsla {
            readonly property bool libre: !u.trabajando && u.estado !== "listo"
            anchors.horizontalCenter: parent.horizontalCenter; y: 4
            visible: opacity > 0; enabled: libre
            opacity: libre ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 300 } }
            text: u.estado === "nueva" ? "Descargar e instalar" : u.estado === "beta" ? "Instalar beta" : "Buscar actualizaciones"
            onClicked: u.estado === "nueva" ? u.instalar(false) : u.estado === "beta" ? avisoBeta.open() : u.comprobar()
        }
        Rectangle {
            id: riel
            readonly property bool mide: u.estado === "instalando"
            anchors.horizontalCenter: parent.horizontalCenter
            y: 22; width: Math.min(320, u.width - 120); height: 6; radius: 3
            color: Theme.ctl
            visible: opacity > 0
            opacity: u.trabajando ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 300 } }
            property real v: u.progreso
            Behavior on v { NumberAnimation { duration: 650; easing.type: Easing.OutCubic } }
            property real vaiven: 0
            SequentialAnimation on vaiven {
                running: u.buscando; loops: Animation.Infinite
                NumberAnimation { from: 0; to: 1; duration: 1100; easing.type: Easing.InOutSine }
                NumberAnimation { from: 1; to: 0; duration: 1100; easing.type: Easing.InOutSine }
            }
            Rectangle {
                x: riel.mide ? 0 : riel.vaiven * (riel.width - width)
                width: riel.mide ? Math.max(height, riel.width * riel.v) : 100; height: parent.height; radius: 3
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: "#aed6ff" }
                    GradientStop { position: 0.5; color: "#cdb8ff" }
                    GradientStop { position: 1; color: "#f5b2e6" }
                }
            }
            Label {
                visible: riel.mide
                anchors.left: parent.right; anchors.leftMargin: 12; anchors.verticalCenter: parent.verticalCenter
                text: Math.round(riel.v * 100) + "%"; color: Theme.text; font.pixelSize: 14; font.weight: Font.Bold
            }
        }
    }
    Rectangle {   // la versión instalada es beta: se ve en cualquier momento
        id: sello
        visible: !!u.o.en_beta && !u.conDestino
        anchors.horizontalCenter: parent.horizontalCenter
        width: selloTexto.implicitWidth + 30; height: 28; radius: 14
        color: Qt.alpha("#ff9f0a", 0.2); border.color: Qt.alpha("#ff9f0a", 0.6)
        Label { id: selloTexto; anchors.centerIn: parent; text: "BETA"; color: Theme.dark ? "#ffb340" : "#8a5300"; font.pixelSize: 13; font.weight: Font.ExtraBold; font.letterSpacing: 1.5 }
    }
    Item {
        width: parent.width; height: 0; z: 5
        // confeti al actualizar
        Item {
            id: fiesta
            x: parent.width / 2 - 150; y: -300; width: 300; height: 300
            property real f: 0
            NumberAnimation { id: confeti; target: fiesta; property: "f"; from: 0; to: 1; duration: 1700; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.32, 0.72, 0, 1, 1, 1] }
            visible: f > 0 && f < 1
            Repeater {
                model: 44
                delegate: Rectangle {
                    required property int index
                    readonly property real a: index * 2.39996
                    readonly property real d: 90 + (index * 53) % 140
                    width: 5 + index % 4; height: width * 2.2; radius: width / 2
                    x: 150 + Math.cos(a) * d * fiesta.f * 1.25
                    y: 150 + Math.sin(a) * d * fiesta.f + 110 * fiesta.f * fiesta.f
                    rotation: index * 40 + fiesta.f * 420 * (index % 2 ? 1 : -1)
                    color: ["#35d6ff", "#a98bff", "#ff62b8", "#ffd166", "#35e0a1"][index % 5]
                    opacity: 1 - Math.pow(fiesta.f, 3)
                }
            }
        }
    }

    Label {
        width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap
        color: u.verde ? (Theme.dark ? "#4be37a" : "#1d7f37") : Theme.sub
        font.pixelSize: u.verde ? 16 : 13; font.weight: u.verde ? Font.DemiBold : Font.Normal
        visible: text !== ""
        text: u.estado === "instalando" ? "La barra se reiniciará un momento al terminar."
            : u.estado === "listo" ? ["✓ Actualización instalada"].concat(u.o.en_beta ? ["Estás en una versión beta: puede tener fallos. La estable te llegará como actualización."] : [], u.avisos, u.hayNovedades ? ["Abriendo las novedades…"] : []).join("\n")
            : u.estado === "beta" ? "¿Quieres instalarla?"
            : u.estado === "error" ? u.aviso : ""
    }

    GButton {
        anchors.horizontalCenter: parent.horizontalCenter
        visible: u.estado === "error" && u.pagina !== ""; text: "Abrir la página"; onClicked: Qt.openUrlExternally(u.pagina)
    }
    Popup {   // antes de instalar una beta hay que aceptar que puede fallar
        id: avisoBeta
        parent: Overlay.overlay
        anchors.centerIn: parent
        width: Math.min(440, parent.width - 40); padding: 26
        modal: true; focus: true
        Overlay.modal: Rectangle { color: "#80000000"; Behavior on opacity { NumberAnimation { duration: 200 } } }
        enter: Transition {
            NumberAnimation { property: "scale"; from: 0.86; to: 1; duration: 420; easing.type: Easing.OutBack }
            NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 220 }
        }
        exit: Transition {
            NumberAnimation { property: "scale"; to: 0.92; duration: 160; easing.type: Easing.InCubic }
            NumberAnimation { property: "opacity"; to: 0; duration: 160 }
        }
        background: Rectangle {
            radius: 26
            color: Theme.popup
            border.color: Theme.line
        }
        contentItem: Column {
            spacing: 14
            Label { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: "Es una versión de prueba"; color: Theme.text; font.pixelSize: 21; font.weight: Font.ExtraBold }
            Label {
                width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap
                color: Theme.sub; font.pixelSize: 14; lineHeight: 1.2
                text: "Puede tener fallos, cosas sin terminar o cerrarse sola.\n\nSi algo falla, crea un reporte en IslaUI → Sistema. Para volver a la versión estable, baja su instalador desde GitHub y ejecútalo."
            }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 8; topPadding: 4
                GButton { text: "Cancelar"; onClicked: avisoBeta.close() }
                GButton { primary: true; text: "Aceptar y continuar"; onClicked: { avisoBeta.close(); u.instalar(true) } }
            }
        }
    }
    Card {   // qué trae: solo cuando hay algo por instalar
        id: tarjeta
        width: parent.width
        visible: (u.estado === "nueva" || u.estado === "beta") && u.cosas.length > 0
        onVisibleChanged: if (visible) asoma.restart()
        NumberAnimation { id: asoma; target: tarjeta; property: "opacity"; from: 0; to: 1; duration: 420; easing.type: Easing.OutCubic }
        Item {
            width: parent.width
            height: lista.implicitHeight + 32
            clip: true
            Behavior on height { NumberAnimation { duration: 360; easing.type: Easing.OutCubic } }
            Column {
                id: lista
                x: 18; y: 16; width: parent.width - 36; spacing: 12
                Item {
                    width: parent.width; height: 24
                    Label { anchors.verticalCenter: parent.verticalCenter; text: "Novedades de la " + u.cosasDe; textFormat: Text.PlainText; color: Theme.text; font.pixelSize: 16; font.weight: Font.Bold }
                    Rectangle {
                        readonly property color tinta: u.estado === "beta" ? "#ff9f0a" : "#30d158"
                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                        width: canal.implicitWidth + 22; height: 24; radius: 12
                        color: Qt.alpha(tinta, 0.2)
                        Label { id: canal; anchors.centerIn: parent; text: u.estado === "beta" ? "Beta" : "Estable"; color: Theme.dark ? parent.tinta : Qt.darker(parent.tinta, 1.8); font.pixelSize: 12; font.weight: Font.Bold }
                    }
                }
                Rectangle {
                    visible: u.cuidado !== ""
                    width: parent.width; height: ojo.implicitHeight + 20; radius: 12
                    color: Qt.alpha("#ff9f0a", 0.16)
                    Label { id: ojo; x: 12; y: 10; width: parent.width - 24; wrapMode: Text.WordWrap; textFormat: Text.PlainText; text: "Aviso: " + u.cuidado; color: Theme.text; font.pixelSize: 13 }
                }
                Repeater {
                    model: u.todas ? u.cosas : u.cosas.slice(0, 3)
                    delegate: Item {
                        required property var modelData
                        width: lista.width; height: textos.implicitHeight
                        Rectangle { y: 5; width: 9; height: 9; radius: 4.5; color: /^#[0-9a-fA-F]{6}$/.test(modelData.color) ? modelData.color : "#0a84ff" }
                        Column {
                            id: textos
                            x: 20; width: parent.width - 20; spacing: 2
                            Label { width: parent.width; wrapMode: Text.WordWrap; textFormat: Text.PlainText; text: modelData.titulo; color: Theme.text; font.pixelSize: 14; font.weight: Font.DemiBold }
                            Label { width: parent.width; wrapMode: Text.WordWrap; textFormat: Text.PlainText; text: modelData.texto; color: Theme.sub; font.pixelSize: 13 }
                        }
                    }
                }
                AbstractButton {
                    visible: u.cosas.length > 3
                    contentItem: Label { text: u.todas ? "Ver menos" : "Ver todo (" + (u.cosas.length - 3) + " más)"; color: Theme.accent; font.pixelSize: 13; font.weight: Font.DemiBold }
                    onClicked: u.todas = !u.todas
                }
            }
        }
    }
    Card {
        width: parent.width
        TextRow {
            width: parent.width; first: true
            label: "Repositorio en GitHub"; sub: "Donde se publican las versiones."
            TextField {
                id: repo
                width: 230; text: u.o.repo || ""; placeholderText: "usuario/IslaUI"
                color: Theme.text; placeholderTextColor: Theme.sub
                background: Rectangle { radius: height / 2; color: Theme.ctl; border.color: repo.activeFocus ? Theme.accent : Theme.line }
                leftPadding: 12
                onAccepted: u.comprobar()
            }
        }
        TextRow {
            width: parent.width
            label: "Avisarme de versiones nuevas"; sub: "Una notificación cuando llegue. Consulta GitHub cada 30 minutos."
            GSwitch {
                checked: u.o.avisos !== false
                onToggled: { var g = u.parse(Backend.run("python3", [u.script, "set", "avisos", checked ? "1" : "0"])); if (g) u.o = g }
            }
        }
    }
}
