import QtQuick
import QtQuick.Controls.Basic

// El botón de la 1.7: una píldora de cristal grabado con los colores de la marca.
AbstractButton {
    id: b
    implicitWidth: Math.max(280, etiqueta.implicitWidth + 64); implicitHeight: 46
    scale: down ? 0.97 : hovered ? 1.02 : 1
    Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
    background: Canvas {
        id: pildora
        property bool encima: b.hovered || b.activeFocus
        onEncimaChanged: requestPaint()
        onWidthChanged: requestPaint()
        readonly property var tonos: etiqueta.tonos
        onTonosChanged: requestPaint()
        onPaint: {
            var c = getContext("2d"), w = width, h = height
            c.reset()
            function forma(dx, dy) { c.beginPath(); c.roundedRect(1.5 + dx, 1.5 + dy, w - 3, h - 3, (h - 3) / 2, (h - 3) / 2) }
            var g = c.createLinearGradient(0, 0, w, 0)
            g.addColorStop(0, tonos[0]); g.addColorStop(0.5, tonos[1]); g.addColorStop(1, tonos[2])
            c.globalAlpha = encima ? 0.26 : 0.14; c.fillStyle = g; forma(0, 0); c.fill()
            c.globalAlpha = 0.35; c.strokeStyle = "#0a0830"; c.lineWidth = 1.5; forma(0.9, 1); c.stroke()
            c.globalAlpha = 0.95; c.strokeStyle = g; c.lineWidth = 1.4; forma(-0.2, -0.3); c.stroke()
        }
    }
    contentItem: Item {
        TextoCristal {
            id: etiqueta
            anchors.centerIn: parent
            texto: b.text; tam: 16
        }
    }
    Accessible.name: text
}
