// El fondo animado de IslaUI para el bloqueo: el amanecer (u el día claro) con el mar en movimiento.
// Las imágenes son las de la pantalla de inicio; si no están, se queda el fondo de pantalla de siempre.
import QtCore
import QtQuick

Item {
    id: m
    property bool claro: false
    property bool animado: true
    readonly property string imagenes: StandardPaths.writableLocation(StandardPaths.GenericDataLocation) + "/islaui/arranque/images/"
    readonly property bool listo: cielo.status === Image.Ready && mar.status !== ShaderEffect.Error
    readonly property real k: Math.max(width / 1600, height / 1000)
    readonly property real horizonte: height / 2 + 112 * k
    property real fase: 0
    // 30 cuadros por segundo bastan para un mar tranquilo y gastan mucho menos que ir a 120
    Timer { interval: 33; repeat: true; running: m.animado && m.listo; onTriggered: m.fase = (m.fase + 2 * Math.PI * interval / 9000) % (2 * Math.PI) }

    Image { id: cielo; anchors.fill: parent; source: m.imagenes + "fondo.jpg"; fillMode: Image.PreserveAspectCrop }
    Rectangle {
        anchors.fill: parent
        visible: m.claro
        gradient: Gradient {
            GradientStop { position: 0; color: "#5a9bf2" }
            GradientStop { position: Math.max(0.1, m.horizonte / Math.max(1, m.height) - 0.18); color: "#a9cbff" }
            GradientStop { position: Math.max(0.2, m.horizonte / Math.max(1, m.height)); color: "#f7bfe6" }
            GradientStop { position: Math.min(0.99, m.horizonte / Math.max(1, m.height) + 0.01); color: "#7c8ef0" }
            GradientStop { position: 1; color: "#3b3aa8" }
        }
    }
    ShaderEffect {
        id: mar
        y: m.horizonte
        width: parent.width; height: Math.max(0, parent.height - y)
        property real fase: m.fase
        property real proporcion: height > 0 ? width / height : 1
        fragmentShader: m.imagenes + "mar.frag.qsb"
    }
}
