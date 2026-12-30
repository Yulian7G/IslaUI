// Captura de pantalla al estilo de iOS y macOS Tahoe: clic de obturador, destello, la imagen se despega
// con un halo, vuela en arco hasta la esquina, la cruza un brillo y queda flotando. Se puede arrastrar a otra app, deslizar a la derecha para quitarla o usar sus botones.
import QtQuick
import "turno.js" as Turno
import QtQuick.Window
import QtQuick.Effects
import org.kde.layershell as LayerShell
import org.kde.plasma.plasma5support as P5Support

Item {
    id: root_
    property var host: null
    property url shot: ""
    property int n: 0
    property real tw: 240
    property real th: 150
    readonly property int edge: 22

    function q(t) { return "'" + String(t).replace(/'/g, "'\\''") + "'" }
    function run(c) { exec.connectSource(c + " # " + Turno.s("shotthumb:19")) }
    function path() { return decodeURIComponent(String(shot).replace("file://", "")) }
    property bool landed: false
    property bool flashed: false             // terminó el destello
    function show_(url) {
        life.stop(); leave.stop(); flight.stop(); lift.stop(); give.stop(); shine.stop()
        thumb.visible = false
        landed = false
        flashed = false
        making++
        shot = ""
        pending = url
        // el clic y el destello salen al instante, mientras Spectacle termina de escribir el archivo
        if (host) host.sound("captura")
        pic.visible = false
        fly.visible = true
        flight.restart()
        run("sh -c 'a=-1; for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15; do b=$(stat -c%s \"$1\" 2>/dev/null || echo 0); [ \"$b\" = \"$a\" ] && [ \"$b\" -gt 0 ] && break; a=$b; sleep 0.03; done' isla-listo " + q(decodeURIComponent(String(url).replace("file://", ""))))
    }
    property url pending: ""
    function appear() {
        if (thumb.visible || !landed) return
        if (still.status !== Image.Ready && !give.expired) return
        give.stop()
        card.x = 0; card.opacity = 1
        thumb.visible = true
        fly.visible = false
        pop.restart()
        shine.restart()
        life.restart()
    }
    function fit() {
        var ratio = still.implicitWidth > 0 ? still.implicitHeight / still.implicitWidth : Screen.height / Screen.width
        tw = 240; th = tw * ratio
        if (th > 180) { th = 180; tw = th / ratio }
        if (th < 90) th = 90
    }
    // con el destello apagado y la imagen cargada, arranca el vuelo
    function launch() {
        if (!fly.visible || !flashed || landed || lift.running || big.status !== Image.Ready) return
        var rw = big.implicitWidth, rh = big.implicitHeight
        var k = Math.min(fly.width / rw, fly.height / rh)
        if (rw < 1280) k = Math.min(k, 1 / Screen.devicePixelRatio)    // un recorte conserva su tamaño
        // una captura de toda la pantalla ocupa la pantalla; un recorte sale del centro a su tamaño
        pic.width = Math.max(1, rw * k); pic.height = Math.max(1, rh * k)
        pic.x = (fly.width - pic.width) / 2; pic.y = (fly.height - pic.height) / 2
        pic.scale = 1; pic.rotation = 0
        fit()
        // la foto se arma a un tamaño moderado y luego se amplía
        var bw = Math.min(900, pic.width), bh = bw * pic.height / pic.width
        maker.width = bw + maker.pad * 2; maker.height = bh + maker.pad * 2
        pic.growW = maker.width / bw; pic.growH = maker.height / bh
        var turn = ++making
        var ok = maker.grabToImage(function (r) {
            if (turn !== root_.making || !fly.visible || root_.landed) return
            root_.grab = r              // se conserva mientras se muestra
            photo.source = r.url
            pic.visible = true
            lift.restart()
        }, Qt.size(Math.min(1280, Math.round(maker.width * 1.4)), Math.round(Math.min(1280, maker.width * 1.4) * maker.height / maker.width)))
        if (!ok) { landed = true; appear() }
    }
    property int making: 0
    property var grab: null
    function dismiss(toRight) { life.stop(); leave.right = toRight; leave.restart() }

    P5Support.DataSource {
        id: exec
        engine: "executable"
        onNewData: (source, data) => {
            disconnectSource(source)
            if (source.indexOf("isla-listo") >= 0) { root_.shot = root_.pending; give.expired = false; give.restart() }
        }
    }
    Timer {
        id: give; property bool expired: false; interval: 2500
        onTriggered: { expired = true; if (!lift.running) { root_.landed = true; root_.appear() } }
    }
    Timer { id: life; interval: 6500; onTriggered: if (hover.hovered) restart(); else root_.dismiss(true) }

    // ---------- el destello y el encogimiento ----------
    Window {
        id: fly
        transientParent: null
        visible: false
        color: "transparent"
        flags: Qt.FramelessWindowHint | Qt.WindowTransparentForInput
        width: Screen.width
        height: Screen.height
        LayerShell.Window.scope: "isla-captura"
        LayerShell.Window.layer: LayerShell.Window.LayerOverlay
        LayerShell.Window.anchors: LayerShell.Window.AnchorTop | LayerShell.Window.AnchorBottom | LayerShell.Window.AnchorLeft | LayerShell.Window.AnchorRight
        LayerShell.Window.exclusionZone: -1
        LayerShell.Window.keyboardInteractivity: LayerShell.Window.KeyboardInteractivityNone
        Component.onCompleted: if (root_.host && root_.host.pinScreen) root_.host.pinScreen(fly)

        Rectangle { id: dim; anchors.fill: parent; color: "black"; opacity: 0 }
        // La tarjeta (esquinas y halo) se dibuja UNA vez fuera de pantalla y se guarda como foto. Durante
        // el vuelo solo se mueve esa foto: rehacer las capas en cada fotograma frenaba todo el escritorio
        Item {
            id: maker
            property real pad: 24
            x: fly.width + 40
            Image {
                id: big
                x: maker.pad; y: maker.pad
                width: maker.width - maker.pad * 2; height: maker.height - maker.pad * 2
                source: fly.visible ? root_.shot : ""
                asynchronous: true
                sourceSize.width: 1280
                fillMode: Image.PreserveAspectCrop
                visible: false
                layer.enabled: true
                onStatusChanged: root_.launch()
            }
            Rectangle { id: bigMask; anchors.fill: big; radius: 18; visible: false; layer.enabled: true }
            Repeater {
                model: 6
                Rectangle {
                    required property int index
                    readonly property real g: index * 3 + 2
                    anchors.fill: big; anchors.margins: -g
                    radius: 18 + g
                    color: "transparent"
                    border.width: 3.5
                    border.color: index < 2 ? "#5ee7ff" : "#2f5bff"
                    opacity: 0.55 - index * 0.08
                }
            }
            MultiEffect {
                anchors.fill: big
                source: big
                maskEnabled: true
                maskSource: bigMask
                maskThresholdMin: 0.5
                maskSpreadAtMin: 1.0
            }
            Rectangle { anchors.fill: big; radius: 18; color: "transparent"; border.color: "white"; border.width: 2.5 }
        }
        Item {
            id: pic
            property real growW: 1           // la foto incluye el margen del halo
            property real growH: 1
            transformOrigin: Item.Center
            visible: false
            Image { id: photo; anchors.centerIn: parent; width: parent.width * pic.growW; height: parent.height * pic.growH; smooth: true }
        }
        Rectangle { id: flash; anchors.fill: parent; color: "white"; opacity: 0 }
        SequentialAnimation {
            id: flight
            NumberAnimation { target: flash; property: "opacity"; from: 0; to: 0.85; duration: 40 }
            NumberAnimation { target: flash; property: "opacity"; to: 0; duration: 130; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.32, 0.72, 0, 1, 1, 1] }
            ScriptAction { script: { root_.flashed = true; root_.launch() } }
        }
        SequentialAnimation {
            id: lift
            // 1) se despega de la pantalla
            ParallelAnimation {
                NumberAnimation { target: pic; property: "scale"; from: 1; to: 0.86; duration: 230; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.04, 0, 0.08, 0.137, 0.12, 0.274, 0.173, 0.456, 0.227, 0.639, 0.28, 0.759, 0.347, 0.909, 0.413, 0.974, 0.48, 1.002, 0.56, 1.037, 0.64, 1.026, 0.72, 1.019, 0.813, 1.012, 0.907, 1, 1, 1] }
                NumberAnimation { target: dim; property: "opacity"; from: 0; to: 0.28; duration: 190 }
            }
            PauseAnimation { duration: 60 }
            // 2) vuela en arco a la esquina
            ParallelAnimation {
                NumberAnimation { target: dim; property: "opacity"; to: 0; duration: 330 }
                NumberAnimation { target: pic; property: "x"; to: fly.width - root_.edge - root_.tw / 2 - pic.width / 2; duration: 430; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.04, 0, 0.08, 0.137, 0.12, 0.274, 0.173, 0.456, 0.227, 0.639, 0.28, 0.759, 0.347, 0.909, 0.413, 0.974, 0.48, 1.002, 0.56, 1.037, 0.64, 1.026, 0.72, 1.019, 0.813, 1.012, 0.907, 1, 1, 1] }
                NumberAnimation { target: pic; property: "y"; to: fly.height - root_.edge - root_.th / 2 - pic.height / 2; duration: 430; easing.type: Easing.InBack; easing.overshoot: 1.1 }
                NumberAnimation { target: pic; property: "scale"; to: root_.tw / pic.width; duration: 430; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.04, 0, 0.08, 0.137, 0.12, 0.274, 0.173, 0.456, 0.227, 0.639, 0.28, 0.759, 0.347, 0.909, 0.413, 0.974, 0.48, 1.002, 0.56, 1.037, 0.64, 1.026, 0.72, 1.019, 0.813, 1.012, 0.907, 1, 1, 1] }
                SequentialAnimation {
                    NumberAnimation { target: pic; property: "rotation"; to: 4; duration: 215; easing.type: Easing.OutSine }
                    NumberAnimation { target: pic; property: "rotation"; to: 0; duration: 215; easing.type: Easing.InSine }
                }
            }
            ScriptAction { script: { root_.landed = true; root_.appear() } }
        }
    }

    // ---------- la miniatura flotante ----------
    Window {
        id: thumb
        transientParent: null
        visible: false
        color: "transparent"
        flags: Qt.FramelessWindowHint
        width: root_.tw + root_.edge * 2
        height: root_.th + root_.edge * 2
        LayerShell.Window.scope: "isla-miniatura"
        LayerShell.Window.layer: LayerShell.Window.LayerOverlay
        LayerShell.Window.anchors: LayerShell.Window.AnchorBottom | LayerShell.Window.AnchorRight
        LayerShell.Window.exclusionZone: -1
        LayerShell.Window.keyboardInteractivity: LayerShell.Window.KeyboardInteractivityNone
        Component.onCompleted: if (root_.host && root_.host.pinScreen) root_.host.pinScreen(thumb)
        Connections {
            target: root_.host
            function onTargetScreenChanged() { if (root_.host && root_.host.pinScreen) root_.host.pinScreen(thumb) }
        }
        Connections {
            target: Qt.application
            function onScreensChanged() { Qt.callLater(function () { if (root_.host && root_.host.pinScreen) root_.host.pinScreen(thumb) }) }
        }

        Item {
            id: card
            width: thumb.width; height: thumb.height
            HoverHandler { id: hover }
            Repeater {                              // sombra suave
                model: 5
                Rectangle {
                    required property int index
                    x: body.x - 4 - index * 3; y: body.y + index * -1.5
                    width: body.width + 8 + index * 6; height: body.height + 8 + index * 4.5
                    radius: 14 + index * 3; color: "#12000000"
                }
            }
            Item {
                id: body
                x: root_.edge; y: root_.edge; width: root_.tw; height: root_.th
                scale: area.pressed && !area.swiping ? 0.97 : (hover.hovered ? 1.03 : 1)
                Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.04, 0, 0.08, 0.222, 0.12, 0.422, 0.173, 0.688, 0.227, 0.909, 0.28, 1.006, 0.347, 1.128, 0.413, 1.1, 0.48, 1.07, 0.56, 1.034, 0.64, 1, 0.72, 0.993, 0.813, 0.986, 0.907, 1, 1, 1] } }
                Rectangle { anchors.fill: parent; radius: 12; color: "#1c1c22" }
                Image {
                    id: still
                    anchors.fill: parent
                    source: root_.shot
                    sourceSize.width: 1280
                    fillMode: Image.PreserveAspectCrop
                    clip: true
                    asynchronous: true
                    onStatusChanged: if (status === Image.Ready) { root_.fit(); root_.appear() }
                }
                Text { anchors.centerIn: parent; visible: still.status !== Image.Ready; text: "Captura guardada"; color: "white"; font.pixelSize: 13 }
                Item {
                    anchors.fill: parent; clip: true
                    Rectangle {
                        id: glint
                        property real p: 0
                        width: parent.width * 0.42; height: parent.height * 2.4
                        y: -parent.height * 0.7
                        x: -width * 1.6 + p * (parent.width + width * 2.6)
                        rotation: 18
                        visible: p > 0 && p < 1
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0; color: "#00ffffff" }
                            GradientStop { position: 0.5; color: "#73ffffff" }
                            GradientStop { position: 1; color: "#00ffffff" }
                        }
                        SequentialAnimation {
                            id: shine
                            PropertyAction { target: glint; property: "p"; value: 0 }
                            PauseAnimation { duration: 140 }
                            NumberAnimation { target: glint; property: "p"; from: 0; to: 1; duration: 620; easing.type: Easing.InOutSine }
                        }
                    }
                }
                Rectangle { anchors.fill: parent; anchors.margins: -3; color: "transparent"; radius: 12; border.width: 3; border.color: "white" }

                Item {
                    id: ghost
                    width: parent.width; height: parent.height
                    Drag.dragType: Drag.Automatic
                    Drag.mimeData: ({ "text/uri-list": String(root_.shot) })
                    Drag.supportedActions: Qt.CopyAction
                    Drag.onDragFinished: root_.dismiss(false)
                }
                MouseArea {
                    id: area
                    anchors.fill: parent
                    preventStealing: true
                    property real sx: 0
                    property real sy: 0
                    property bool swiping: false
                    property bool moved: false
                    cursorShape: Qt.OpenHandCursor
                    onPressed: (m) => {
                        var p = mapToItem(thumb.contentItem, m.x, m.y); sx = p.x; sy = p.y
                        swiping = false; moved = false; life.stop()
                        body.grabToImage(function (r) { ghost.Drag.imageSource = r.url })
                    }
                    onPositionChanged: (m) => {
                        var p = mapToItem(thumb.contentItem, m.x, m.y), dx = p.x - sx, dy = p.y - sy
                        if (!moved && Math.abs(dx) + Math.abs(dy) > 14) {
                            moved = true
                            swiping = dx > 0 && dx > Math.abs(dy) * 1.4
                            if (!swiping) ghost.Drag.active = true
                        }
                        if (swiping) card.x = Math.max(0, dx)
                    }
                    onReleased: {
                        if (swiping) {
                            if (card.x > 60) root_.dismiss(true)
                            else { back.restart(); life.restart() }
                        } else if (!moved) {
                            if (root_.host) root_.host.editImage(String(root_.shot)); root_.dismiss(false)
                        }
                        swiping = false
                    }
                }

                // botones: aparecen al pasar el ratón
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom
                    anchors.bottomMargin: hover.hovered ? 8 : -4
                    Behavior on anchors.bottomMargin { NumberAnimation { duration: 260; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.04, 0, 0.08, 0.137, 0.12, 0.274, 0.173, 0.456, 0.227, 0.639, 0.28, 0.759, 0.347, 0.909, 0.413, 0.974, 0.48, 1.002, 0.56, 1.037, 0.64, 1.026, 0.72, 1.019, 0.813, 1.012, 0.907, 1, 1, 1] } }
                    opacity: hover.hovered ? 1 : 0
                    visible: opacity > 0.01
                    Behavior on opacity { NumberAnimation { duration: 180 } }
                    spacing: 4
                    Repeater {
                        model: [["Editar", "edit"], ["IslaDrop", "send"], ["Borrar", "trash"]]
                        delegate: Rectangle {
                            required property var modelData
                            width: label.implicitWidth + 16; height: 26; radius: 13
                            color: ma.containsMouse ? "#f2000000" : "#c0101014"
                            border.width: 1; border.color: "#40ffffff"
                            Text { id: label; anchors.centerIn: parent; text: parent.modelData[0]; color: parent.modelData[1] === "trash" ? "#ff6961" : "white"; font.pixelSize: 11; font.weight: Font.DemiBold }
                            MouseArea {
                                id: ma; anchors.fill: parent; hoverEnabled: true
                                onClicked: {
                                    var a = parent.modelData[1]
                                    if (a === "edit") { if (root_.host) root_.host.editImage(String(root_.shot)) }
                                    else if (a === "trash") root_.run("gio trash " + root_.q(root_.path()))
                                    else if (root_.host) root_.host.sendToPhone([String(root_.shot)])
                                    root_.dismiss(false)
                                }
                            }
                        }
                    }
                }
                Rectangle {
                    x: -9; y: -9; width: 24; height: 24; radius: 12; color: "#f2f2f4"
                    opacity: hover.hovered ? 1 : 0
                    visible: opacity > 0.01
                    Behavior on opacity { NumberAnimation { duration: 180 } }
                    Text { anchors.centerIn: parent; text: "\u2715"; color: "#1c1c1e"; font.pixelSize: 11; font.bold: true }
                    MouseArea { anchors.fill: parent; onClicked: root_.dismiss(false) }
                }
            }
        }
        ParallelAnimation {
            id: pop
            SequentialAnimation {
                NumberAnimation { target: card; property: "y"; to: 7; duration: 90; easing.type: Easing.OutSine }
                NumberAnimation { target: card; property: "y"; to: 0; duration: 340; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.04, 0, 0.08, 0.222, 0.12, 0.422, 0.173, 0.688, 0.227, 0.909, 0.28, 1.006, 0.347, 1.128, 0.413, 1.1, 0.48, 1.07, 0.56, 1.034, 0.64, 1, 0.72, 0.993, 0.813, 0.986, 0.907, 1, 1, 1] }
            }
            PropertyAction { target: card; property: "opacity"; value: 1 }
        }
        NumberAnimation { id: back; target: card; property: "x"; to: 0; duration: 320; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.04, 0, 0.08, 0.137, 0.12, 0.274, 0.173, 0.456, 0.227, 0.639, 0.28, 0.759, 0.347, 0.909, 0.413, 0.974, 0.48, 1.002, 0.56, 1.037, 0.64, 1.026, 0.72, 1.019, 0.813, 1.012, 0.907, 1, 1, 1] }
        SequentialAnimation {
            id: leave
            property bool right: true
            ParallelAnimation {
                NumberAnimation { target: card; property: "x"; to: leave.right ? thumb.width : 0; duration: 300; easing.type: Easing.InCubic }
                NumberAnimation { target: card; property: "opacity"; to: 0; duration: 300 }
            }
            ScriptAction { script: thumb.visible = false }
        }
    }
}
