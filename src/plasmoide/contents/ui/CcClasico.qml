// El centro de control clásico (el de IslaUI 1.6): la tarjeta que sale bajo la barra.
// Se elige en Configuración, en lugar del de pantalla completa (CcCapa.qml).
import QtQuick
import QtQuick.Layouts
import QtQuick.Window
import org.kde.kirigami as Kirigami
import org.kde.plasma.core as PlasmaCore

Item {
    id: clasico
    property var host                       // la isla
    property var panel                      // su representación en la barra
    readonly property var cc: ccLoader.item
    Component.onCompleted: if (host && host.ccOpen) ccDialog.keep = true

    // centrado horizontalmente respecto a la ventana del panel
    PlasmaCore.Dialog {
        id: ccDialog
        property bool keep: false
        visible: host.ccOpen || keep     // sigue visible mientras dura la salida
        backgroundHints: PlasmaCore.Types.NoBackground   // sin ventana de fondo: solo flotan los controles
        // Por defecto el marco se dibuja "pegado" al borde inferior (sin borde ni esquinas abajo)
        location: PlasmaCore.Types.Floating
        hideOnWindowDeactivate: false
        onActiveChanged: if (!active && host.ccOpen) host.ccOpen = false
        onVisibleChanged: if (!visible) host.ccOpen = false

        readonly property var panelWin: panel.panelWin
        // En modo barra la ventana es más ancha y alta que los controles: ahí va el degradado,
        // que llega hasta el borde derecho de la pantalla
        // se ajusta al alto de cada pantalla: cabe entero entre la barra y el dock
        readonly property real room: panel.pantallaY + panel.pantallaH - y - (host.prefs.dockTamano || 52) - 30
        readonly property real ccS: panelWin ? Math.max(0.7, Math.min(1, room / dlgRoot.baseH)) : 1
        readonly property real cw: Math.round(352 * ccS)
        readonly property real ccX: !panelWin ? 0 : (host.barMode ? panel.popupX(cw) : Math.round(panelWin.x + panelWin.width / 2 - cw / 2))
        readonly property real padL: host.barMode ? 240 : 0
        // hasta casi la orilla de abajo, para que el degradado tenga sitio de sobra para desvanecerse
        readonly property real padB: host.barMode && panelWin && panelWin.screenH ? Math.max(0, panelWin.y + panelWin.screenH - y - dlgRoot.wantedH - 2) : 0
        readonly property real padR: host.barMode && panelWin ? Math.max(0, panelWin.x + panelWin.width - ccX - cw) : 0
        x: ccX - padL
        y: panelWin ? Math.round(panelWin.y + panelWin.height + 2) : 0

        mainItem: Item {
            id: dlgRoot
            readonly property real baseH: ccLoader.item ? ccLoader.item.fixedHeight : 734
            readonly property real wantedH: Math.round(baseH * ccDialog.ccS)
            readonly property real fullW: ccDialog.padL + ccDialog.cw + ccDialog.padR
            implicitWidth: fullW
            implicitHeight: wantedH + ccDialog.padB
            Layout.minimumWidth: fullW
            Layout.preferredWidth: fullW
            Layout.maximumWidth: fullW
            Layout.minimumHeight: wantedH + ccDialog.padB
            Layout.preferredHeight: wantedH + ccDialog.padB
            Layout.maximumHeight: wantedH + ccDialog.padB

            SoftShade {
                id: ccShade
                visible: host.barMode
                anchors.fill: parent
                tone: Kirigami.Theme.textColor.hslLightness < 0.5 ? "#ffffff" : "#000000"
                readonly property real v: ccLoader.item && ccLoader.item.veil !== undefined ? ccLoader.item.veil : 0
                opacity: v
                // crece desde arriba a la derecha (donde está el icono), sin despegarse de la orilla
                transform: Scale { origin.x: ccShade.width; origin.y: 0; xScale: 0.55 + 0.45 * ccShade.v; yScale: xScale }
            }
            // tocar el margen del degradado cierra el centro de control, como tocar fuera
            MouseArea { width: ccDialog.padL; height: parent.height; onClicked: host.ccOpen = false }
            MouseArea { x: ccDialog.padL; y: dlgRoot.wantedH; width: ccDialog.cw; height: ccDialog.padB; onClicked: host.ccOpen = false }

            Loader {
                id: ccLoader
                x: ccDialog.padL
                width: 352
                height: dlgRoot.baseH
                scale: ccDialog.ccS
                transformOrigin: Item.TopLeft
                readonly property bool appear: host.ccOpen
                // cada página anima sus piezas por separado (ver ControlCenter.qml)
                Component.onCompleted: setSource("ControlCenterClasico.qml", { "host": host })
            }
            Frost {
                id: ccFrost
                target: ccLoader
                running: host.ccOpen || ccDialog.keep
                interval: 16
            }
            Binding { target: ccLoader.item; property: "frost"; value: ccFrost.ok; when: ccLoader.item !== null }
            Binding { target: ccLoader.item; property: "originX"; value: (host.menuX - ccDialog.ccX) / ccDialog.ccS; when: ccLoader.item !== null && host.barMode && host.ccOpen }
            Text {
                renderType: host.txtRender
                anchors.centerIn: ccLoader
                visible: ccLoader.status === Loader.Error
                color: Kirigami.Theme.textColor
                text: "No se pudo cargar el centro de control"
            }
        }
    }

    Timer { id: ccExit; interval: 240; onTriggered: ccDialog.keep = false }
    Connections {
        target: host
        function onCcOpenChanged() {
            if (host.ccOpen) { ccExit.stop(); ccDialog.keep = true }
            else ccExit.restart()
        }
    }
}
