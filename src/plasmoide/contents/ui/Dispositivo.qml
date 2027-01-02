// Los aparatos en 3D de los avisos. Ya vienen renderizados como una tira de 48 cuadros por aparato, así que
// la gráfica solo mueve un recorte de una imagen. p va de 0 (guardado o apagado) a 1 (fuera o encendido):
// al desconectar es lo mismo al revés y en reposo no repinta nada.
import QtQuick

Item {
    id: d
    property string kind: "earbuds"     // earbuds | headset | phone | laptop | speaker | speakerbox |
                                        // speakermini | speakertower | gamepad | gamepad2 | mouse | keyboard
    property real p: 1
    property bool activo: true          // fuera de la vista no se carga la imagen (se libera la memoria)
    width: 90
    height: 90
    clip: true

    readonly property int cuadro: Math.max(0, Math.min(47, Math.round(p * 47)))

    Image {
        width: d.width * 8
        height: d.height * 6
        x: -(d.cuadro % 8) * d.width
        y: -Math.floor(d.cuadro / 8) * d.height
        source: d.activo ? Qt.resolvedUrl("../images/aparato-" + d.kind + ".webp") : ""
        cache: false
        asynchronous: true
        smooth: true
    }
}
