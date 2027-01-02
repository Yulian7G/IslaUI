import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Window
import Cristal

// Bienvenida tras actualizar: la versión en cristal sobre el agua y luego, una página por novedad.
Rectangle {
    id: w
    property string version: ""
    property var cosas: []
    property bool beta: false
    signal cerrar()

    color: "transparent"                 // se ve el vidrio desenfocado de la ventana
    // el fondo mueve la ventana (no tiene barra de título) y el doble clic la maximiza
    MouseArea {
        anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.AllButtons
        onWheel: e => e.accepted = true
        onDoubleClicked: e => { var v = w.Window.window; if (e.button === Qt.LeftButton) v.visibility === Window.Maximized ? v.showNormal() : v.showMaximized() }
        DragHandler {
            target: null
            onActiveChanged: if (active) w.Window.window.startSystemMove()
        }
    }

    // si vienes de varias versiones atrás: las más nuevas con su página y el resto en una lista
    // "destacar" (agradecimientos): en la lista va arriba, pero aquí tiene su página casi al final
    function conPagina(c, i) { return cosas.length <= 8 || !!c.destacar || i >= cosas.length - 7 }
    readonly property var destacadas: cosas.filter((c, i) => conPagina(c, i) && !c.destacar).concat(cosas.filter(c => !!c.destacar))
    readonly property var resto: cosas.filter((c, i) => !conPagina(c, i))
    readonly property int paginas: 1 + destacadas.length + (resto.length ? 1 : 0)
    property int pagina: 0
    property bool fondoPuesto: false
    signal ponerFondo(string id)

    Item {
        id: escena
        anchors.centerIn: parent
        width: 860; height: 760
        scale: Math.min(1, w.width / width, w.height / height)

        AbstractButton {
            anchors { right: parent.right; top: parent.top; rightMargin: 56; topMargin: 24 }
            visible: w.pagina < w.paginas - 1
            padding: 10
            contentItem: Label { text: "Saltar"; color: Theme.sub; font.pixelSize: 14 }
            onClicked: w.pagina = w.paginas - 1
        }

        Loader {
            id: hoja
            x: 0; y: 70; width: parent.width; height: 540
            sourceComponent: w.pagina === 0 ? inicio : w.pagina <= w.destacadas.length ? novedad : lista
        }
        Connections {
            target: w
            function onPaginaChanged() { entrada.restart() }
        }
        ParallelAnimation {
            id: entrada
            NumberAnimation { target: hoja; property: "scale"; from: 0.88; to: 1; duration: 520; easing.type: Easing.OutBack }
            NumberAnimation { target: hoja; property: "opacity"; from: 0; to: 1; duration: 320; easing.type: Easing.OutCubic }
        }

        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 626; spacing: 4
            Repeater {
                model: w.paginas
                delegate: AbstractButton {
                    id: punto
                    required property int index
                    implicitHeight: 32
                    padding: 4
                    Accessible.name: "Página " + (index + 1)
                    contentItem: Item {
                        implicitWidth: barra.width
                        Rectangle {
                            id: barra
                            anchors.verticalCenter: parent.verticalCenter
                            width: punto.index === w.pagina ? 26 : 8; height: 8; radius: 4
                            color: punto.index === w.pagina ? Theme.text : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.22)
                            Behavior on width { NumberAnimation { duration: 300; easing.type: Easing.OutBack } }
                        }
                    }
                    onClicked: w.pagina = index
                }
            }
        }

        BotonIsla {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 678
            width: 300; height: 48
            text: w.pagina === w.paginas - 1 ? "Empezar" : "Continuar"
            onClicked: { if (w.pagina === w.paginas - 1) w.cerrar(); else w.pagina++ }
        }
    }

    Component {
        id: inicio
        Item {
            Marea {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 6; width: 640; height: width / 2
                version: w.version
            }
            TextoCristal {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 340
                texto: "Bienvenido a IslaUI"; tam: 38
            }
            Rectangle {   // que no quede duda: es una beta
                visible: w.beta
                anchors.horizontalCenter: parent.horizontalCenter
                y: 442
                width: sello.implicitWidth + 32; height: 34; radius: 17
                color: "#33ff9f0a"; border.color: "#99ff9f0a"
                Label { id: sello; anchors.centerIn: parent; text: "Estás en una versión BETA"; color: Theme.dark ? "#ffb340" : "#8a5300"; font.pixelSize: 14; font.weight: Font.Bold }
                SequentialAnimation on scale {
                    loops: Animation.Infinite; running: w.beta
                    NumberAnimation { to: 1.05; duration: 900; easing.type: Easing.InOutSine }
                    NumberAnimation { to: 1; duration: 900; easing.type: Easing.InOutSine }
                }
            }
            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 492
                text: w.beta ? "¿Algo falla? Repórtalo desde IslaUI → Sistema." : "Nuevo logo, dock animado y más."
                color: Theme.sub; font.pixelSize: 18
            }
        }
    }
    Component {
        id: novedad
        Item {
            id: hojaNovedad
            readonly property var cosa: w.destacadas[Math.max(0, Math.min(w.destacadas.length - 1, w.pagina - 1))] || ({})
            Dibujo {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 12
                tipo: hojaNovedad.cosa.dibujo || ""
                tinta: hojaNovedad.cosa.color || "#0a84ff"
            }
            Column {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 372; width: 620; spacing: 12
                Label { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap; text: hojaNovedad.cosa.titulo || ""; color: Theme.text; font.pixelSize: 32; font.weight: Font.ExtraBold }
                Label { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap; text: hojaNovedad.cosa.texto || ""; color: Theme.sub; font.pixelSize: 17; lineHeight: 1.2 }
                // nada cambia solo: el fondo nuevo se pone si lo pides
                GButton {
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible: !!hojaNovedad.cosa.fondo
                    text: w.fondoPuesto ? "Fondo puesto ✓" : "Poner este fondo"
                    enabled: !w.fondoPuesto
                    onClicked: { w.ponerFondo(hojaNovedad.cosa.fondo); w.fondoPuesto = true }
                }
            }
        }
    }
    Component {
        id: lista
        Item {
            Label { id: titulo; anchors.horizontalCenter: parent.horizontalCenter; text: "Y además"; color: Theme.text; font.pixelSize: 32; font.weight: Font.ExtraBold }
            ListView {
                anchors { top: titulo.bottom; topMargin: 20; bottom: parent.bottom; horizontalCenter: parent.horizontalCenter }
                width: 600; clip: true; spacing: 10
                model: w.resto
                boundsBehavior: Flickable.StopAtBounds
                delegate: Rectangle {
                    required property var modelData
                    width: ListView.view.width; height: textos.implicitHeight + 24; radius: 18
                    color: Theme.card
                    Column {
                        id: textos
                        x: 18; y: 12; width: parent.width - 36; spacing: 3
                        Label { width: parent.width; wrapMode: Text.WordWrap; text: modelData.titulo || ""; color: Theme.text; font.pixelSize: 15; font.weight: Font.DemiBold }
                        Label { width: parent.width; wrapMode: Text.WordWrap; text: modelData.texto || ""; color: Theme.sub; font.pixelSize: 13 }
                    }
                }
            }
        }
    }
}
