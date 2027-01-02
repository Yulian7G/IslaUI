import QtQuick
import Cristal

// Pantalla en miniatura donde el centro de control se abre y se cierra, en bucle
Rectangle {
    id: m
    property bool clasico: false
    property bool movimiento: true
    property bool iconos: true
    property bool activa: false
    property real t: 2              // segundos desde que se abrió
    property real fuera: 0          // 0 = abierto, 1 = cerrado
    radius: 13; clip: true
    gradient: Gradient {
        GradientStop { position: 0; color: "#2b1d6b" }
        GradientStop { position: 0.65; color: "#a9479f" }
        GradientStop { position: 1; color: "#241a52" }
    }
    SequentialAnimation {
        running: m.activa; loops: Animation.Infinite
        onRunningChanged: if (!running) { m.t = 2; m.fuera = 0 }
        PropertyAction { target: m; property: "t"; value: 0 }
        PropertyAction { target: m; property: "fuera"; value: 0 }
        NumberAnimation { target: m; property: "t"; to: 2.4; duration: 2400 }
        NumberAnimation { target: m; property: "fuera"; to: 1; duration: m.movimiento ? 260 : 1 }
        PauseAnimation { duration: 550 }
    }

    // cuánto ha llegado una pieza que sale a los «retardo» segundos
    function llega(retardo) {
        if (!movimiento) return 1 - fuera
        var x = 1 - Math.max(0, Math.min(1, (t - 0.15 - retardo) / (clasico ? 0.44 : 0.6)))
        var v = clasico ? 1 + 1.9 * -x * x * x + 0.9 * x * x : 1 - x * x * x * x * x
        return v * (1 - fuera)
    }
    function gesto(retardo) {
        if (!iconos || clasico || !movimiento) return 1
        var p = Math.max(0, Math.min(1, (t - 0.25 - retardo) / 0.75))
        return 0.5 + 0.5 * p + 0.35 * Math.sin(p * Math.PI)
    }
    function visto(v) { return Math.max(0, Math.min(1, v * 1.5)) }

    component Cristalito: Rectangle {
        color: "#a0252138"; border.width: 1; border.color: "#50ffffff"
    }

    // ---------- Nuevo: pantalla completa ----------
    Item {
        anchors.fill: parent
        visible: !m.clasico
        Rectangle { anchors.fill: parent; color: "#000010"; opacity: 0.35 * m.visto(m.llega(0)) }
        Repeater {
            model: 3
            Cristalito {
                required property int index
                readonly property real v: m.llega(0.05 + index * 0.06)
                x: 10; y: 38 + index * 27 - (1 - v) * 9
                width: 88; height: 23; radius: 8
                opacity: m.visto(v)
                Rectangle { x: 5; y: 5; width: 13; height: 13; radius: 4; color: Theme.accent }
                Rectangle { x: 23; y: 6; width: 40; height: 4; radius: 2; color: "#e0ffffff" }
                Rectangle { x: 23; y: 14; width: 55; height: 3; radius: 1.5; color: "#80ffffff" }
            }
        }
        Text { x: 12; y: 13; text: "9:41"; color: "white"; font.pixelSize: 17; font.weight: Font.Light; opacity: m.visto(m.llega(0)) }
        Repeater {
            // columna, fila, ancho en columnas
            model: [[0, 0, 2], [2, 0, 2], [0, 1, 2], [2, 1, 2], [0, 2, 1], [1, 2, 1], [2, 2, 1], [3, 2, 1], [0, 3, 1], [1, 3, 1], [2, 3, 1], [3, 3, 1]]
            Cristalito {
                id: pieza
                required property var modelData
                readonly property real retardo: modelData[1] * 0.09 + modelData[0] * 0.035
                readonly property real v: m.llega(retardo)
                x: 128 + modelData[0] * 26; y: 16 + modelData[1] * 27 - (1 - v) * 9
                width: modelData[2] * 26 - 4; height: 22; radius: 11
                opacity: m.visto(v)
                scale: 0.85 + 0.15 * v
                Rectangle {
                    x: pieza.modelData[2] === 2 ? 4 : (parent.width - width) / 2
                    anchors.verticalCenter: parent.verticalCenter
                    width: 10; height: 10; radius: pieza.modelData[0] === 2 && pieza.modelData[1] === 2 ? 2 : 5
                    color: pieza.modelData[1] === 0 ? Theme.accent : "#e8ffffff"
                    scale: m.gesto(pieza.retardo)
                }
                Rectangle { visible: pieza.modelData[2] === 2; x: 19; anchors.verticalCenter: parent.verticalCenter; width: 22; height: 4; radius: 2; color: "#c0ffffff" }
            }
        }
    }

    // ---------- Clásico: tarjeta bajo la barra ----------
    Item {
        anchors.fill: parent
        visible: m.clasico
        Cristalito {
            x: 40; y: 7; width: parent.width - 80; height: 15; radius: 7.5
            Rectangle { x: 8; anchors.verticalCenter: parent.verticalCenter; width: 30; height: 4; radius: 2; color: "#c0ffffff" }
            Rectangle { x: parent.width - 16; anchors.verticalCenter: parent.verticalCenter; width: 7; height: 7; radius: 3.5; color: Theme.accent }
        }
        Cristalito {
            id: tarjeta
            readonly property real v: m.llega(0)
            x: parent.width - width - 30; y: 27
            width: 110; height: 112; radius: 14
            opacity: m.visto(v)
            transform: Scale {
                origin.x: tarjeta.width - 10; origin.y: -12
                xScale: m.movimiento ? 0.45 + 0.55 * (tarjeta.v > 1 ? 1 + (tarjeta.v - 1) * 0.35 : tarjeta.v) : 1
                yScale: xScale
            }
            Repeater {
                model: [[0, 0, 2], [2, 0, 2], [0, 1, 1], [1, 1, 1], [2, 1, 2], [0, 2, 4], [0, 3, 4]]
                Rectangle {
                    required property var modelData
                    readonly property real v: m.llega(0.05 + modelData[1] * 0.07 + modelData[0] * 0.02)
                    x: 7 + modelData[0] * 25; y: 7 + modelData[1] * 25
                    width: modelData[2] * 25 - 4; height: 21; radius: 10.5
                    color: modelData[1] === 0 && modelData[0] === 0 ? Theme.accent : "#45ffffff"
                    opacity: m.visto(v)
                    scale: m.movimiento ? 0.5 + 0.5 * v : 1
                }
            }
        }
    }
}
