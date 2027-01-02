import QtQuick

// Letras de cristal grabado como las del número de versión: filo de luz con los colores de la marca
// arriba a la izquierda, sombra abajo a la derecha y un relleno que deja ver lo de atrás.
Item {
    id: t
    property string texto: ""
    property int tam: 24
    property real relleno: 0.85                 // cuánto brilla el vidrio por arriba
    readonly property var tonos: Theme.dark ? ["#aed6ff", "#cdb8ff", "#f5b2e6"] : ["#2f6fd0", "#6d4fd0", "#c2458f"]
    readonly property string fuente: "700 " + tam + "px \"" + Qt.application.font.family + "\""
    TextMetrics { id: medida; text: t.texto; font.family: Qt.application.font.family; font.pixelSize: t.tam; font.weight: Font.Bold }
    implicitWidth: Math.ceil(Math.max(medida.advanceWidth, medida.width) * 1.04) + 10
    implicitHeight: Math.ceil(t.tam * 1.35) + 6
    Accessible.role: Accessible.StaticText; Accessible.name: texto
    Canvas {
        id: lienzo
        width: t.width * 2; height: t.height * 2      // al doble, para que salga nítido
        scale: 0.5; transformOrigin: Item.TopLeft
        onPaint: {
            var c = getContext("2d"), d = Math.max(0.6, Math.min(1.1, t.tam * 0.03))   // canto fino: si se separa, se ve doble
            c.reset(); c.scale(2, 2)
            c.font = t.fuente; c.textAlign = "center"; c.textBaseline = "middle"
            var x = t.width / 2, y = t.height / 2
            var g = c.createLinearGradient(0, 0, t.width, 0)
            g.addColorStop(0, t.tonos[0]); g.addColorStop(0.5, t.tonos[1]); g.addColorStop(1, t.tonos[2])
            c.fillStyle = "rgba(10,8,48,0.30)"; c.fillText(t.texto, x + d * 0.4, y + d)
            c.fillStyle = g; c.fillText(t.texto, x, y)
            // brillo de vidrio: blanco arriba que se desvanece hacia abajo
            var v = c.createLinearGradient(0, y - t.tam * 0.5, 0, y + t.tam * 0.45)
            var luz = Theme.dark ? "255,255,255" : "20,22,58"
            v.addColorStop(0, "rgba(" + luz + "," + (0.85 * t.relleno) + ")"); v.addColorStop(0.55, "rgba(" + luz + ",0.15)"); v.addColorStop(1, "rgba(" + luz + ",0)")
            c.fillStyle = v; c.fillText(t.texto, x, y)
        }
        onWidthChanged: requestPaint()
        onCanvasSizeChanged: requestPaint()
    }
    onTextoChanged: lienzo.requestPaint()
    onTonosChanged: lienzo.requestPaint()
}
