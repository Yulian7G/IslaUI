// El fondo animado de IslaUI: la isla, el mar en movimiento y su reflejo. Oscuro o claro.
import QtQuick
import QtQuick.Window
import org.kde.plasma.plasmoid

WallpaperItem {
    id: w
    readonly property bool claro: w.configuration.variante === "claro"
    readonly property real u: Math.max(width / 1440, height / 900)
    readonly property bool tapado: vigia.item ? vigia.item.tapado : false
    property real fase: 0
    // "fluido": a la velocidad de la pantalla · "ahorro": 30 cuadros por segundo · "quieto"
    // En todos los casos se detiene cuando una ventana lo tapa entero y no se vería
    readonly property string movimiento: w.configuration.movimiento || "fluido"
    NumberAnimation on fase { from: 0; to: 2 * Math.PI; duration: 9000; loops: Animation.Infinite
        running: w.movimiento === "fluido"; paused: running && w.tapado }
    Timer {
        interval: 33; repeat: true; running: w.movimiento === "ahorro" && !w.tapado
        onTriggered: w.fase = (w.fase + 2 * Math.PI * interval / 9000) % (2 * Math.PI)
    }
    Loader {                  // aparte: si faltara el módulo de ventanas, el fondo sigue funcionando
        id: vigia
        source: "Tapado.qml"
        onLoaded: item.pantalla = Qt.binding(() => Qt.rect(w.Screen.virtualX, w.Screen.virtualY, w.Screen.width, w.Screen.height))
    }

    Rectangle { anchors.fill: parent; color: "#080912" }
    Item {
        width: 1440 * w.u; height: 900 * w.u
        anchors.centerIn: parent
        Image { anchors.fill: parent; source: "../images/fondo.jpg" }
        Rectangle {
            anchors.fill: parent; visible: w.claro
            gradient: Gradient {
                GradientStop { position: 0; color: "#5a9bf2" }
                GradientStop { position: 0.45; color: "#a9cbff" }
                GradientStop { position: 0.62; color: "#f7bfe6" }
                GradientStop { position: 0.63; color: "#7c8ef0" }
                GradientStop { position: 1; color: "#3b3aa8" }
            }
        }
        Item {
            id: sobre; anchors.fill: parent
            Image {
                width: 310 * w.u; height: width * 576 / 672
                x: 720 * w.u - width / 2; y: 562 * w.u - height * 566 / 576
                source: "../images/isla.png"; smooth: true; mipmap: true
            }
        }
        ShaderEffect {
            y: 558 * w.u; width: parent.width; height: parent.height - y
            property real fase: w.fase
            property real proporcion: height > 0 ? width / height : 1
            fragmentShader: "../images/mar.frag.qsb"
        }
        ShaderEffectSource {
            id: copia; sourceItem: sobre; visible: false; smooth: true
            sourceRect: Qt.rect(0, 562 * w.u - reflejo.height / 0.72, parent.width, reflejo.height / 0.72)
        }
        ShaderEffect {
            id: reflejo
            y: 562 * w.u; width: parent.width; height: 200 * w.u
            property var source: copia
            property real fase: (w.fase * 3) % (2 * Math.PI)
            property real amplitud: 0.0045
            property real ondas: 2.2
            property real fuerza: 0.5
            fragmentShader: "../images/reflejo.frag.qsb"
        }
    }
}
