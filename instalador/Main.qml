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
    // el recorrido dura lo que tardan las seis pantallas: se ven todas aunque la instalación acabe antes
    readonly property int recorrido: features.length * 6000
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
    readonly property var features: [
        ["#0a84ff", "Dynamic Island", "Música, avisos y copias de archivos en una píldora viva. Ves lo que pasa sin abrir ventanas."],
        ["#30d158", "Centro de control", "Wi‑Fi, Bluetooth, brillo, volumen y batería a un clic, sin entrar en Preferencias."],
        ["#bf5af2", "Dock propio", "Rebote, ampliación, papelera y arrastrar para ordenar. Las ventanas se minimizan a su icono."],
        ["#ffd60a", "Faro, el buscador de Isla", "Teclea en el escritorio o pulsa Alt+Espacio: apps por categorías y búsqueda, en lugar de KRunner."],
        ["#0a84ff", "IslaDrop", "Envía fotos y archivos a tu teléfono: suéltalos sobre la píldora o ábrelo en el Centro de control."],
        ["#64d2ff", "Widgets de Isla", "Reloj, clima, batería, música y fotos en tu escritorio. Ponlos y muévelos desde la app «Widgets»."],
        ["#30d158", "IslaStage", "La app que usas al centro y las demás a un lado, en miniatura. Actívalo en el Centro de control, con su icono."],
        ["#5e5ce6", "Asistente (Beta)", "Escríbele y te contesta en voz alta: hora, clima, apps y música. La IA, solo si la pides."],
        ["#64d2ff", "Cristal líquido", "Un mismo material en barra, menús y ventanas: se ve coherente, no a parches."],
        ["#ff9f0a", "Aplicaciones a juego", "Semáforo a la izquierda, controles redondeados e iconos nuevos en KDE, GTK y Chrome."],
        ["#ffd60a", "Y además", "Temporizadores, portapapeles, fotos, editor y esquinas activas."],
        ["#ff375f", "Identidad propia", "Logo, pantalla de arranque y «Acerca de» de IslaUI. Sin temas de terceros."]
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
            if (!win.failed && tourAnim.running) { win.waiting = true; win.stepText = "Dando los últimos toques…"; return }
            tourAnim.stop()
            win.page = 4
        }
    }

    ListModel {
        id: options
        ListElement { key: "isla"; name: "Dynamic Island"; desc: "Barra superior, dock, centro de control, avisos y asistente (Beta)"; on: true }
        ListElement { key: "voz"; name: "Voz natural del asistente"; desc: "Se descarga de PyPI y Hugging Face y ocupa unos 400 MB. Sin ella usa la voz del sistema"; on: false }
        ListElement { key: "apps"; name: "Aplicaciones de Isla"; desc: "Configuración, Archivos y Terminal, ancladas al dock"; on: true }
        ListElement { key: "desenfoque"; name: "Desenfoque de cristal"; desc: "El fondo se ve difuminado tras la barra y los menús"; on: true }
        ListElement { key: "tema"; name: "Tema Isla en las aplicaciones"; desc: "Ventanas, semáforo, controles e iconos. Pide contraseña"; on: true }
        ListElement { key: "bloqueo"; name: "Bloqueo y apagado (experimental)"; desc: "Pantalla de bloqueo de cristal. Probada en pocos equipos"; on: false }
        ListElement { key: "marca"; name: "Marca IslaUI"; desc: "Logo, «Acerca de» y pantalla de arranque animada"; on: true }
        ListElement { key: "chrome"; name: "Google Chrome con semáforo"; desc: "Cierra Chrome antes de instalar"; on: true }
        ListElement { key: "barra"; name: "Colocar la barra y el dock"; desc: "Añade Dynamic Island a tu escritorio"; on: true }
        ListElement { key: "panel"; name: "Retirar el panel de Plasma"; desc: "Evita barras duplicadas. Se guarda una copia"; on: true }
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
        Text { id: label; anchors.centerIn: parent; text: b.text; color: "white"; font.pixelSize: 14; font.weight: Font.DemiBold }
        MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: b.clicked() }
    }
    component Title: Text { color: win.ink; font.pixelSize: 27; font.weight: Font.Bold; anchors.horizontalCenter: parent.horizontalCenter }
    component Page: Item {
        property int n: 0
        anchors.fill: parent
        visible: opacity > 0.01
        opacity: win.page === n ? 1 : 0
        enabled: win.page === n
        transform: Translate {
            x: win.page === n ? 0 : (win.page < n ? 40 : -40)
            Behavior on x { NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }
        }
        Behavior on opacity { NumberAnimation { duration: 260 } }
    }

    Rectangle {
        anchors.fill: parent
        radius: 28
        color: Qt.rgba(0.118, 0.118, 0.118, 0.80)
        border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.20)
        // reflejo de la parte superior
        Rectangle {
            x: 1; y: 1; width: parent.width - 2; height: 160; radius: 27
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.rgba(1, 1, 1, 0.09) }
                GradientStop { position: 1; color: Qt.rgba(1, 1, 1, 0) }
            }
        }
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
                n: 0
                Column {
                    anchors.centerIn: parent; spacing: 14
                    Image { source: "islaui.svg"; sourceSize: Qt.size(300, 300); width: 150; height: 150; anchors.horizontalCenter: parent.horizontalCenter }
                    Text { text: "IslaUI"; color: win.ink; font.pixelSize: 46; font.weight: Font.Bold; anchors.horizontalCenter: parent.horizontalCenter }
                    Text { text: "Tu escritorio Plasma, de cristal líquido"; color: win.soft; font.pixelSize: 17; anchors.horizontalCenter: parent.horizontalCenter }
                    Text { text: "Basada en " + motor.distro + " y KDE Plasma · Creado por Julian G"; color: "#8fc4ff"; font.pixelSize: 14; font.weight: Font.DemiBold; anchors.horizontalCenter: parent.horizontalCenter }
                    Item { width: 1; height: 14 }
                    Text {
                        visible: win.installed; anchors.horizontalCenter: parent.horizontalCenter
                        text: "✓  IslaUI ya está instalada"; color: "#30d158"; font.pixelSize: 14; font.weight: Font.DemiBold
                    }
                    Btn {
                        visible: !win.installed; text: "Instalar"; primary: true; anchors.horizontalCenter: parent.horizontalCenter
                        onClicked: { win.choose(false); win.back = 1; win.page = 1 }
                    }
                    Row {
                        visible: win.installed && !confirm.visible; spacing: 12; anchors.horizontalCenter: parent.horizontalCenter
                        Btn { text: "Desinstalar"; onClicked: confirm.visible = true }
                        Btn { text: "Actualizar"; primary: true; onClicked: { win.choose(true); win.back = 0; win.page = 2 } }
                    }
                    Row {
                        id: confirm
                        visible: false; spacing: 10; anchors.horizontalCenter: parent.horizontalCenter
                        Btn { text: "Sí, devolver todo como estaba"; onClicked: { confirm.visible = false; win.removing = true; win.start(["desinstalar"]) } }
                        Btn { text: "No"; onClicked: confirm.visible = false }
                    }
                }
            }

            // 1 · novedades
            Page {
                n: 1
                Title { text: "Qué trae IslaUI" }
                Grid {
                    y: 56; columns: 6; spacing: 10
                    Repeater {
                        model: win.features
                        delegate: Rectangle {
                            required property var modelData
                            width: (868 - 50) / 6; height: 206; radius: 20
                            color: Qt.rgba(1, 1, 1, 0.07); border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.10)
                            Rectangle {
                                visible: modelData[3] === true
                                anchors.right: parent.right; anchors.rightMargin: 10; y: 12
                                width: 46; height: 18; radius: 9; color: win.accent
                                Text { anchors.centerIn: parent; text: "Nuevo"; color: "white"; font.pixelSize: 10; font.weight: Font.DemiBold }
                            }
                            Column {
                                x: 14; y: 16; width: parent.width - 28; spacing: 8
                                Rectangle { width: 36; height: 10; radius: 5; color: modelData[0] }
                                Text { width: parent.width; text: modelData[1]; color: win.ink; font.pixelSize: 14; font.weight: Font.DemiBold; wrapMode: Text.WordWrap }
                                Text { width: parent.width; text: modelData[2]; color: win.soft; font.pixelSize: 12; wrapMode: Text.WordWrap; lineHeight: 1.1 }
                            }
                        }
                    }
                }
                Btn { anchors.left: parent.left; anchors.bottom: parent.bottom; text: "Atrás"; onClicked: win.page = 0 }
                Row {
                    anchors.right: parent.right; anchors.bottom: parent.bottom; spacing: 12
                    Btn { text: "Elegir qué instalar"; onClicked: { win.back = 1; win.page = 2 } }
                    Btn { text: "Instalar todo"; primary: true; onClicked: { win.choose(false); win.preguntar() } }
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
                            width: parent.width; height: 42; radius: 14
                            color: Qt.rgba(1, 1, 1, 0.07); opacity: usable ? 1 : 0.45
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
                    text: "Para " + motor.sistema + ".\nClima: usa servicios en línea y envía las redes Wi‑Fi cercanas para ubicarte."
                }
                Btn { anchors.left: parent.left; anchors.bottom: parent.bottom; text: "Atrás"; onClicked: win.page = win.back }
                Btn { anchors.right: parent.right; anchors.bottom: parent.bottom; text: win.installed ? "Actualizar" : "Instalar"; primary: true; onClicked: win.preguntar() }
            }

            // 5 · rendimiento: se recomienda según el equipo
            Page {
                n: 5
                Title { text: "Ajustado a tu equipo" }
                Text {
                    y: 46; anchors.horizontalCenter: parent.horizontalCenter; color: win.soft; font.pixelSize: 14
                    text: [win.equipo.cpu, win.equipo.hilos ? win.equipo.hilos + " hilos" : "", win.equipo.ram ? win.equipo.ram + " GB de memoria" : ""].filter(Boolean).join(" · ")
                }
                Row {
                    y: 112; anchors.horizontalCenter: parent.horizontalCenter; spacing: 16
                    Repeater {
                        model: [["completo", "Completo", "#0a84ff", "Todos los efectos: cristal intenso, animaciones normales y colores en movimiento."],
                                ["equilibrado", "Equilibrado", "#30d158", "Se ve igual, pero la barra trabaja menos en segundo plano y la Terminal deja quietos sus colores."],
                                ["ligero", "Ligero", "#ff9f0a", "Además, sin desenfoque y animaciones más rápidas. Para equipos modestos."]]
                        delegate: Rectangle {
                            id: opcion
                            required property var modelData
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
                    text: "Tu equipo es modesto: IslaUI funciona, pero no vas a tener una experiencia del todo fluida."
                }
                Text {
                    y: 382; anchors.horizontalCenter: parent.horizontalCenter; color: win.soft; font.pixelSize: 12
                    text: (win.perfil ? "" : "Se conserva tu configuración personalizada. ") + "Puedes cambiarlo cuando quieras en Configuración de Isla → IslaUI → Rendimiento."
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
                    y: 48; width: parent.width; height: 390
                    novedades: win.features
                    activo: win.page === 3 && !win.removing
                    visible: !win.removing
                }
                Image {
                    visible: win.removing; anchors.centerIn: parent
                    source: "islaui.svg"; sourceSize: Qt.size(192, 192); width: 96; height: 96
                }
                // contraseña: ocupa el sitio del avance, sin tapar las novedades
                Rectangle {
                    visible: win.tuberia !== ""
                    anchors.bottom: parent.bottom; width: parent.width; height: 104; radius: 22
                    color: Qt.rgba(1, 1, 1, 0.08); border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.18)
                    Text {
                        x: 22; y: 16
                        text: win.intentos > 1 ? "Contraseña incorrecta. Inténtalo otra vez" : "Escribe tu contraseña para instalar en el sistema"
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
                        width: 84; height: 84; radius: 42; anchors.horizontalCenter: parent.horizontalCenter
                        color: win.failed ? "#ff453a" : "#30d158"
                        Text { anchors.centerIn: parent; text: win.failed ? "!" : "✓"; color: "white"; font.pixelSize: 44; font.bold: true }
                    }
                    Title { text: win.failed ? "Algo no salió bien" : (win.removing ? "IslaUI se ha quitado" : "¡IslaUI está lista!") }
                    Text {
                        width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap; color: win.soft; font.pixelSize: 14
                        text: win.failed ? (win.error || win.lastLine) + "\nEl detalle está en ~/islaui-instalador.log"
                                         : "Cierra sesión y vuelve a entrar para que todo tome el cambio." + (win.warnings.length ? "\n\n" + win.warnings.join("\n") : "")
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
