// El centro de control a pantalla completa: desenfoque detrás, notificaciones a la izquierda, los
// controles a la derecha y la fila de estado de la barra bajando hasta ellos.
import QtQuick
import QtQuick.Window
import org.kde.kirigami as Kirigami
import org.kde.layershell 1.0 as LayerShell

Window {
    id: win
    property var host                       // la isla
    property var panel                      // su representación en la barra
    readonly property var cc: carga.item
    readonly property bool abierto: !!(host && host.ccOpen)

    transientParent: null
    flags: Qt.FramelessWindowHint
    color: "transparent"
    width: Screen.width; height: Screen.height
    visible: false
    LayerShell.Window.scope: "islaui-cc"
    LayerShell.Window.layer: LayerShell.Window.LayerOverlay
    LayerShell.Window.anchors: LayerShell.Window.AnchorTop | LayerShell.Window.AnchorBottom | LayerShell.Window.AnchorLeft | LayerShell.Window.AnchorRight
    LayerShell.Window.exclusionZone: -1
    LayerShell.Window.keyboardInteractivity: abierto ? LayerShell.Window.KeyboardInteractivityOnDemand : LayerShell.Window.KeyboardInteractivityNone

    // ---- dónde va cada cosa (en coordenadas de este monitor) ----
    property real ccS: 1
    property real lx: 0
    property real ly: 0
    property real vuelo: 0                  // 0: la fila de estado está en la barra; 1: ya bajó
    property real corte: 0                  // dónde empieza esa fila dentro de la barra
    readonly property real fila: 2          // lo que se corren los controles para dejarle sitio a la fila de estado
    // el reloj, las notificaciones y los widgets empiezan donde la primera fila de controles
    readonly property real bajada: Math.round(55 * ccS)
    property real hora: 0                   // dónde empieza la hora dentro de la barra
    // las notificaciones se ensanchan mientras quede sitio para los widgets
    readonly property real avisosAncho: Math.round(Math.max(328, Math.min(430, (lx - 72 - 56) / ccS - 320)))
    function colocar() {
        var p = panel.panelWin
        if (!p) return
        var alto = cc ? cc.fixedHeight : 734
        ly = Math.round(p.y - Screen.virtualY + p.height + 2)
        ccS = Math.max(0.7, Math.min(1, (height - ly - fila - (host.prefs.dockTamano || 52) - 30) / alto))
        var cw = Math.round(352 * ccS)
        var x = (host.barMode ? panel.popupX(cw) : p.x + p.width / 2 - cw / 2) - Screen.virtualX
        lx = Math.round(Math.max(8, Math.min(width - cw - 8, x)))
    }
    function alzar() {
        salida.stop(); regreso.stop(); quitar.stop()
        // si el fondo ya se había ido, esta ventana vuelve a salir después de él
        if (visible && !telon.visible) { visible = false; host.ccRelevo = false; vuelo = 0 }
        host.pinScreen(telon)
        host.pinScreen(win)
        colocar()
        corte = panel.estadoX()
        hora = panel.relojX()
        if (visible) { mostrar(); return }     // se volvió a abrir mientras se cerraba
        tope.restart()                         // por si la foto de la barra no llega
        panel.foto(function(r) {
            win.barra = r.url
            if (win.abierto && !win.visible) win.mostrar()
        })
    }
    Timer { id: tope; interval: 220; onTriggered: win.mostrar() }
    // Relevo sin huecos: primero aparece esta ventana con la copia de la fila justo encima de la de
    // verdad; cuando ya se dibujó, se quita la de la barra y entonces la copia empieza a bajar
    property int cuadros: -1               // fotogramas dibujados desde que se mostró (-1: ya relevada)
    function mostrar() {
        tope.stop()
        if (!abierto) return
        if (!telon.visible) {
            esperando = true
            telon.visible = true
            sinTelon.restart()
            return
        }
        presentar()
    }
    function presentar() {
        esperando = false
        sinTelon.stop()
        if (!abierto) return
        colocar()
        corte = panel.estadoX()
        hora = panel.relojX()
        host.ccCorte = corte
        var ya = visible
        cuadros = 0
        visible = true
        host.ccListo = true
        requestActivate()
        Qt.callLater(function() { if (win.abierto) win.colocar() })
        if (ya) relevar()
        else sinCuadros.restart()
    }
    function relevar() {
        if (cuadros < 0) return
        cuadros = -1
        sinCuadros.stop()
        if (!abierto) return
        host.ccRelevo = true
        ida.restart()
    }
    onFrameSwapped: if (cuadros >= 0 && ++cuadros >= 3) relevar()
    Timer { id: sinCuadros; interval: 150; onTriggered: win.relevar() }
    // La última foto de la barra. Solo se guarda su dirección: la imagen la carga Image en el momento,
    // antes de que Qt suelte el resultado de la captura
    property url barra
    function retratar() { if (abierto) panel.foto(function(r) { win.barra = r.url }) }
    Timer { interval: 1000; repeat: true; running: win.abierto && win.visible; onTriggered: win.retratar() }
    onAbiertoChanged: {
        if (abierto) alzar()
        else { tope.stop(); sinTelon.stop(); sinCuadros.stop(); cuadros = -1; esperando = false; quitar.restart(); host.ccListo = false; ida.stop(); vuelta.restart(); regreso.restart(); salida.restart() }
    }
    Component.onCompleted: if (abierto) alzar()
    onWidthChanged: if (visible) colocar()
    onActiveChanged: if (!active && abierto) host.ccOpen = false
    // la de verdad vuelve cuando la copia ya regresó a su sitio, y la ventana se va un poco después
    Timer { id: regreso; interval: 340; onTriggered: win.host.ccRelevo = false }
    Timer { id: salida; interval: 460; onTriggered: { win.visible = false; win.vuelo = 0 } }
    SequentialAnimation {
        id: ida
        PauseAnimation { duration: 20 }     // que la barra alcance a quitar la suya
        NumberAnimation { target: win; property: "vuelo"; to: 1; duration: 540; easing.type: Easing.OutQuart }
    }
    NumberAnimation { id: vuelta; target: win; property: "vuelo"; to: 0; duration: 320; easing.type: Easing.InOutCubic }
    Shortcut { sequence: "Escape"; onActivated: win.host.ccOpen = false }

    // El fondo desenfocado va en su propia ventana, debajo de esta: así KWin puede fundirla entera,
    // desenfoque incluido (efecto islaui_velo). El tipo "splash" es su seña para reconocerla
    Window {
        id: telon
        transientParent: null
        flags: Qt.FramelessWindowHint | Qt.WindowTransparentForInput
        color: "transparent"
        width: Screen.width; height: Screen.height
        visible: false
        LayerShell.Window.scope: "splash"
        LayerShell.Window.layer: LayerShell.Window.LayerOverlay
        LayerShell.Window.anchors: LayerShell.Window.AnchorTop | LayerShell.Window.AnchorBottom | LayerShell.Window.AnchorLeft | LayerShell.Window.AnchorRight
        LayerShell.Window.exclusionZone: -1
        LayerShell.Window.keyboardInteractivity: LayerShell.Window.KeyboardInteractivityNone
        onFrameSwapped: if (win.esperando) win.presentar()
        Item {
            id: velo
            anchors.fill: parent
            Rectangle {
                property bool isGlass: true
                anchors.fill: parent
                color: Qt.alpha(win.panel.Kirigami.Theme.backgroundColor, frost.ok ? 0.48 : 0.92)
            }
        }
        // antes del primer fotograma: la ventana ya nace desenfocada
        Frost { id: frost; target: velo; running: telon.visible; interval: 16; eager: true }
    }
    // esta ventana sale cuando la del fondo ya está puesta, para quedar encima
    property bool esperando: false
    Timer { id: sinTelon; interval: 80; onTriggered: win.presentar() }
    // el fondo empieza a irse mientras los controles se recogen
    Timer { id: quitar; interval: 90; onTriggered: telon.visible = false }

    Item {
        id: lienzo
        anchors.fill: parent
        // en una ventana suelta Kirigami tomaría los colores de las aplicaciones: se usan los del panel
        Kirigami.Theme.inherit: false
        Kirigami.Theme.textColor: win.panel.Kirigami.Theme.textColor
        Kirigami.Theme.backgroundColor: win.panel.Kirigami.Theme.backgroundColor
        Kirigami.Theme.highlightColor: win.panel.Kirigami.Theme.highlightColor
        Kirigami.Theme.highlightedTextColor: win.panel.Kirigami.Theme.highlightedTextColor

        MouseArea { anchors.fill: parent; onClicked: if (!(win.cc && win.cc.editing)) win.host.ccOpen = false }

        Loader {
            id: carga
            x: win.lx; y: win.ly + win.fila
            width: 352
            height: item ? item.fixedHeight : 734
            scale: win.ccS
            transformOrigin: Item.TopLeft
            // cada página anima sus piezas por separado (ver ControlCenter.qml)
            Component.onCompleted: setSource("ControlCenter.qml", { "host": win.host })
            onLoaded: win.colocar()
        }
        Binding { target: carga.item; property: "frost"; value: frost.ok; when: carga.item !== null }
        Binding { target: carga.item; property: "notifX"; value: (72 - win.lx) / win.ccS; when: carga.item !== null }
        Binding { target: carga.item; property: "notifY"; value: (win.bajada - 16) / win.ccS; when: carga.item !== null }
        Binding { target: carga.item; property: "originX"; value: (win.host.menuX - Screen.virtualX - win.lx) / win.ccS; when: carga.item !== null && win.host.barMode && win.abierto }

        Binding { target: carga.item; property: "notifW"; value: win.avisosAncho; when: carga.item !== null }
        // los widgets, en el hueco entre las notificaciones y los controles
        CcWidgets {
            host: win.host
            appear: win.abierto && win.host.ccListo === true
            frosted: frost.ok
            linea: win.bajada / win.ccS
            editing: !!(win.cc && win.cc.editing)
            x: 72 + Math.round(win.avisosAncho * win.ccS) + 28
            y: win.ly + win.fila
            scale: win.ccS
            transformOrigin: Item.TopLeft
            width: (win.lx - x - 28) / win.ccS
            height: (win.height - y - 40) / win.ccS
            visible: width >= 320
        }

        // de la barra solo baja la parte de estado (iconos, clima y hora), como una fila hasta encima
        // de los controles, sin la franja oscura; los menús no salen aquí
        Item {
            id: barra
            readonly property var sitio: win.panel.panelWin
            readonly property real bx: sitio ? sitio.x - Screen.virtualX : 0
            readonly property real by: sitio ? sitio.y - Screen.virtualY : 0
            visible: sitio !== null

            Item {
                // la hora se desvanece al bajar y los iconos quedan alineados con el borde derecho de los controles
                readonly property real sinHora: Math.max(0, win.panel.width - win.hora)
                readonly property real finX: win.lx + 340 * win.ccS + 16 - width + 1.12 * sinHora
                readonly property real finY: barra.by + 12    // baja solo un poco
                x: barra.bx + win.corte + (finX - barra.bx - win.corte) * win.vuelo
                y: barra.by + (finY - barra.by) * win.vuelo
                width: win.panel.width - win.corte; height: win.panel.height
                transformOrigin: Item.Right
                scale: 1 + 0.12 * win.vuelo
                clip: true
                Item {
                    width: parent.width - parent.sinHora; height: parent.height
                    clip: true
                    Image { x: -win.corte; source: win.barra; width: win.panel.width; height: win.panel.height }
                }
                Item {
                    x: parent.width - parent.sinHora; width: parent.sinHora; height: parent.height
                    clip: true
                    opacity: Math.max(0, 1 - 2 * win.vuelo)
                    Image { x: -win.hora; source: win.barra; width: win.panel.width; height: win.panel.height }
                }
                MouseArea { anchors.fill: parent; onClicked: (m) => win.panel.toque(win.corte + m.x) }
            }
        }

        Text {
            anchors.centerIn: carga
            visible: carga.status === Loader.Error
            color: Kirigami.Theme.textColor
            text: "No se pudo cargar el centro de control"
        }
    }
}
