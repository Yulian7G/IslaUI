// El efecto de apertura discreto: dos aros finos que se abren en el suelo, bajo el icono que acaba de
// caer. Solo existe mientras dura.
import QtQuick

Item {
    id: o
    property real p: 0               // avance, de 0 a 1

    Repeater {
        model: [0, 0.25]
        Rectangle {
            required property real modelData
            readonly property real va: Math.max(0, Math.min(1, (o.p - modelData) / 0.75))
            width: o.width * (0.7 + 0.6 * (1 - Math.pow(1 - va, 3))); height: width; radius: width / 2
            x: (o.width - width) / 2; y: o.height * 0.95 - height / 2
            visible: va > 0 && va < 1
            opacity: 0.65 * (1 - va)
            color: "transparent"
            border.width: Math.max(1.5, o.width * 0.05); border.color: "#ffffff"
            antialiasing: true
            transform: Scale { origin.y: height / 2; yScale: 0.26 }
        }
    }
}
