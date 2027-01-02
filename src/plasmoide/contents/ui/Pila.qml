// Uno o varios widgets en la misma casilla. Con varios es una pila: se pasa con la rueda o con sus puntos.
import QtQuick
import org.kde.kirigami as Kirigami
import "catalog.js" as Cat

Item {
    id: pila
    property var cards: []              // [{kind, v, src}]
    property int at: 0
    property var elegir                 // function (card) -> Component que lo dibuja
    property bool pasable: true
    signal pasar(int nuevo)
    signal mantenido()                  // pulsado un rato: a editar
    // al caerle otro encima: entra desde arriba y un borde se abre hacia fuera
    function recibir() { llega.restart() }
    // al sacarle uno: el que queda da un respingo
    function ceder() { cede.restart() }
    readonly property int actual: Math.max(0, Math.min(cards.length - 1, at))
    readonly property var card: cards.length ? cards[actual] : null
    readonly property var medida: card ? Cat.size(card.kind, card.v) : [158, 158]
    readonly property Item cara: cargado.item
    width: medida[0]; height: medida[1]

    function girar(n) {
        if (cards.length < 2 || espera.running) return
        espera.start()
        entra.from = n > 0 ? 22 : -22
        pasar((actual + n + cards.length) % cards.length)
        entra.restart(); aparece.restart()
    }
    Timer { id: espera; interval: 260 }

    Loader {
        id: cargado
        property var card: pila.card
        sourceComponent: pila.card && pila.elegir ? pila.elegir(pila.card) : null
        transform: Translate { id: sube }
    }
    ParallelAnimation {
        id: llega
        NumberAnimation { target: cargado; property: "scale"; from: 1.16; to: 1; duration: 460; easing.type: Easing.OutBack; easing.overshoot: 2.2 }
        NumberAnimation { target: sube; property: "y"; from: -26; to: 0; duration: 420; easing.type: Easing.OutCubic }
        NumberAnimation { target: cargado; property: "opacity"; from: 0.25; to: 1; duration: 260 }
        NumberAnimation { target: onda; property: "abre"; from: 0; to: 1; duration: 560; easing.type: Easing.OutCubic }
    }
    SequentialAnimation {
        id: cede
        NumberAnimation { target: cargado; property: "scale"; to: 0.9; duration: 120; easing.type: Easing.OutCubic }
        NumberAnimation { target: cargado; property: "scale"; to: 1; duration: 380; easing.type: Easing.OutBack; easing.overshoot: 2.5 }
    }
    Rectangle {
        id: onda
        property real abre: 1
        anchors.fill: parent; anchors.margins: -16 * abre
        radius: 26 + 16 * abre
        color: "transparent"
        border.width: 3; border.color: Kirigami.Theme.highlightColor
        opacity: 1 - abre
        visible: abre < 1
    }
    // va encima de todo para enterarse aunque el widget tenga botones: no les quita el toque
    Item {
        anchors.fill: parent
        z: 5
        TapHandler { longPressThreshold: 0.55; onLongPressed: pila.mantenido() }
    }
    NumberAnimation { id: entra; target: sube; property: "y"; to: 0; duration: 320; easing.type: Easing.OutCubic }
    NumberAnimation { id: aparece; target: cargado; property: "opacity"; from: 0.2; to: 1; duration: 260 }

    // la rueda pasa de uno a otro; los clics siguen hasta el widget
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.NoButton
        visible: pila.pasable && pila.cards.length > 1
        property real junta: 0
        onWheel: (e) => {
            junta += e.angleDelta.y !== 0 ? e.angleDelta.y : e.angleDelta.x
            if (Math.abs(junta) >= 60) { pila.girar(junta > 0 ? -1 : 1); junta = 0 }
        }
    }
    // los puntos de la pila
    Rectangle {
        visible: pila.cards.length > 1
        anchors.right: parent.right; anchors.rightMargin: 4
        anchors.verticalCenter: parent.verticalCenter
        width: 11; height: puntos.height + 8; radius: 5.5
        color: Qt.alpha(Kirigami.Theme.backgroundColor, 0.55)
        Column {
            id: puntos
            anchors.centerIn: parent; spacing: 4
            Repeater {
                model: pila.cards.length
                Rectangle {
                    required property int index
                    width: 5; radius: 2.5
                    height: index === pila.actual ? 12 : 5
                    color: Qt.alpha(Kirigami.Theme.textColor, index === pila.actual ? 0.95 : 0.4)
                    Behavior on height { NumberAnimation { duration: 180 } }
                }
            }
        }
        MouseArea { anchors.fill: parent; anchors.margins: -7; enabled: pila.pasable; onClicked: pila.girar(1) }
    }
}
