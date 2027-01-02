// Instalador de IslaUI: ventana de cristal con cinco pasos
import QtQuick
import QtQuick.Window

Window {
    id: win
    width: 940; height: 640
    minimumWidth: width; maximumWidth: width; minimumHeight: height; maximumHeight: height
    visible: true
    color: "transparent"
    flags: Qt.Window | Qt.FramelessWindowHint
    title: "Instalar IslaUI"

    property int page: 0
    property bool removing: false
    readonly property bool actualizando: !!motor.actualizar
    property bool failed: false
    property string error: ""
    property string stepText: "Empezando…"
    property string lastLine: ""
    property real progress: 0
    property var warnings: []
    // el recorrido dura lo que tardan las escenas: se ven todas aunque la instalación acabe antes
    readonly property int recorrido: features.length * 5000
    property real tour: 1
    property bool waiting: false         // todo instalado, falta terminar el recorrido
    NumberAnimation {
        id: tourAnim
        target: win; property: "tour"; from: 0; to: 1; duration: win.recorrido
        onFinished: if (win.waiting) { win.waiting = false; win.page = 4 }
    }
    property string tuberia: ""          // no vacía mientras sudo espera la contraseña
    property int intentos: 0
    function responder(aceptar) {
        motor.clave(tuberia, campo.text, aceptar)
        campo.text = ""; tuberia = ""
    }
    readonly property color ink: "#f4f4f6"
    readonly property color soft: "#b4b4bc"
    readonly property color accent: "#0a84ff"

    property bool installed: motor.instalado
    // rendimiento: lo que ya tenías o, si es la primera vez, lo recomendado para este equipo
    readonly property var equipo: { try { return JSON.parse(motor.equipo) } catch (e) { return ({}) } }
    property string perfil: equipo.actual === "personalizado" ? "" : (equipo.actual || equipo.recomendado || "completo")
    property int antes: 1                // la pantalla desde la que se llegó al rendimiento
    // lo experimental (el bloqueo) viene sin marcar: lo activa quien quiera probarlo
    function preguntar() { antes = page; page = 5 }
    property int back: 1                 // a dónde vuelve «Atrás» desde las opciones
    // solo lo nuevo: [color, título, texto, escena del carrusel]
    readonly property var features: [
        ["#8a7cff", "Cambio de cara", "Nuevo logo, iconos de cristal, otra pantalla de inicio y sonidos propios.", "cara"],
        ["#0a84ff", "Centro de control nuevo", "Ocupa toda la pantalla: tus avisos a la izquierda, widgets en medio y los controles a la derecha.", "centro"],
        ["#30d158", "Más cosas a la mano", "Wi‑Fi, Bluetooth, el volumen de cada app, luz nocturna, grabar la pantalla y compartir internet.", "dentro"],
        ["#bf5af2", "Widgets que se apilan", "Acomódalos donde quieras. Si sueltas uno encima de otro, se hace una pila.", "widgets"],
        ["#ff375f", "IslaStage con varias ventanas", "Marca la casilla de una ventana y la dejas a un lado de la que estás usando.", "stage"],
        ["#ff9f0a", "Reloj", "Alarmas, cronómetro, reloj mundial y temporizadores que ves en la isla.", "reloj"],
        ["#30d158", "Avisos de dispositivos", "Conectas los audífonos, un control o el celular y la isla te dice cuánta pila les queda.", "avisos"],
        ["#64d2ff", "Fondos nuevos", "Fondos en 4K, uno con el mar en movimiento y un selector más cómodo.", "fondos"]
    ]
    // marca las opciones: al actualizar no se toca la colocación de la barra ni del panel
    function choose(update) {
        for (var i = 0; i < options.count; i++) {
            var k = options.get(i).key
            options.setProperty(i, "on", k !== "bloqueo" && (k !== "voz" || motor.tieneVoz) && !(update && (k === "barra" || k === "panel")))
        }
    }

    function start(args) {
        waiting = false
        if (removing || actualizando) { tourAnim.stop(); tour = 1 } else tourAnim.restart()
        carrusel.actual = 0; intentos = 0; tuberia = ""
        failed = false; error = ""; progress = 0; warnings = []; page = 3
        motor.ejecutar(args)
    }
    function install() {
        var parts = []
        for (var i = 0; i < options.count; i++) {
            var o = options.get(i)
            if (o.on && (o.key !== "chrome" || motor.hayChrome)) parts.push(o.key)
        }
        // sin barra nueva no se retira el panel: te quedarías sin ninguna
        if (parts.indexOf("barra") < 0) parts = parts.filter(k => k !== "panel")
        if (perfil) parts.push("perfil:" + perfil)
        if (parts.some(p => p.indexOf("perfil:") !== 0)) { removing = false; start(["instalar"].concat(parts)) }
    }
    Component.onCompleted: if (actualizando) start(["instalar"].concat(motor.actualizar.split(" ")))
    onClosing: (close) => { if (motor.ocupado()) close.accepted = false }

    Connections {
        target: motor
        function onLinea(t) {
            var m = t.match(/^@@PASO (\d+) (\d+) (.*)$/)
            if (m) { win.stepText = m[3]; win.progress = (m[1] - 1) / m[2] }
            else if (t.indexOf("@@CLAVE ") === 0) { win.tuberia = t.substring(8); win.intentos++; campo.forceActiveFocus() }
            else if (t.indexOf("@@ERROR ") === 0) win.error = t.substring(8)
            else if (t.indexOf("@@AVISO ") === 0) win.warnings = win.warnings.concat([t.substring(8)])
            else if (t !== "" && t !== "@@LISTO") win.lastLine = t
        }
        function onFin(code) {
            win.failed = code !== 0
            win.tuberia = ""; campo.text = ""
            if (!win.failed) { win.progress = 1; win.installed = !win.removing }
            if (!win.failed && tourAnim.running) { win.waiting = true; win.stepText = "Ya casi…"; return }
            tourAnim.stop()
            win.page = 4
        }
    }

    ListModel {
        id: options
        ListElement { key: "isla"; name: "Dynamic Island"; desc: "La barra de arriba, el dock, el centro de control y el asistente (beta)"; on: true }
        ListElement { key: "voz"; name: "Voz natural del asistente"; desc: "Se descarga de PyPI y Hugging Face y ocupa unos 400 MB. Sin ella usa la voz del sistema"; on: false }
        ListElement { key: "apps"; name: "Aplicaciones de Isla"; desc: "Configuración, Archivos y Terminal, ancladas al dock"; on: true }
        ListElement { key: "desenfoque"; name: "Desenfoque de cristal"; desc: "Lo que hay detrás de la barra y los menús se ve borroso"; on: true }
        ListElement { key: "tema"; name: "Tema Isla en las aplicaciones"; desc: "Cambia ventanas, botones e iconos. Pide tu contraseña"; on: true }
        ListElement { key: "bloqueo"; name: "Bloqueo y apagado (experimental)"; desc: "Otra pantalla de bloqueo. La hemos probado en pocos equipos"; on: false }
        ListElement { key: "marca"; name: "Marca IslaUI"; desc: "Logo, «Acerca de» y pantalla de arranque animada"; on: true }
        ListElement { key: "chrome"; name: "Google Chrome con semáforo"; desc: "Cierra Chrome antes de instalar"; on: true }
        ListElement { key: "barra"; name: "Colocar la barra y el dock"; desc: "Pone la barra y el dock en tu escritorio"; on: true }
        ListElement { key: "panel"; name: "Retirar el panel de Plasma"; desc: "Para que no queden dos barras. Guardo una copia"; on: true }
    }

    component Btn: Rectangle {
        id: b
        property string text: ""
        property bool primary: false
        signal clicked()
        width: label.implicitWidth + 48; height: 40; radius: 20
        color: primary ? (ma.containsMouse ? "#2b95ff" : win.accent) : Qt.rgba(1, 1, 1, ma.containsMouse ? 0.18 : 0.10)
        border.width: 1; border.color: Qt.rgba(1, 1, 1, primary ? 0.30 : 0.16)
        scale: ma.pressed ? 0.95 : 1
        Behavior on scale { NumberAnimation { duration: 120 } }
        Behavior on color { ColorAnimation { duration: 140 } }
        Item {
            anchors.fill: parent; anchors.leftMargin: parent.radius; anchors.rightMargin: parent.radius; clip: true; visible: b.primary
            Rectangle {
                width: 34; height: parent.height * 2.4; y: -parent.height * 0.7; rotation: 22; color: "white"; opacity: 0.18
                SequentialAnimation on x {
                    running: b.primary && b.visible; loops: Animation.Infinite
                    NumberAnimation { from: -60; to: b.width; duration: 900; easing.type: Easing.InOutSine }
                    PauseAnimation { duration: 2200 }
                }
            }
        }
        Text { id: label; anchors.centerIn: parent; text: b.text; color: "white"; font.pixelSize: 14; font.weight: Font.DemiBold }
        MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: b.clicked() }
    }
    component Title: Text { color: win.ink; font.pixelSize: 27; font.weight: Font.Bold; anchors.horizontalCenter: parent.horizontalCenter }
    component Page: Item {
        property int n: 0
        anchors.fill: parent
        visible: opacity > 0.01
        scale: win.page === n ? 1 : 0.96
        Behavior on scale { NumberAnimation { duration: 420; easing.type: Easing.OutCubic } }
        opacity: win.page === n ? 1 : 0
        enabled: win.page === n
        transform: Translate {
            x: win.page === n ? 0 : (win.page < n ? 40 : -40)
            Behavior on x { NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }
        }
        Behavior on opacity { NumberAnimation { duration: 260 } }
    }

    Item {
        anchors.fill: parent
        Fondo { anchors.fill: parent; calma: win.page === 0 ? 0 : 1 }
        MouseArea { anchors.fill: parent; onPressed: win.startSystemMove() }

        Row {
            x: 20; y: 20; spacing: 8; z: 2
            Repeater {
                model: ["#ff5f57", "#febc2e"]
                Rectangle {
                    required property string modelData
                    required property int index
                    width: 14; height: 14; radius: 7; color: modelData
                    MouseArea { anchors.fill: parent; anchors.margins: -4; onClicked: index === 0 ? win.close() : win.showMinimized() }
                }
            }
        }

        Item {
            anchors.fill: parent; anchors.margins: 36; anchors.topMargin: 48

            // 0 · bienvenida
            Page {
                id: portada
                n: 0
                // cada cosa llega en su turno
                component Llega: Item {
                    id: ll
                    default property alias dentro: caja.data
                    property int turno: 0
                    property real v: 0
                    width: caja.childrenRect.width; height: caja.childrenRect.height
                    anchors.horizontalCenter: parent.horizontalCenter
                    opacity: Math.min(1, v)
                    transform: Translate { y: (1 - ll.v) * 26 }
                    SequentialAnimation on v {
                        PauseAnimation { duration: 250 + ll.turno * 150 }
                        NumberAnimation { to: 1; duration: 620; easing.type: Easing.OutBack; easing.overshoot: 1.2 }
                    }
                    Item { id: caja; width: childrenRect.width; height: childrenRect.height }
                }
                Column {
                    anchors.centerIn: parent; anchors.verticalCenterOffset: -12; spacing: 12
                    Llega {
                        Item {
                            id: flota
                            width: 190; height: 190
                            Repeater {          // ondas que salen del logo
                                model: 3
                                Rectangle {
                                    id: onda
                                    required property int index
                                    anchors.centerIn: parent; width: 176; height: 176; radius: 42
                                    color: "transparent"; border.width: 2; border.color: "#b9a8ff"; opacity: 0
                                    SequentialAnimation {
                                        running: win.page === 0; loops: Animation.Infinite
                                        PauseAnimation { duration: onda.index * 900 }
                                        ParallelAnimation {
                                            NumberAnimation { target: onda; property: "scale"; from: 0.96; to: 1.22; duration: 2700; easing.type: Easing.OutCubic }
                                            NumberAnimation { target: onda; property: "opacity"; from: 0.55; to: 0; duration: 2700 }
                                        }
                                        PauseAnimation { duration: (2 - onda.index) * 900 }
                                    }
                                }
                            }
                            Image {
                                anchors.horizontalCenter: parent.horizontalCenter
                                source: "logo.png"; mipmap: true; sourceSize: Qt.size(384, 384); width: 176; height: 176
                                SequentialAnimation on y {
                                    loops: Animation.Infinite
                                    NumberAnimation { from: 10; to: 0; duration: 2200; easing.type: Easing.InOutSine }
                                    NumberAnimation { to: 10; duration: 2200; easing.type: Easing.InOutSine }
                                }
                            }
                        }
                    }
                    Llega { turno: 1; Image { source: "nombre.png"; width: 220; height: 109; mipmap: true } }
                    Llega { turno: 2; Text { text: "Transforma tu aburrido escritorio"; color: "#e4e1fa"; font.pixelSize: 18 } }
                    Llega {
                        turno: 3
                        Text {
                            text: (motor.version ? "Versión " + motor.version + " · " : "") + "Basada en " + motor.distro + " y KDE Plasma · Hecha por Julian G"
                            color: "#a9d2ff"; font.pixelSize: 13; font.weight: Font.DemiBold
                        }
                    }
                    Item { width: 1; height: 6 }
                    Llega {
                        turno: 4
                        Column {
                            spacing: 12
                            Text {
                                visible: win.installed; anchors.horizontalCenter: parent.horizontalCenter
                                text: "✓  Ya tienes IslaUI"; color: "#5ee07e"; font.pixelSize: 14; font.weight: Font.DemiBold
                            }
                            Btn {
                                visible: !win.installed; text: "Instalar"; primary: true; anchors.horizontalCenter: parent.horizontalCenter
                                width: 220; height: 46; radius: 23
                                onClicked: { win.choose(false); win.back = 1; win.page = 1 }
                            }
                            Row {
                                visible: win.installed && !confirm.visible; spacing: 12; anchors.horizontalCenter: parent.horizontalCenter
                                Btn { text: "Desinstalar"; onClicked: confirm.visible = true }
                                Btn { text: "Lo nuevo"; onClicked: { win.choose(true); win.back = 0; win.page = 1 } }
                                Btn { text: "Actualizar"; primary: true; onClicked: { win.choose(true); win.back = 0; win.page = 2 } }
                            }
                            Row {
                                id: confirm
                                visible: false; spacing: 10; anchors.horizontalCenter: parent.horizontalCenter
                                Btn { text: "Sí, dejar todo como antes"; onClicked: { confirm.visible = false; win.removing = true; win.start(["desinstalar"]) } }
                                Btn { text: "No"; onClicked: confirm.visible = false }
                            }
                        }
                    }
                }
            }

            // 1 · lo nuevo
            Page {
                n: 1
                Title { text: "Qué hay de nuevo" }
                Carrusel {
                    id: muestra
                    y: 50; width: parent.width; height: 374
                    novedades: win.features
                    activo: win.page === 1
                    visible: win.page === 1 || parent.opacity > 0.01
                }
                Btn { anchors.left: parent.left; anchors.bottom: parent.bottom; text: "Atrás"; onClicked: win.page = 0 }
                Row {
                    anchors.right: parent.right; anchors.bottom: parent.bottom; spacing: 12
                    Btn { text: "Elegir qué instalar"; onClicked: { if (!win.installed) win.back = 1; win.page = 2 } }
                    Btn { text: win.installed ? "Actualizar todo" : "Instalar todo"; primary: true; onClicked: { win.choose(win.installed); win.preguntar() } }
                }
            }

            // 2 · opciones
            Page {
                n: 2
                Title { text: "Elige qué instalar" }
                Column {
                    y: 46; width: parent.width; spacing: 4
                    Repeater {
                        model: options
                        delegate: Rectangle {
                            required property string key
                            required property string name
                            required property string desc
                            required property bool on
                            required property int index
                            readonly property bool usable: key !== "chrome" || motor.hayChrome
                            readonly property bool active: on && usable
                            id: fila
                            width: parent.width; height: 42; radius: 14
                            color: Qt.rgba(1, 1, 1, sobre.containsMouse ? 0.13 : 0.08)
                            Behavior on color { ColorAnimation { duration: 140 } }
                            property real v: win.page === 2 ? 1 : 0
                            Behavior on v { SequentialAnimation { PauseAnimation { duration: fila.index * 35 } NumberAnimation { duration: 380; easing.type: Easing.OutCubic } } }
                            opacity: v * (usable ? 1 : 0.45)
                            transform: Translate { x: (1 - fila.v) * 40 }
                            Column {
                                x: 18; anchors.verticalCenter: parent.verticalCenter; spacing: 2
                                Text { text: name; color: win.ink; font.pixelSize: 14; font.weight: Font.DemiBold }
                                Text { text: usable ? desc : "Chrome no está instalado"; color: win.soft; font.pixelSize: 12 }
                            }
                            Rectangle {
                                anchors.right: parent.right; anchors.rightMargin: 16; anchors.verticalCenter: parent.verticalCenter
                                width: 50; height: 28; radius: 14
                                color: active ? "#30d158" : Qt.rgba(1, 1, 1, 0.18)
                                Behavior on color { ColorAnimation { duration: 180 } }
                                Rectangle {
                                    y: 3; width: 22; height: 22; radius: 11; color: "white"
                                    x: active ? 25 : 3
                                    Behavior on x { NumberAnimation { duration: 260; easing.type: Easing.OutBack } }
                                }
                            }
                            MouseArea {
                                id: sobre
                                hoverEnabled: true
                                anchors.fill: parent; enabled: usable; cursorShape: Qt.PointingHandCursor
                                onClicked: { options.setProperty(index, "on", !on) }
                            }
                        }
                    }
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: 6
                    width: 560; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap
                    color: win.soft; font.pixelSize: 11
                    text: "Para " + motor.sistema + ".\nPara el clima se consulta internet y se envían las redes Wi‑Fi cercanas, así sabe dónde estás."
                }
                Btn { anchors.left: parent.left; anchors.bottom: parent.bottom; text: "Atrás"; onClicked: win.page = win.back }
                Btn { anchors.right: parent.right; anchors.bottom: parent.bottom; text: win.installed ? "Actualizar" : "Instalar"; primary: true; onClicked: win.preguntar() }
            }

            // 5 · rendimiento: se recomienda según el equipo
            Page {
                n: 5
                Title { text: "¿Qué tan potente es tu equipo?" }
                Text {
                    y: 46; anchors.horizontalCenter: parent.horizontalCenter; color: win.soft; font.pixelSize: 14
                    text: [win.equipo.cpu, win.equipo.hilos ? win.equipo.hilos + " hilos" : "", win.equipo.ram ? win.equipo.ram + " GB de memoria" : ""].filter(Boolean).join(" · ")
                }
                Row {
                    y: 112; anchors.horizontalCenter: parent.horizontalCenter; spacing: 16
                    Repeater {
                        model: [["completo", "Completo", "#0a84ff", "Con todo: cristal, animaciones y colores en movimiento."],
                                ["equilibrado", "Equilibrado", "#30d158", "Se ve igual, pero gasta menos: la Terminal deja sus colores quietos."],
                                ["ligero", "Ligero", "#ff9f0a", "Sin desenfoque y con animaciones más cortas. Para compus modestas."]]
                        delegate: Rectangle {
                            id: opcion
                            required property var modelData
                            required property int index
                            property real v: win.page === 5 ? 1 : 0
                            Behavior on v { SequentialAnimation { PauseAnimation { duration: opcion.index * 110 } NumberAnimation { duration: 460; easing.type: Easing.OutBack } } }
                            opacity: Math.min(1, v)
                            transform: Translate { y: (1 - opcion.v) * 40 }
                            readonly property bool elegido: win.perfil === modelData[0]
                            width: 270; height: 230; radius: 24
                            color: Qt.rgba(1, 1, 1, elegido ? 0.14 : (encima.containsMouse ? 0.10 : 0.06))
                            border.width: elegido ? 2 : 1; border.color: elegido ? win.accent : Qt.rgba(1, 1, 1, 0.12)
                            scale: encima.pressed ? 0.97 : elegido ? 1.03 : 1
                            Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack } }
                            Behavior on color { ColorAnimation { duration: 160 } }
                            Column {
                                x: 22; y: 24; width: parent.width - 44; spacing: 12
                                Rectangle { width: 40; height: 10; radius: 5; color: opcion.modelData[2] }
                                Text { text: opcion.modelData[1]; color: win.ink; font.pixelSize: 21; font.weight: Font.Bold }
                                Text { width: parent.width; text: opcion.modelData[3]; color: win.soft; font.pixelSize: 13; wrapMode: Text.WordWrap; lineHeight: 1.15 }
                            }
                            Rectangle {
                                visible: win.equipo.recomendado === opcion.modelData[0]
                                anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: 18
                                width: rec.implicitWidth + 24; height: 26; radius: 13; color: win.accent
                                Text { id: rec; anchors.centerIn: parent; text: "Recomendado"; color: "white"; font.pixelSize: 12; font.weight: Font.DemiBold }
                            }
                            MouseArea { id: encima; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.perfil = opcion.modelData[0] }
                        }
                    }
                }
                Text {   // que se sepa antes de instalar
                    visible: win.equipo.recomendado === "ligero"
                    y: 354; anchors.horizontalCenter: parent.horizontalCenter; color: "#ff9f0a"; font.pixelSize: 13; font.weight: Font.DemiBold
                    text: "Tu equipo es modesto. IslaUI va a funcionar, pero puede que a ratos se trabe."
                }
                Text {
                    y: 382; anchors.horizontalCenter: parent.horizontalCenter; color: win.soft; font.pixelSize: 12
                    text: (win.perfil ? "" : "Dejo tus ajustes como los tienes. ") + "Lo cambias cuando quieras en Configuración de Isla → IslaUI → Rendimiento."
                }
                Btn { anchors.left: parent.left; anchors.bottom: parent.bottom; text: "Atrás"; onClicked: win.page = win.antes }
                Btn { anchors.right: parent.right; anchors.bottom: parent.bottom; text: win.installed ? "Actualizar" : "Instalar"; primary: true; onClicked: win.install() }
            }

            // 3 · progreso, con el recorrido por las novedades
            Page {
                n: 3
                Title { text: win.removing ? "Desinstalando…" : win.actualizando ? "Actualizando IslaUI…" : "Instalando IslaUI…" }
                Carrusel {
                    id: carrusel
                    y: 46; width: parent.width; height: 374
                    novedades: win.features
                    activo: win.page === 3 && !win.removing
                    visible: !win.removing
                }
                Image {
                    visible: win.removing; anchors.centerIn: parent
                    source: "logo.png"; sourceSize: Qt.size(192, 192); width: 96; height: 96
                }
                // contraseña: ocupa el sitio del avance, sin tapar las novedades
                Rectangle {
                    visible: win.tuberia !== ""
                    anchors.bottom: parent.bottom; width: parent.width; height: 104; radius: 22
                    color: Qt.rgba(1, 1, 1, 0.08); border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.18)
                    Text {
                        x: 22; y: 16
                        text: win.intentos > 1 ? "Contraseña incorrecta. Inténtalo otra vez" : "Pon tu contraseña para seguir"
                        color: win.intentos > 1 ? "#ff9f0a" : win.ink; font.pixelSize: 14; font.weight: Font.DemiBold
                    }
                    Rectangle {
                        x: 18; y: 48; width: parent.width - 300; height: 40; radius: 20
                        color: Qt.rgba(0, 0, 0, 0.30); border.width: 1
                        border.color: campo.activeFocus ? win.accent : Qt.rgba(1, 1, 1, 0.18)
                        TextInput {
                            id: campo
                            anchors.fill: parent; anchors.leftMargin: 16; anchors.rightMargin: 16
                            verticalAlignment: TextInput.AlignVCenter; clip: true
                            echoMode: TextInput.Password; color: "white"; font.pixelSize: 15
                            onAccepted: win.responder(true)
                            Keys.onEscapePressed: win.responder(false)
                        }
                    }
                    Row {
                        anchors.right: parent.right; anchors.rightMargin: 18; y: 48; spacing: 10
                        Btn { text: "Cancelar"; onClicked: win.responder(false) }
                        Btn { text: "Continuar"; primary: true; onClicked: win.responder(true) }
                    }
                }
                Column {
                    visible: win.tuberia === ""
                    anchors.bottom: parent.bottom; width: parent.width; spacing: 7
                    Text { width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight; text: win.stepText; color: win.ink; font.pixelSize: 14; font.weight: Font.DemiBold }
                    Rectangle {
                        width: parent.width; height: 10; radius: 5; color: Qt.rgba(1, 1, 1, 0.14); clip: true
                        Rectangle {
                            height: parent.height; radius: 5; color: win.accent
                            // se suavizan los saltos del avance, no el ancho: el recorrido cambia en cada fotograma
                            // y una animación sobre el ancho se reiniciaba sin llegar a moverse
                            property real avance: win.progress
                            Behavior on avance { NumberAnimation { duration: 500; easing.type: Easing.OutCubic } }
                            width: Math.max(10, parent.width * Math.min(avance, win.tour))
                        }
                        // destello: se nota que sigue trabajando en los pasos largos
                        Rectangle {
                            width: 90; height: parent.height; radius: 5
                            gradient: Gradient {
                                orientation: Gradient.Horizontal
                                GradientStop { position: 0; color: "transparent" }
                                GradientStop { position: 0.5; color: Qt.rgba(1, 1, 1, 0.45) }
                                GradientStop { position: 1; color: "transparent" }
                            }
                            NumberAnimation on x { from: -90; to: 868; duration: 1700; loops: Animation.Infinite; running: win.page === 3 }
                        }
                    }
                    Text { width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight; text: win.lastLine; color: win.soft; font.pixelSize: 11 }
                }
            }

            // 4 · final
            Page {
                n: 4
                Column {
                    anchors.centerIn: parent; spacing: 18; width: 620
                    Rectangle {
                        id: sello
                        width: 84; height: 84; radius: 42; anchors.horizontalCenter: parent.horizontalCenter
                        color: win.failed ? "#ff453a" : "#30d158"
                        scale: win.page === 4 ? 1 : 0.2
                        Behavior on scale { NumberAnimation { duration: 700; easing.type: Easing.OutElastic } }
                        Repeater {
                            model: 14
                            Rectangle {
                                id: burbuja
                                required property int index
                                property real v: 0
                                readonly property real a: index * Math.PI * 2 / 14
                                width: 7 + index % 3 * 3; height: width; radius: width / 2
                                color: ["#64d2ff", "#bf5af2", "#ffd60a", "#ff375f"][index % 4]
                                x: 42 - width / 2 + Math.cos(a) * (44 + 120 * v); y: 42 - height / 2 + Math.sin(a) * (44 + 70 * v)
                                opacity: 1 - v; visible: v > 0 && !win.failed
                                NumberAnimation on v { running: win.page === 4 && !win.failed && !win.removing; from: 0; to: 1; duration: 1300 + burbuja.index * 40; easing.type: Easing.OutCubic }
                            }
                        }
                        Text { anchors.centerIn: parent; text: win.failed ? "!" : "✓"; color: "white"; font.pixelSize: 44; font.bold: true }
                    }
                    Title { text: win.failed ? "Algo falló" : (win.removing ? "Listo, quité IslaUI" : "¡Listo! Ya quedó") }
                    Text {
                        width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap; color: win.soft; font.pixelSize: 14
                        text: win.failed ? (win.error || win.lastLine) + "\nEl detalle está en ~/islaui-instalador.log"
                                         : "Cierra sesión y vuelve a entrar para ver todos los cambios." + (win.warnings.length ? "\n\n" + win.warnings.join("\n") : "")
                    }
                    Row {
                        anchors.horizontalCenter: parent.horizontalCenter; spacing: 12
                        Btn { text: "Cerrar"; onClicked: win.close() }
                        Btn { visible: !win.failed; primary: true; text: "Cerrar sesión ahora"; onClicked: motor.cerrarSesion() }
                        Btn { visible: win.failed; primary: true; text: "Volver a las opciones"; onClicked: win.page = 2 }
                    }
                }
            }
        }
    }
}
