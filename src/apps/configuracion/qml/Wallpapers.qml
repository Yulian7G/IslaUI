import QtCore
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Dialogs
import QtQuick.Effects
import Cristal
import CristalBackend

// Fondos instalados (paquetes de Plasma y /usr/share/backgrounds de Fedora).
Column {
    id: w
    spacing: 14
    property var list: Backend.wallpapers()
    property string cur: Backend.currentWallpaper()
    property bool lock: Sys.cfgRead(["cristalsettingsrc", "General", "lockToo"], true)

    property string animado: Sys.cfgRead(["cristalsettingsrc", "General", "marAnimado"], "")
    readonly property string datos: StandardPaths.writableLocation(StandardPaths.GenericDataLocation) + "/wallpapers/islaui-"

    // el mar en movimiento es un complemento de fondo: se pone en todos los escritorios
    function ponerMar(v) {
        animado = v
        cur = ""
        Backend.writeConfig("cristalsettingsrc", ["General"], "marAnimado", v)
        Backend.runAsync("busctl", ["--user", "call", "org.kde.plasmashell", "/PlasmaShell", "org.kde.PlasmaShell", "evaluateScript", "s",
            "for (const d of desktops()) { d.wallpaperPlugin = 'org.local.isla.mar'; d.currentConfigGroup = ['Wallpaper', 'org.local.isla.mar', 'General']; d.writeConfig('variante', '" + v + "'); }"])
        if (lock) Backend.writeConfig("kscreenlockerrc", ["Greeter", "LnF", "General"], "islaFondo", v)
    }

    function applyWp(p) {
        animado = ""
        Backend.writeConfig("cristalsettingsrc", ["General"], "marAnimado", "")
        cur = p
        Backend.runAsync("plasma-apply-wallpaperimage", [p])
        if (lock) {
            var img = p
            // para paquetes, la pantalla de bloqueo usa la imagen más grande
            Backend.setLockWallpaper(img)
            // elegiste un fondo: el bloqueo enseña ese en lugar del mar
            Backend.writeConfig("kscreenlockerrc", ["Greeter", "LnF", "General"], "islaFondo", "propio")
        }
    }

    readonly property var deIsla: list.filter(f => f.path.indexOf("/wallpapers/islaui-") >= 0)
    readonly property var otros: list.filter(f => f.path.indexOf("/wallpapers/islaui-") < 0)

    Label { text: "Animados"; color: Theme.text; font.weight: Font.Bold }
    Card {
        width: parent.width
        Row {
            padding: 14
            spacing: 14
            Repeater {
                model: [["oscuro", "Oscuro animado"], ["claro", "Claro animado"]]
                delegate: AbstractButton {
                    id: mar
                    required property var modelData
                    readonly property bool puesto: w.animado === modelData[0]
                    width: Math.floor((w.width - 58) / 3); height: Math.round(width * 0.625) + 22
                    hoverEnabled: true
                    onClicked: w.ponerMar(modelData[0])
                    Accessible.name: modelData[1]
                    contentItem: Column {
                        spacing: 4
                        Rectangle {
                            width: mar.width; height: Math.round(mar.width * 0.625); radius: 12
                            color: Theme.ctl
                            border.width: mar.puesto ? 3 : 1
                            border.color: mar.puesto ? Theme.accent : Theme.line
                            scale: mar.pressed ? 0.96 : mar.hovered ? 1.04 : 1
                            Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutBack } }
                            Image {
                                anchors.fill: parent; anchors.margins: 4
                                source: w.datos + mar.modelData[0] + "/contents/images/3840x2400.jpg"
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                                sourceSize: Qt.size(mar.width * 2, mar.width * 2)
                            }
                        }
                        Label { width: mar.width; text: mar.modelData[1]; color: Theme.sub; horizontalAlignment: Text.AlignHCenter }
                    }
                }
            }
        }
    }

    Label { text: "De IslaUI"; visible: w.deIsla.length > 0; color: Theme.text; font.weight: Font.Bold }
    Card {
        width: parent.width
        visible: w.deIsla.length > 0
        Flow {
            width: parent.width
            padding: 14
            spacing: 14
            Repeater {
                model: w.deIsla
                delegate: Miniatura { ancho: Math.floor((w.width - 58) / 3); alto: Math.round(ancho * 0.625); actual: w.cur; onElegido: p => w.applyWp(p) }
            }
        }
    }

    Label { text: "Otros fondos"; color: Theme.text; font.weight: Font.Bold }
    Card {
        width: parent.width
        Flow {
            width: parent.width
            padding: 14
            spacing: 12
            Repeater {
                model: w.otros
                delegate: Miniatura { actual: w.cur; onElegido: p => w.applyWp(p) }
            }
        }
    }

    component Miniatura: AbstractButton {
        id: mini
        required property var modelData
        required property int index
        property int ancho: 132
        property int alto: 76
        property string actual
        signal elegido(string ruta)
        width: ancho; height: alto + 22
        hoverEnabled: true
        onClicked: elegido(modelData.path)
        ToolTip.visible: hovered
        ToolTip.text: modelData.name
        ToolTip.delay: 600
        readonly property bool on: actual === modelData.path || actual.indexOf(modelData.path + "/") === 0
        // entran una tras otra, creciendo
        opacity: 0; scale: 0.85
        SequentialAnimation {
            running: true
            PauseAnimation { duration: Math.min(mini.index, 14) * 35 }
            ParallelAnimation {
                NumberAnimation { target: mini; property: "opacity"; to: 1; duration: 220 }
                NumberAnimation { target: mini; property: "scale"; to: 1; duration: 380; easing.type: Easing.OutBack }
            }
        }
        contentItem: Column {
            spacing: 4
            Rectangle {
                width: mini.ancho; height: mini.alto; radius: 12
                color: Theme.ctl
                border.width: mini.on ? 3 : 1
                border.color: mini.on ? Theme.accent : Theme.line
                scale: mini.pressed ? 0.96 : mini.hovered ? 1.04 : 1
                Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutBack } }
                // la foto se recorta con sus propias esquinas redondas (un Rectangle con radio no la recorta)
                Image {
                    id: foto
                    anchors.fill: parent; anchors.margins: 3
                    visible: false
                    source: "file://" + mini.modelData.thumb
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    sourceSize: Qt.size(mini.ancho * 2, mini.alto * 2)
                }
                Item {
                    id: molde
                    anchors.fill: foto
                    layer.enabled: true
                    visible: false
                    Rectangle { anchors.fill: parent; radius: 9 }
                }
                MultiEffect {
                    anchors.fill: foto
                    source: foto
                    maskEnabled: true
                    maskSource: molde
                    maskThresholdMin: 0.5
                    maskSpreadAtMin: 1.0
                }
            }
            Label {
                width: mini.ancho; text: mini.modelData.name.replace("IslaUI · ", ""); color: Theme.sub
                horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
                font.pointSize: Qt.application.font.pointSize * 0.85
            }
        }
    }

    Card {
        width: parent.width
        TextRow {
            width: parent.width; first: true
            label: "Usar también en la pantalla de bloqueo"
            GSwitch {
                checked: w.lock
                onToggled: { w.lock = checked; Backend.writeConfig("cristalsettingsrc", ["General"], "lockToo", checked) }
            }
        }
        TextRow {
            width: parent.width
            label: "Imagen propia"
            sub: "PNG, JPG, WebP, JPEG XL o AVIF"
            GButton { text: "Elegir imagen…"; onClicked: picker.open() }
        }
    }

    FileDialog {
        id: picker
        title: "Elegir fondo de pantalla"
        nameFilters: ["Imágenes (*.png *.jpg *.jpeg *.webp *.jxl *.avif)"]
        onAccepted: w.applyWp(decodeURIComponent(String(selectedFile).replace("file://", "")))
    }
}
