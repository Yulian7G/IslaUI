// El efecto de apertura de las apps que no son de Isla ni de KDE: dos ondas de luz y unas estrellas
// alrededor del icono. No toca su dibujo. Solo existe mientras dura.
import QtQuick
import QtQuick.Shapes

Item {
    id: d
    property real p: 0               // avance, de 0 a 1

    Repeater {
        model: [{ sale: 0, tinta: "#ffffff" }, { sale: 0.22, tinta: "#7fd4ff" }]
        Rectangle {
            required property var modelData
            readonly property real va: Math.max(0, Math.min(1, (d.p - modelData.sale) / 0.7))
            anchors.centerIn: parent
            width: d.width * (0.94 + 0.62 * (1 - Math.pow(1 - va, 3))); height: width; radius: width * 0.3
            visible: va > 0 && va < 1
            opacity: 1 - va
            color: "transparent"
            border.width: Math.max(1, d.width * 0.07 * (1 - va)); border.color: modelData.tinta
            antialiasing: true
        }
    }
    Repeater {
        model: ["#ffffff", "#ffd60a", "#7fd4ff", "#ff8fc0", "#ffffff", "#8dffb8"]
        Item {
            id: estrella
            required property string modelData
            required property int index
            readonly property real angulo: (index * 60 - 60) * Math.PI / 180
            readonly property real lejos: d.width * (0.46 + 0.34 * (1 - Math.pow(1 - d.p, 2)))
            readonly property real lado: d.width * (index % 2 === 0 ? 0.34 : 0.23)
            x: d.width / 2 + Math.cos(angulo) * lejos
            y: d.height / 2 + Math.sin(angulo) * lejos
            scale: Math.sin(Math.PI * d.p)
            rotation: 90 * d.p
            Shape {   // destello de cuatro puntas, con los lados curvos
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    id: punta
                    readonly property real r: estrella.lado / 2
                    strokeColor: "transparent"; fillColor: estrella.modelData
                    startX: 0; startY: -r
                    PathQuad { x: punta.r; y: 0; controlX: 0; controlY: 0 }
                    PathQuad { x: 0; y: punta.r; controlX: 0; controlY: 0 }
                    PathQuad { x: -punta.r; y: 0; controlX: 0; controlY: 0 }
                    PathQuad { x: 0; y: -punta.r; controlX: 0; controlY: 0 }
                }
            }
        }
    }
}
