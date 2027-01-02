// La animación de cerrar sesión, apagar y reiniciar. La usan el menú de apagado y la capa que se queda
// debajo (Cubierta.qml); como todo se calcula desde «t0», las dos se ven exactamente igual.
import QtQuick
import QtQuick.Shapes

Rectangle {
    id: s
    color: "#06070d"
    property string motivo: ""
    property real t0: 0                  // cuándo se eligió (milisegundos)
    property url imagenes
    property string letra: Qt.application.font.family
    property real ms: 0
    FrameAnimation { running: s.visible && s.t0 > 0; onTriggered: s.ms = Date.now() - s.t0 }

    readonly property bool es: Qt.locale().name.indexOf("es") === 0
    readonly property string titulo: motivo === "reboot" ? (es ? "Reiniciando" : "Restarting")
                                   : motivo === "halt" ? (es ? "Apagando" : "Shutting down")
                                                       : (es ? "Cerrando sesión" : "Logging out")
    readonly property string frase: motivo === "reboot" ? (es ? "Volvemos enseguida" : "Back in a moment")
                                  : motivo === "halt" ? (es ? "Hasta luego" : "See you later")
                                                      : (es ? "Nos vemos pronto" : "See you soon")

    Column {
        id: centro
        anchors.centerIn: parent
        spacing: 10
        opacity: Math.min(1, s.ms / 320)

        // cada salida tiene su movimiento alrededor de la isla:
        // apagar: el anillo se vacía y la isla se pone como el sol
        // reiniciar: dos arcos que dan vueltas
        // cerrar sesión: la isla se aleja y deja ondas en el agua
        Item {
            id: dibujo
            anchors.horizontalCenter: parent.horizontalCenter
            width: 220; height: 220
            // salen del reloj, no de animaciones propias: así las dos copias van igual
            readonly property real avance: 0.5 - 0.5 * Math.cos(Math.PI * Math.min(1, s.ms / 3200))   // 0 → 1
            readonly property real giro: (s.ms / (s.motivo === "reboot" ? 1300 : 2600) * 360) % 360

            Repeater {                   // ondas (cerrar sesión)
                model: s.motivo === "logout" ? 3 : 0
                delegate: Shape {
                    id: onda
                    required property int index
                    readonly property real t: (dibujo.giro / 360 + index / 3) % 1
                    anchors.fill: parent
                    layer.enabled: true; layer.samples: 4
                    opacity: (1 - t) * 0.75
                    ShapePath {
                        strokeColor: "#cdb8ff"; strokeWidth: 1.4; fillColor: "transparent"
                        PathAngleArc { centerX: 110; centerY: 156; radiusX: 34 + 72 * onda.t; radiusY: radiusX * 0.17; startAngle: 0; sweepAngle: 360 }
                    }
                }
            }
            Shape {                      // anillo (apagar y reiniciar)
                anchors.fill: parent
                visible: s.motivo !== "logout"
                layer.enabled: true; layer.samples: 4        // bordes suaves, también con Qt anteriores
                rotation: s.motivo === "reboot" ? dibujo.giro : 0
                ShapePath {
                    strokeColor: "#aed6ff"; strokeWidth: 3; fillColor: "transparent"; capStyle: ShapePath.RoundCap
                    PathAngleArc {
                        centerX: 110; centerY: 110; radiusX: 100; radiusY: 100; startAngle: -90
                        sweepAngle: s.motivo === "halt" ? Math.max(0.5, 360 * (1 - dibujo.avance)) : 130
                    }
                }
                ShapePath {
                    strokeColor: s.motivo === "reboot" ? "#f5b2e6" : "transparent"; strokeWidth: 3
                    fillColor: "transparent"; capStyle: ShapePath.RoundCap
                    PathAngleArc { centerX: 110; centerY: 110; radiusX: 100; radiusY: 100; startAngle: 90; sweepAngle: 130 }
                }
            }
            Rectangle {                  // el horizonte donde se pone (apagar)
                visible: s.motivo === "halt"
                anchors.horizontalCenter: parent.horizontalCenter
                y: 156; width: 170; height: 2; radius: 1
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: "#00aed6ff" }
                    GradientStop { position: 0.5; color: "#cdb8ff" }
                    GradientStop { position: 1; color: "#00f5b2e6" }
                }
            }
            Item {                       // la isla; al apagar se hunde tras su horizonte
                x: 44; y: 44; width: 132; height: 132 * 576 / 672
                clip: s.motivo === "halt"
                Image {
                    width: parent.width; height: parent.height
                    y: s.motivo === "halt" ? dibujo.avance * parent.height * 0.75 : 0
                    scale: s.motivo === "logout" ? 1 - dibujo.avance * 0.35 : 1
                    transformOrigin: Item.Bottom
                    opacity: s.motivo === "reboot" ? 1 : 1 - dibujo.avance * 0.55
                    source: s.imagenes + "isla.png"; smooth: true; mipmap: true
                }
            }
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: s.titulo; color: "#f1effb"
            font.pixelSize: 26; font.weight: Font.Medium
            textFormat: Text.PlainText; font.family: s.letra
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: s.frase; color: "#9e9bb8"
            font.pixelSize: 16; font.weight: Font.Light; font.letterSpacing: 1
            textFormat: Text.PlainText; font.family: s.letra
        }
    }
}
