// La distribución del teclado directa de Plasma: avisa al instante de cada cambio, como el volumen y el brillo.
// Se carga con un Loader: si este módulo no está o cambió, la isla sigue funcionando sin errores.
import QtQuick
import org.kde.plasma.workspace.keyboardlayout

Item {
    id: t
    property int lastIdx: -1
    readonly property bool listo: !!kl.layoutsList && kl.layoutsList.length > 0
    readonly property int count: kl.layoutsList ? kl.layoutsList.length : 0
    readonly property int index: kl.layout
    readonly property var current: (listo && kl.layout >= 0 && kl.layout < kl.layoutsList.length) ? kl.layoutsList[kl.layout] : null
    readonly property string shortName: current ? String(current.shortName || "").trim() : ""
    readonly property string displayName: current ? String(current.displayName || "").trim() : ""
    readonly property string longName: current ? String(current.longName || "").trim() : ""
    readonly property string code: (displayName !== "" ? displayName : shortName).toUpperCase()
    readonly property string label: longName !== "" ? longName : (displayName !== "" ? displayName : shortName.toUpperCase())
    signal cambio()

    onListoChanged: if (listo && lastIdx < 0) lastIdx = kl.layout

    KeyboardLayout {
        id: kl
        onLayoutChanged: {
            if (!t.listo) return
            if (t.lastIdx < 0) { t.lastIdx = layout; return }
            if (layout !== t.lastIdx) {
                t.lastIdx = layout
                t.cambio()
            }
        }
    }
}
