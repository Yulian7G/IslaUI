import QtCore
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Dialogs
import Cristal
import CristalBackend

// Qué se ve detrás del reloj en la pantalla de bloqueo de IslaUI.
Column {
    id: w
    spacing: 14
    readonly property var grupo: ["Greeter", "LnF", "General"]
    property string modo: Sys.cfgRead(["kscreenlockerrc", "Greeter", "LnF", "General", "islaFondo"], "oscuro")
    readonly property string imagenes: StandardPaths.writableLocation(StandardPaths.GenericDataLocation) + "/islaui/arranque/images/"

    function elegir(v) {
        modo = v
        Backend.writeConfig("kscreenlockerrc", grupo, "islaFondo", v)
    }

    Label { text: "Fondo"; color: Theme.text; font.weight: Font.Bold }
    Card {
        width: parent.width
        Row {
            padding: 14
            spacing: 14
            Repeater {
                model: [["oscuro", "Mar oscuro", "mar-oscuro.jpg"], ["claro", "Mar claro", "mar-claro.jpg"], ["propio", "Mi fondo", ""]]
                delegate: AbstractButton {
                    id: op
                    required property var modelData
                    readonly property bool puesta: w.modo === modelData[0]
                    width: Math.floor((w.width - 56) / 3); height: Math.round(width * 0.625) + 24
                    hoverEnabled: true
                    onClicked: w.elegir(modelData[0])
                    Accessible.name: modelData[1]
                    contentItem: Column {
                        spacing: 4
                        Rectangle {
                            width: op.width; height: Math.round(op.width * 0.625); radius: 12
                            color: Theme.ctl
                            border.width: op.puesta ? 3 : 1
                            border.color: op.puesta ? Theme.accent : Theme.line
                            scale: op.pressed ? 0.96 : op.hovered ? 1.03 : 1
                            Behavior on scale { NumberAnimation { duration: 160 } }
                            Image {
                                anchors.fill: parent; anchors.margins: 4
                                visible: op.modelData[2] !== ""
                                source: op.modelData[2] !== "" ? w.imagenes + op.modelData[2] : ""
                                fillMode: Image.PreserveAspectCrop
                            }
                            Label {
                                anchors.centerIn: parent; width: parent.width - 20
                                visible: op.modelData[2] === ""
                                text: "La imagen que elijas"; color: Theme.sub
                                horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap
                            }
                        }
                        Label { width: op.width; text: op.modelData[1]; color: op.puesta ? Theme.text : Theme.sub; horizontalAlignment: Text.AlignHCenter }
                    }
                }
            }
        }
        TextRow {
            width: parent.width
            label: "Imagen propia"
            sub: "Los mares animados vienen con el bloqueo de IslaUI"
            GButton { text: "Elegir imagen…"; onClicked: picker.open() }
        }
    }

    FileDialog {
        id: picker
        title: "Elegir fondo del bloqueo"
        nameFilters: ["Imágenes (*.png *.jpg *.jpeg *.webp *.jxl *.avif)"]
        onAccepted: {
            Backend.setLockWallpaper(decodeURIComponent(String(selectedFile).replace("file://", "")))
            w.elegir("propio")
        }
    }
}
