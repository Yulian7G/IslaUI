// El paisaje de IslaUI detrás del instalador: cielo, luna, estrellas y el mar moviéndose
import QtQuick
import QtQuick.Shapes

Item {
    id: f
    property real calma: 0          // 0: portada, 1: pasos con texto (el paisaje se atenúa)
    Behavior on calma { NumberAnimation { duration: 500; easing.type: Easing.InOutCubic } }

    Rectangle {
        anchors.fill: parent; radius: 28
        gradient: Gradient {
            GradientStop { position: 0.00; color: "#f00b0a1f" }
            GradientStop { position: 0.38; color: "#f0231a5e" }
            GradientStop { position: 0.68; color: "#f06d2f8f" }
            GradientStop { position: 0.76; color: "#f0b44aa6" }
            GradientStop { position: 0.77; color: "#f02a2266" }
            GradientStop { position: 1.00; color: "#f00c0b24" }
        }
    }
    // estrellas que titilan
    Repeater {
        model: 34
        Rectangle {
            id: estrella
            required property int index
            x: 20 + (index * 263) % (f.width - 40); y: 16 + (index * 97) % 250
            width: 1.5 + index % 3; height: width; radius: width / 2; color: "white"
            opacity: 0.25
            SequentialAnimation on opacity {
                loops: Animation.Infinite
                PauseAnimation { duration: (estrella.index * 370) % 2600 }
                NumberAnimation { to: 0.9; duration: 900; easing.type: Easing.InOutSine }
                NumberAnimation { to: 0.15; duration: 1300; easing.type: Easing.InOutSine }
            }
        }
    }
    // luna con halo
    Item {
        x: f.width - 170; y: 58
        Repeater {
            model: 3
            Rectangle {
                required property int index
                anchors.centerIn: parent; width: 74 + index * 38; height: width; radius: width / 2
                color: "white"; opacity: 0.07 - index * 0.018
            }
        }
        Rectangle {
            anchors.centerIn: parent; width: 44; height: 44; radius: 22
            gradient: Gradient { GradientStop { position: 0; color: "#ffffff" } GradientStop { position: 1; color: "#c9c4f4" } }
        }
    }
    // olas: cada una es un trazo fijo que solo se desliza, así casi no cuesta
    component Ola: Shape {
        id: ola
        property real alto: 9
        property real paso: 210
        property int tarda: 7000
        property color tono
        property color brillo
        preferredRendererType: Shape.CurveRenderer
        width: f.width + paso * 2; height: f.height - y
        function trazo() {
            var d = "M 0 " + alto
            for (var x = 0; x < width; x += paso)
                d += " C " + (x + paso * 0.25) + " " + (-alto * 0.35) + " " + (x + paso * 0.25) + " " + (-alto * 0.35) + " " + (x + paso * 0.5) + " " + alto
                   + " C " + (x + paso * 0.75) + " " + (alto * 2.35) + " " + (x + paso * 0.75) + " " + (alto * 2.35) + " " + (x + paso) + " " + alto
            return d
        }
        ShapePath {
            fillColor: ola.tono; strokeColor: "transparent"
            PathSvg { path: ola.trazo() + " L " + ola.width + " " + (ola.height - 28) + " L 0 " + (ola.height - 28) + " Z" }
        }
        ShapePath {                 // el brillo, solo en la cresta
            fillColor: "transparent"; strokeColor: ola.brillo; strokeWidth: 1.4
            PathSvg { path: ola.trazo() }
        }
        NumberAnimation on x { from: -ola.paso; to: 0; duration: ola.tarda; loops: Animation.Infinite }
    }
    Item {
        anchors.fill: parent; anchors.leftMargin: 1; anchors.rightMargin: 1; clip: true
        Ola { y: 502; paso: 180; tarda: 9000; alto: 7; tono: "#553a2f8a"; brillo: "#66b9a8ff" }
        Ola { y: 534; paso: 250; tarda: 7600; alto: 10; tono: "#77241d66"; brillo: "#55a58cf0" }
        Ola { y: 574; paso: 320; tarda: 6400; alto: 12; tono: "#aa15123f"; brillo: "#448f78dd" }
    }
    Rectangle { anchors.fill: parent; radius: 28; color: "#0a0918"; opacity: 0.55 * f.calma }
    Rectangle { anchors.fill: parent; radius: 28; color: "transparent"; border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.22) }
}
