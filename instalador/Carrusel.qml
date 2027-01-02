// Lo nuevo de IslaUI, en escenas que van pasando
import QtQuick

Item {
    id: car
    property int actual: 0
    property bool activo: true
    property var novedades: []          // [color, título, texto, escena]
    property int cada: 5000
    readonly property string src: "../src/"
    function ir(n) { actual = (n + novedades.length) % novedades.length; reloj.restart() }
    Timer { id: reloj; interval: car.cada; repeat: true; running: car.activo; onTriggered: car.actual = (car.actual + 1) % car.novedades.length }

    component Vidrio: Rectangle {
        color: Qt.rgba(1, 1, 1, 0.13); border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.28); radius: 16
    }
    component Linea: Rectangle { height: 7; radius: 3.5; color: Qt.rgba(1, 1, 1, 0.5) }
    // aparece con un pequeño salto, cuando le toca
    component Brota: Item {
        id: br
        property int turno: 0
        property bool ya: false
        property real v: ya ? 1 : 0
        Behavior on v { NumberAnimation { duration: 520; easing.type: Easing.OutBack; easing.overshoot: 1.5 } }
        opacity: Math.min(1, v * 1.6)
        scale: 0.7 + 0.3 * v
        Timer { interval: 120 + br.turno * 90; running: true; onTriggered: br.ya = true }
    }

    // escenario
    Rectangle {
        id: escena
        width: parent.width; height: 272; radius: 26; clip: true
        color: Qt.rgba(0.05, 0.04, 0.12, 0.55)
        border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.18)
        // dos luces que se mueven despacio y toman el color de la escena
        Repeater {
            model: 2
            Rectangle {
                id: luz
                required property int index
                width: 300; height: 300; radius: 150
                y: index ? 60 : -140
                opacity: 0.16
                color: car.novedades.length ? car.novedades[car.actual][0] : "#0a84ff"
                Behavior on color { ColorAnimation { duration: 600 } }
                SequentialAnimation on x {
                    loops: Animation.Infinite
                    NumberAnimation { from: luz.index ? 560 : -80; to: luz.index ? 380 : 120; duration: 4200; easing.type: Easing.InOutSine }
                    NumberAnimation { to: luz.index ? 560 : -80; duration: 4200; easing.type: Easing.InOutSine }
                }
            }
        }
        Repeater {
            model: car.novedades.length
            Item {
                id: hoja
                required property int index
                readonly property bool visto: car.actual === index
                width: parent.width; height: parent.height
                x: visto ? 0 : (index < car.actual ? -70 : 70)
                opacity: visto ? 1 : 0
                visible: opacity > 0.01
                Behavior on x { NumberAnimation { duration: 520; easing.type: Easing.OutQuint } }
                Behavior on opacity { NumberAnimation { duration: 340 } }
                // se vuelve a armar cada vez que le toca
                Loader {
                    anchors.fill: parent
                    active: hoja.visible && car.visible
                    sourceComponent: ({ cara: cara, centro: centro, dentro: dentro, widgets: widgets, stage: stage,
                                        reloj: relojApp, avisos: avisos, fondos: fondos })[car.novedades[hoja.index][3]]
                }
            }
        }
    }

    // título, texto y puntos
    Column {
        y: escena.height + 12; width: parent.width; spacing: 5
        Text {
            width: parent.width; horizontalAlignment: Text.AlignHCenter
            text: car.novedades.length ? car.novedades[car.actual][1] : ""
            color: "white"; font.pixelSize: 19; font.weight: Font.Bold
        }
        Text {
            width: 640; anchors.horizontalCenter: parent.horizontalCenter; horizontalAlignment: Text.AlignHCenter
            height: 34; wrapMode: Text.WordWrap
            text: car.novedades.length ? car.novedades[car.actual][2] : ""
            color: "#c9c6e0"; font.pixelSize: 13
        }
        Row {
            anchors.horizontalCenter: parent.horizontalCenter; spacing: 7
            Repeater {
                model: car.novedades.length
                Rectangle {
                    id: punto
                    required property int index
                    readonly property bool yo: car.actual === index
                    width: yo ? 30 : 8; height: 8; radius: 4; clip: true
                    color: Qt.rgba(1, 1, 1, 0.25)
                    Behavior on width { NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }
                    Rectangle {
                        id: lleno
                        height: 8; radius: 4; color: "white"; visible: punto.yo; width: 8
                        NumberAnimation on width { running: punto.yo && car.activo; from: 8; to: 30; duration: car.cada }
                    }
                    MouseArea { anchors.fill: parent; anchors.margins: -5; cursorShape: Qt.PointingHandCursor; onClicked: car.ir(punto.index) }
                }
            }
        }
    }

    // ---------- nueva cara: el logo rodeado de los iconos ----------
    Component {
        id: cara
        Item {
            id: c
            property real giro: 0
            NumberAnimation on giro { from: 0; to: Math.PI * 2; duration: 22000; loops: Animation.Infinite }
            Image { anchors.centerIn: parent; source: "logo.png"; sourceSize: Qt.size(300, 300); width: 132; height: 132; mipmap: true }
            Repeater {
                model: ["apps/archivos/islaui-archivos.svg", "apps/terminal/islaui-terminal.svg", "plasmoide/contents/scripts/musica.svg",
                        "plasmoide/contents/scripts/reloj.svg", "plasmoide/contents/scripts/notas.svg", "plasmoide/contents/icons/islaui-faro.svg",
                        "plasmoide/contents/icons/islaui-galeria.svg", "plasmoide/contents/icons/islaui-widgets.svg"]
                Brota {
                    required property string modelData
                    required property int index
                    readonly property real a: c.giro + index * Math.PI / 4
                    turno: index
                    x: c.width / 2 - 28 + Math.cos(a) * 250; y: c.height / 2 - 28 + Math.sin(a) * 96
                    width: 56; height: 56
                    Image { anchors.fill: parent; source: car.src + parent.modelData; sourceSize: Qt.size(128, 128) }
                }
            }
        }
    }

    // ---------- centro de control a pantalla completa ----------
    Component {
        id: centro
        Item {
            Text { x: 60; y: 30; text: "9:41"; color: "white"; font.pixelSize: 40; font.weight: Font.Light }
            Repeater {
                model: 3
                Brota {
                    required property int index
                    turno: index + 1; x: 54; y: 92 + index * 54; width: 210; height: 46
                    Vidrio { anchors.fill: parent; radius: 16
                        Rectangle { x: 9; y: 9; width: 28; height: 28; radius: 9; color: ["#0a84ff", "#30d158", "#bf5af2"][index] }
                        Linea { x: 47; y: 12; width: 92; color: "white" }
                        Linea { x: 47; y: 28; width: 138 }
                    }
                }
            }
            Brota {
                turno: 3; x: 296; y: 40; width: 190; height: 190
                Vidrio { anchors.fill: parent; radius: 24
                    Text { x: 18; y: 14; text: "2"; color: "white"; font.pixelSize: 30; font.weight: Font.Bold }
                    Grid { x: 18; y: 62; columns: 7; spacing: 6
                        Repeater { model: 28; Rectangle { required property int index; width: 17; height: 17; radius: 8.5; color: index === 8 ? "#8a7cff" : Qt.rgba(1, 1, 1, 0.14) } } }
                }
            }
            Repeater {
                // x, y, ancho, activo
                model: [[528, 30, 132, 1], [668, 30, 132, 1], [528, 90, 132, 0], [668, 90, 132, 0],
                        [528, 150, 62, 0], [598, 150, 62, 0], [668, 150, 62, 0], [738, 150, 62, 0],
                        [528, 212, 62, 0], [598, 212, 62, 0], [668, 212, 62, 0], [738, 212, 62, 0]]
                Brota {
                    id: boton
                    required property var modelData
                    required property int index
                    turno: 2 + index; x: modelData[0]; y: modelData[1]; width: modelData[2]; height: modelData[2] > 100 ? 52 : 52
                    Vidrio {
                        anchors.fill: parent; radius: height / 2
                        Rectangle {
                            id: ico
                            x: boton.modelData[2] > 100 ? 8 : (parent.width - width) / 2
                            anchors.verticalCenter: parent.verticalCenter
                            width: 32; height: 32; radius: 16
                            color: boton.modelData[3] ? "#8a7cff" : Qt.rgba(1, 1, 1, 0.22)
                            // el gesto de cada icono
                            SequentialAnimation on scale {
                                loops: Animation.Infinite
                                PauseAnimation { duration: 900 + boton.index * 110 }
                                NumberAnimation { to: 1.28; duration: 180; easing.type: Easing.OutCubic }
                                NumberAnimation { to: 1; duration: 420; easing.type: Easing.OutElastic }
                                PauseAnimation { duration: 2400 - boton.index * 110 }
                            }
                        }
                        Linea { visible: boton.modelData[2] > 100; x: 50; anchors.verticalCenter: parent.verticalCenter; width: 58 }
                    }
                }
            }
        }
    }

    // ---------- todo sin salir del centro ----------
    Component {
        id: dentro
        Item {
            id: d
            property int paso: 0
            Timer { interval: 620; repeat: true; running: car.activo; onTriggered: d.paso++ }
            Brota {
                x: 60; y: 24; width: 240; height: 224
                Vidrio { anchors.fill: parent; radius: 24
                    Text { x: 18; y: 14; text: "Wi‑Fi"; color: "white"; font.pixelSize: 15; font.weight: Font.Bold }
                    Repeater {
                        model: 4
                        Rectangle {
                            required property int index
                            readonly property bool sel: d.paso % 4 === index
                            x: 12; y: 46 + index * 43; width: 216; height: 37; radius: 13
                            color: sel ? "#8a7cff" : Qt.rgba(1, 1, 1, 0.12)
                            Behavior on color { ColorAnimation { duration: 260 } }
                            Rectangle { x: 8; y: 7; width: 23; height: 23; radius: 11.5; color: Qt.rgba(1, 1, 1, 0.35) }
                            Linea { x: 40; y: 15; width: 90 + (index * 31) % 50; color: "white" }
                        }
                    }
                }
            }
            Brota {
                turno: 2; x: 316; y: 24; width: 260; height: 224
                Vidrio { anchors.fill: parent; radius: 24
                    Text { x: 18; y: 14; text: "Sonido"; color: "white"; font.pixelSize: 15; font.weight: Font.Bold }
                    Repeater {
                        model: ["Bocinas", "Navegador", "Música"]
                        Item {
                            id: vol
                            required property string modelData
                            required property int index
                            x: 14; y: 46 + index * 57; width: 232; height: 50
                            Text { text: vol.modelData; color: "#d8d5ee"; font.pixelSize: 11 }
                            Rectangle {
                                y: 18; width: 232; height: 28; radius: 14; color: Qt.rgba(1, 1, 1, 0.14)
                                Rectangle {
                                    width: 232 * [[0.8, 0.5, 0.65], [0.35, 0.7, 0.45], [0.6, 0.3, 0.85]][vol.index][d.paso % 3]
                                    height: 28; radius: 14; color: Qt.rgba(1, 1, 1, 0.55)
                                    Behavior on width { NumberAnimation { duration: 560; easing.type: Easing.InOutCubic } }
                                }
                            }
                        }
                    }
                }
            }
            Repeater {
                model: [["Luz nocturna", "#ff9f0a"], ["Grabar", "#ff3b30"], ["Compartir", "#30d158"]]
                Brota {
                    id: extra
                    required property var modelData
                    required property int index
                    turno: 3 + index; x: 598; y: 30 + index * 74; width: 200; height: 62
                    Vidrio { anchors.fill: parent; radius: 31
                        Rectangle {
                            x: 11; y: 11; width: 40; height: 40; radius: 20; color: extra.modelData[1]
                            SequentialAnimation on opacity {
                                running: extra.index === 1; loops: Animation.Infinite
                                NumberAnimation { to: 0.45; duration: 700 } NumberAnimation { to: 1; duration: 700 }
                            }
                        }
                        Text { x: 62; anchors.verticalCenter: parent.verticalCenter; text: extra.modelData[0]; color: "white"; font.pixelSize: 13; font.weight: Font.DemiBold }
                    }
                }
            }
        }
    }

    // ---------- widgets que se apilan ----------
    Component {
        id: widgets
        Item {
            id: w
            property int frente: 0
            Timer { interval: 1500; repeat: true; running: car.activo; onTriggered: w.frente = (w.frente + 1) % 3 }
            Brota {
                x: 96; y: 52; width: 220; height: 168
                Vidrio { anchors.fill: parent; radius: 28
                    Rectangle {
                        anchors.centerIn: parent; width: 132; height: 132; radius: 66; color: "#f4f4f8"
                        Rectangle { x: 64; y: 30; width: 4; height: 36; radius: 2; color: "#232338"; transformOrigin: Item.Bottom; rotation: -55 }
                        Rectangle { x: 64.5; y: 16; width: 3; height: 50; radius: 1.5; color: "#232338"; transformOrigin: Item.Bottom; rotation: 60 }
                        Rectangle {
                            x: 65.25; y: 12; width: 1.5; height: 54; color: "#ff9f0a"; transformOrigin: Item.Bottom
                            NumberAnimation on rotation { from: 0; to: 360; duration: 5000; loops: Animation.Infinite }
                        }
                    }
                }
            }
            // la pila: la tarjeta de enfrente baja al fondo
            Repeater {
                model: [["Clima", "22°", "#3b6fd0"], ["Luna", "Creciente", "#4a3f8f"], ["Cuenta atrás", "12 días", "#a8417f"]]
                Brota {
                    id: carta
                    required property var modelData
                    required property int index
                    readonly property int fondo: (index - w.frente + 3) % 3
                    property real d: fondo
                    Behavior on d { NumberAnimation { duration: 520; easing.type: Easing.OutBack } }
                    turno: index + 1; x: 380 + d * 22; y: 66 - d * 20; z: 3 - fondo; width: 300; height: 150
                    Rectangle {
                        anchors.fill: parent; radius: 28; color: carta.modelData[2]
                        border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.35)
                        scale: 1 - 0.06 * carta.d
                        Text { x: 24; y: 20; text: carta.modelData[0]; color: "white"; font.pixelSize: 14; font.weight: Font.DemiBold }
                        Text { x: 24; y: 56; text: carta.modelData[1]; color: "white"; font.pixelSize: 44; font.weight: Font.Light }
                    }
                }
            }
        }
    }

    // ---------- IslaStage: varias ventanas a la vista ----------
    Component {
        id: stage
        Item {
            id: s
            property int paso: 0
            readonly property bool juntas: paso % 4 >= 2
            Timer { interval: 900; repeat: true; running: car.activo; onTriggered: s.paso++ }
            component Ventana: Rectangle {
                property color tono
                radius: 16; color: "#e61c1a33"; border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.3)
                Behavior on x { NumberAnimation { duration: 640; easing.type: Easing.OutBack; easing.overshoot: 0.9 } }
                Behavior on y { NumberAnimation { duration: 640; easing.type: Easing.OutCubic } }
                Behavior on width { NumberAnimation { duration: 640; easing.type: Easing.OutCubic } }
                Behavior on height { NumberAnimation { duration: 640; easing.type: Easing.OutCubic } }
                Row { x: 11; y: 10; spacing: 5
                    Repeater { model: ["#ff5f57", "#febc2e", "#28c840"]; Rectangle { required property string modelData; width: 9; height: 9; radius: 4.5; color: modelData } } }
                Rectangle { x: 12; y: 30; width: parent.width - 24; height: parent.height - 42; radius: 10; color: parent.tono; opacity: 0.35 }
            }
            Ventana { tono: "#0a84ff"; x: s.juntas ? 190 : 260; y: 34; width: s.juntas ? 300 : 440; height: 204 }
            Ventana {
                tono: "#ff375f"
                x: s.juntas ? 506 : 50; y: s.juntas ? 34 : 92; width: s.juntas ? 300 : 130; height: s.juntas ? 204 : 88
                // la casilla que la deja a la vista
                Rectangle {
                    x: -8; y: -8; width: 28; height: 28; radius: 9; color: s.paso % 4 >= 1 ? "#0a84ff" : "#66000000"
                    border.width: 2; border.color: "white"
                    scale: s.paso % 4 === 1 ? 1.25 : 1
                    Behavior on scale { NumberAnimation { duration: 260; easing.type: Easing.OutBack } }
                    Behavior on color { ColorAnimation { duration: 200 } }
                    Text { anchors.centerIn: parent; visible: s.paso % 4 >= 1; text: "✓"; color: "white"; font.pixelSize: 15; font.bold: true }
                }
            }
            Ventana { tono: "#30d158"; x: 50; y: s.juntas ? 92 : 190; width: 120; height: 62; opacity: s.juntas ? 1 : 0.8 }
        }
    }

    // ---------- Reloj ----------
    Component {
        id: relojApp
        Item {
            id: r
            property int cuenta: 0
            Timer { interval: 100; repeat: true; running: car.activo; onTriggered: r.cuenta++ }
            Brota {
                x: 150; y: 46; width: 180; height: 180
                Image { anchors.fill: parent; source: car.src + "plasmoide/contents/scripts/reloj.svg"; sourceSize: Qt.size(384, 384) }
            }
            Repeater {
                model: ["Reloj mundial", "Alarmas", "Cronómetro", "Temporizadores"]
                Brota {
                    id: fila
                    required property string modelData
                    required property int index
                    turno: 1 + index; x: 420; y: 26 + index * 58; width: 300; height: 48
                    Vidrio { anchors.fill: parent; radius: 24
                        Text { x: 22; anchors.verticalCenter: parent.verticalCenter; text: fila.modelData; color: "white"; font.pixelSize: 14; font.weight: Font.DemiBold }
                        Text {
                            anchors.right: parent.right; anchors.rightMargin: 22; anchors.verticalCenter: parent.verticalCenter
                            color: "#ffb340"; font.pixelSize: 16; font.weight: Font.DemiBold; font.features: ({ tnum: 1 })
                            text: ["15:41", "7:00", "00:" + ("0" + Math.floor(r.cuenta / 10) % 60).slice(-2) + "." + r.cuenta % 10,
                                   "04:" + ("0" + (59 - Math.floor(r.cuenta / 10) % 60)).slice(-2)][fila.index]
                        }
                    }
                }
            }
        }
    }

    // ---------- avisos de dispositivos ----------
    Component {
        id: avisos
        Item {
            id: a
            property int paso: 0
            readonly property var cosas: [["Audífonos", 90], ["Control", 64], ["Teléfono", 58]]
            readonly property var cosa: cosas[Math.floor(paso / 4) % 3]
            readonly property bool abierta: paso % 4 !== 3
            Timer { interval: 560; repeat: true; running: car.activo; onTriggered: a.paso++ }
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter; y: 60
                width: a.abierta ? 440 : 150; height: a.abierta ? 120 : 40; radius: height / 2.4
                color: "#f20d0c14"; border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.25); clip: true
                Behavior on width { NumberAnimation { duration: 460; easing.type: Easing.OutBack } }
                Behavior on height { NumberAnimation { duration: 460; easing.type: Easing.OutBack } }
                Item {
                    width: 440; height: 120; anchors.centerIn: parent
                    opacity: a.abierta ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: 220 } }
                    Rectangle { x: 28; y: 30; width: 60; height: 60; radius: 30; color: "#33ffffff"
                        Rectangle { anchors.centerIn: parent; width: 24; height: 36; radius: 12; color: "white" } }
                    Text { x: 108; y: 34; text: a.cosa[0]; color: "white"; font.pixelSize: 21; font.weight: Font.Bold }
                    Text { x: 108; y: 68; text: "Conectado"; color: "#30d158"; font.pixelSize: 14 }
                    Canvas {
                        id: anillo
                        x: 346; y: 26; width: 68; height: 68
                        property real v: a.abierta ? a.cosa[1] / 100 : 0
                        Behavior on v { NumberAnimation { duration: 900; easing.type: Easing.OutCubic } }
                        onVChanged: requestPaint()
                        onPaint: {
                            var c = getContext("2d"); c.reset(); c.lineWidth = 7; c.lineCap = "round"
                            c.strokeStyle = "#33ffffff"; c.beginPath(); c.arc(34, 34, 29, 0, Math.PI * 2); c.stroke()
                            c.strokeStyle = "#30d158"; c.beginPath(); c.arc(34, 34, 29, -Math.PI / 2, -Math.PI / 2 + Math.PI * 2 * v); c.stroke()
                        }
                        Text { anchors.centerIn: parent; text: a.cosa[1] + "%"; color: "white"; font.pixelSize: 14; font.weight: Font.DemiBold }
                    }
                }
            }
        }
    }

    // ---------- fondos propios ----------
    Component {
        id: fondos
        Item {
            id: fd
            property int centro: 0
            readonly property var lista: ["oscuro", "isla-noche", "aurora", "faro", "archipielago", "velero", "isla-dia", "claro"]
            Timer { interval: 1100; repeat: true; running: car.activo; onTriggered: fd.centro = (fd.centro + 1) % fd.lista.length }
            Repeater {
                model: fd.lista
                Item {
                    id: lamina
                    required property string modelData
                    required property int index
                    readonly property int sitio: ((index - fd.centro + 12) % 8) - 4
                    property real s: sitio
                    Behavior on s { enabled: Math.abs(lamina.sitio) < 3; NumberAnimation { duration: 620; easing.type: Easing.OutCubic } }
                    width: 320; height: 200
                    x: fd.width / 2 - 160 + s * 190; y: 36
                    z: 10 - Math.abs(sitio)
                    scale: 1 - Math.min(2, Math.abs(s)) * 0.2
                    opacity: Math.max(0, 1 - Math.abs(s) * 0.32)
                    Rectangle {
                        anchors.fill: parent; radius: 18; color: "#1a1838"
                        Image {
                            anchors.fill: parent; anchors.margins: 3
                            source: car.src + "fondos/" + lamina.modelData + ".jpg"
                            sourceSize.width: 640; fillMode: Image.PreserveAspectCrop; asynchronous: true
                        }
                        Rectangle { anchors.fill: parent; radius: 18; color: "transparent"; border.width: 3; border.color: Qt.rgba(1, 1, 1, 0.6) }
                    }
                }
            }
        }
    }
}
