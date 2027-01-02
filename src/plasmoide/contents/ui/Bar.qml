// Barra propia anclada arriba (sin panel de Plasma). Vive detrás de las ventanas; con una ventana
// maximizada baja animada, con fondo desenfocado, al llevar el cursor al borde superior.
import QtQuick
import QtQuick.Window
import org.kde.kirigami as Kirigami
import org.kde.layershell as LayerShell

Window {
    id: bar
    property Component island
    property var targetScreen: null
    property var pinFn: null
    property var remapFn: null
    property bool _remapping: false
    property bool _sawPlaceholder: false
    readonly property int barH: 44
    // al cambiar de monitor sube y se va; en el nuevo baja con un rebote
    property bool mudando: false
    property bool sinAnimar: false
    property bool viajando: false
    property real salto: mudando ? 1 : 0
    Behavior on salto {
        enabled: !bar.sinAnimar
        NumberAnimation {
            duration: bar.mudando ? 480 : 760
            easing.type: bar.mudando ? Easing.InOutCubic : Easing.OutBack
            easing.overshoot: 0.9
        }
    }
    // geometría que usa la isla para colocar sus menús y ventanas
    readonly property var geo: ({ x: Screen.virtualX, y: Screen.virtualY, width: Screen.width, height: barH, screenH: Screen.height })

    width: Screen.width
    height: barH
    color: "transparent"
    flags: Qt.FramelessWindowHint
    transientParent: null

    property bool raised: false        // por encima de las ventanas
    // Con el centro de control abierto, la copia de la fila de estado la releva: solo se quita esa
    // parte (de "corte" en adelante). El fondo y lo demás se quedan, y el velo los cubre con su fundido;
    // quitarlos de golpe dejaba asomar los botones de la ventana maximizada
    property bool oculta: false
    property real corte: 0
    readonly property bool solid: raised   // la isla usa los colores del tema mientras hay fondo
    LayerShell.Window.scope: "dock"
    LayerShell.Window.layer: raised ? LayerShell.Window.LayerTop : LayerShell.Window.LayerBottom
    LayerShell.Window.anchors: LayerShell.Window.AnchorTop | LayerShell.Window.AnchorLeft | LayerShell.Window.AnchorRight
    LayerShell.Window.exclusionZone: 0
    LayerShell.Window.keyboardInteractivity: LayerShell.Window.KeyboardInteractivityNone
    function syncBarVisible() {
        var want = !bar._remapping && bar.targetScreen !== null
        if (shadeWin.visible !== want) shadeWin.visible = want
        if (bar.visible !== want) bar.visible = want
        if (stripWin.visible !== want) stripWin.visible = want
    }
    function repinBar() {
        if (!bar.targetScreen || !bar.pinFn) return
        var need = bar._sawPlaceholder || (bar.remapFn && (bar.remapFn(bar, bar.targetScreen) || bar.remapFn(shadeWin, bar.targetScreen) || bar.remapFn(stripWin, bar.targetScreen)))
        bar._sawPlaceholder = false
        if (!need) {
            bar.pinFn(bar, bar.targetScreen)
            bar.pinFn(shadeWin, bar.targetScreen)
            bar.pinFn(stripWin, bar.targetScreen)
            syncBarVisible()
            return
        }
        bar._remapping = true
        syncBarVisible()
        bar.pinFn(bar, bar.targetScreen)
        bar.pinFn(shadeWin, bar.targetScreen)
        bar.pinFn(stripWin, bar.targetScreen)
        remapBackBarT.restart()
    }
    Timer { id: remapBackBarT; interval: 60; onTriggered: { bar._remapping = false; bar.syncBarVisible() } }
    Timer { id: repinBarT; interval: 180; onTriggered: bar.repinBar() }
    Connections {
        target: Qt.application
        function onScreensChanged() {
            if (!bar.targetScreen) bar._sawPlaceholder = true
            repinBarT.restart()
        }
    }
    onTargetScreenChanged: {
        if (!bar.targetScreen) bar._sawPlaceholder = true
        repinBarT.restart()
    }
    // primero la sombra, para que quede debajo de los iconos
    Component.onCompleted: {
        if (pinFn && targetScreen) { pinFn(bar, targetScreen); pinFn(shadeWin, targetScreen); pinFn(stripWin, targetScreen) }
        rest(); syncBarVisible()
    }
    onRaisedChanged: requestUpdate()

    // Sombra del escritorio: más alta que la barra y con caída curva, para que no se vea dónde termina.
    // Va en su propia ventana, detrás, y deja pasar los clics.
    Window {
        id: shadeWin
        transientParent: null
        width: Screen.width
        height: 104
        color: "transparent"
        flags: Qt.FramelessWindowHint | Qt.WindowTransparentForInput
        LayerShell.Window.scope: "dock"
        LayerShell.Window.layer: LayerShell.Window.LayerBottom
        LayerShell.Window.anchors: LayerShell.Window.AnchorTop | LayerShell.Window.AnchorLeft | LayerShell.Window.AnchorRight
        LayerShell.Window.exclusionZone: 0
        LayerShell.Window.keyboardInteractivity: LayerShell.Window.KeyboardInteractivityNone

        Rectangle {
            id: shade
            anchors.fill: parent
            opacity: Math.max(0, Math.min(1, 1 - bar.salto))
            readonly property color tone: holder.item && holder.item.fg.hslLightness < 0.5 ? "#ffffff" : "#000000"
            gradient: Gradient {
                GradientStop { position: 0.00; color: Qt.alpha(shade.tone, 0.300) }
                GradientStop { position: 0.12; color: Qt.alpha(shade.tone, 0.270) }
                GradientStop { position: 0.25; color: Qt.alpha(shade.tone, 0.215) }
                GradientStop { position: 0.38; color: Qt.alpha(shade.tone, 0.155) }
                GradientStop { position: 0.50; color: Qt.alpha(shade.tone, 0.100) }
                GradientStop { position: 0.62; color: Qt.alpha(shade.tone, 0.058) }
                GradientStop { position: 0.75; color: Qt.alpha(shade.tone, 0.027) }
                GradientStop { position: 0.88; color: Qt.alpha(shade.tone, 0.008) }
                GradientStop { position: 1.00; color: Qt.alpha(shade.tone, 0.000) }
            }
        }
    }

    // Si no se puede consultar las ventanas, se comporta como si hubiera una maximizada
    Loader { id: maxInfo; source: "Maximized.qml" }
    Binding {
        target: maxInfo.item
        when: maxInfo.item !== null
        property: "screenRect"
        value: Qt.rect(bar.geo.x, bar.geo.y, bar.geo.width, bar.geo.screenH)
    }
    readonly property bool maximized: maxInfo.status === Loader.Error || (maxInfo.item !== null && maxInfo.item.any)

    readonly property bool inUse: stripHover.hovered || barHover.hovered || (holder.item !== null && holder.item.popupOpen === true)
    function sync() {
        if (inUse && (maximized || raised)) {
            hideTimer.stop()
            if (!raised) showTimer.restart()
            // arriba pero no del todo a la vista (ocultándose o a medias): se vuelve a mostrar.
            // Así nunca queda una barra invisible tapando la ventana
            else if (!showAnim.running && (hideAnim.running || dropTimer.running || content.y < 0 || content.opacity < 1)) {
                hideAnim.stop(); dropTimer.stop(); showAnim.restart()
            }
        } else {
            showTimer.stop()
            if (raised && !hideAnim.running && !dropTimer.running) hideTimer.restart()
        }
    }
    onInUseChanged: sync()
    // Con una ventana maximizada la barra reposa ya oculta. Si no, al subirla a la capa superior se
    // veía un instante la imagen anterior (entera y sin fondo) antes de empezar a bajar.
    function rest() {
        content.y = maximized ? -barH : 0
        content.opacity = maximized ? 0 : 1
    }
    onMaximizedChanged: {
        if (!maximized) {
            showTimer.stop(); hideTimer.stop(); showAnim.stop(); hideAnim.stop(); dropTimer.stop()
            raised = false
            rest()
            return
        }
        if (!raised) rest()
        sync()
    }
    Timer {
        id: showTimer; interval: 150
        onTriggered: { dropTimer.stop(); content.y = -bar.barH; content.opacity = 0; bar.raised = true; showAnim.restart() }
    }
    // se baja de capa cuando el fotograma oculto ya se dibujó
    Timer { id: dropTimer; interval: 80; onTriggered: { bar.raised = false; bar.rest() } }
    Timer { id: hideTimer; interval: 700; onTriggered: hideAnim.restart() }
    ParallelAnimation {
        id: showAnim
        NumberAnimation { target: content; property: "y"; to: 0; duration: 550; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.04, 0, 0.08, 0.137, 0.12, 0.274, 0.173, 0.456, 0.227, 0.639, 0.28, 0.759, 0.347, 0.909, 0.413, 0.974, 0.48, 1.002, 0.56, 1.037, 0.64, 1.026, 0.72, 1.019, 0.813, 1.012, 0.907, 1, 1, 1] }
        NumberAnimation { target: content; property: "opacity"; to: 1; duration: 300; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.32, 0.72, 0, 1, 1, 1] }
    }
    SequentialAnimation {
        id: hideAnim
        ParallelAnimation {
            NumberAnimation { target: content; property: "y"; to: -bar.barH; duration: 300; easing.type: Easing.InCubic }
            NumberAnimation { target: content; property: "opacity"; to: 0; duration: 300; easing.type: Easing.InQuad }
        }
        ScriptAction { script: dropTimer.restart() }
    }

    // franja de 2 px pegada al borde, siempre encima de las ventanas normales (no de las de pantalla completa)
    Window {
        id: stripWin
        transientParent: null
        width: Screen.width
        height: 2
        color: "transparent"
        flags: Qt.FramelessWindowHint
        LayerShell.Window.scope: "dock"
        LayerShell.Window.layer: LayerShell.Window.LayerTop
        LayerShell.Window.anchors: LayerShell.Window.AnchorTop | LayerShell.Window.AnchorLeft | LayerShell.Window.AnchorRight
        LayerShell.Window.exclusionZone: -1
        LayerShell.Window.keyboardInteractivity: LayerShell.Window.KeyboardInteractivityNone
        Component.onCompleted: { if (bar.pinFn) bar.pinFn(stripWin, bar.targetScreen); visible = true }
        Item { anchors.fill: parent; HoverHandler { id: stripHover } }
    }
    // El puntero se vigila en el contenedor de todo: si estuviera en una capa aparte, al pasar sobre
    // un icono o la píldora (que capturan el puntero) la barra creería que te fuiste y se escondería
    Item {
        anchors.fill: parent
        HoverHandler { id: barHover }

        Item {
            id: content
            width: bar.width
            height: bar.barH
            transform: Translate { y: -(bar.barH + 24) * bar.salto }

            // Fondo de vidrio, solo sobre una ventana
            Rectangle {
                property bool isGlass: true
                anchors.fill: parent
                visible: bar.raised && opacity > 0.01
                color: Qt.alpha(Kirigami.Theme.backgroundColor, frost.ok ? 0.45 : 0.90)
                Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Qt.alpha(Kirigami.Theme.textColor, 0.14) }
            }
            Item {
                width: bar.oculta && bar.corte > 0 ? bar.corte : parent.width
                height: parent.height
                clip: bar.oculta
                Loader {
                    id: holder
                    width: content.width; height: content.height
                    sourceComponent: bar.island
                }
            }
        }
    }
    Frost {
        id: frost
        target: content
        running: true
        interval: showAnim.running || hideAnim.running || (bar.salto !== 0 && bar.salto !== 1) ? 16 : 50
    }
}
