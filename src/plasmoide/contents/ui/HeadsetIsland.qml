// Cápsula de audífonos / headsets al estilo puro de IslaUI:
// la píldora superior no desaparece; de su borde inferior brota una gota de cristal líquido
// con Frost real de KWin, cuello líquido (DropNeck) y animación 3D de salida del estuche sin giro posterior.
import QtQuick
import QtQuick.Shapes
import org.kde.kirigami as Kirigami

Item {
    id: hi
    property var host: null
    property bool open: false
    property bool rapido: false
    property bool frostOk: false
    property string deviceKind: "earbuds"    // "earbuds" | "headset" | "phone" | "laptop"
    property string eventKind: "connected"   // "connected" (salen) | "disconnected" (regresan al estuche)
    property string deviceName: "AirPods Pro"
    property int battery: 88                 // 0..100, o -1 si es por cable / USB sin batería
    property string via: "Bluetooth"
    property int txtRender: Text.QtRendering

    property real lead: 20                   // distancia desde el borde de la píldora hasta la tarjeta
    readonly property real cardW: 372
    readonly property real cardH: 96
    readonly property real dropStartD: 34

    signal closeRequested()

    width: 384
    height: Math.ceil(lead + cardH + 22)
    visible: open || drop > 0.01

    readonly property bool hovered: cardHover.hovered && cardHover.point.position.y >= lead - 6
    readonly property bool live: drop > 0.08 && open

    // ---- Misma gota líquida que las notificaciones y el OSD de IslaUI ----
    property real drop: 0
    NumberAnimation { id: dropAnim; target: hi; property: "drop" }

    function runDrop() {
        dropAnim.stop()
        if (rapido) {
            dropAnim.from = drop
            dropAnim.to = open ? 1 : 0
            dropAnim.duration = open ? 200 : 160
            dropAnim.easing.type = open ? Easing.OutCubic : Easing.InCubic
            dropAnim.start()
            return
        }
        dropAnim.from = drop
        dropAnim.to = open ? 1 : 0
        dropAnim.duration = Math.max(1, Math.abs(dropAnim.to - drop) * (open ? 640 : 460))
        dropAnim.easing.type = Easing.Linear
        dropAnim.start()
    }
    onOpenChanged: {
        runDrop()
        if (open) triggerIntro()
    }

    function phase(a, b) { var t = Math.max(0, Math.min(1, (drop - a) / (b - a))); return t * t * (3 - 2 * t) }
    function spring(a, b) { var x = Math.max(0, Math.min(1, (drop - a) / (b - a))) - 1; return 1 + 2.1 * x * x * x + 1.1 * x * x }
    function clamp(x) { return Math.max(0, Math.min(1, x)) }

    readonly property real dropD: dropStartD * (0.55 + 0.45 * phase(0.0, 0.16))
    readonly property real travel: rapido ? (open ? 1 : drop) : phase(0.08, 0.56)
    readonly property real grow: rapido ? (open ? drop : 1) : spring(0.38, 1.0)
    readonly property real dropY: -dropD * 0.42 + (lead + cardH / 2 + dropD * 0.42) * travel

    readonly property bool isDisconnect: eventKind === "disconnected"
    readonly property color ringColor: isDisconnect ? "#ff453a"
                                     : (battery < 0 ? "#30d158"
                                     : (battery <= 10 ? "#ff453a" : (battery <= 20 ? "#ff9f0a" : "#30d158")))
    readonly property string statusWord: isDisconnect
                                       ? (deviceKind === "earbuds" ? "Desconectados" : "Desconectado")
                                       : (deviceKind === "earbuds" ? "Conectados" : "Conectado")

    // ---- Animación de salida del estuche + reposo vivo sutil (sin giro 360° sobre su eje) ----
    property real introP: 0
    property bool introDone: false
    property real stageBounce: 1.0
    property real liveClock: 0
    property real idleClock: 0
    property real hoverTiltTarget: hi.hovered ? ((cardHover.point.position.x / Math.max(1, width)) - 0.5) * 9.0 : 0
    property real hoverTilt: hoverTiltTarget
    Behavior on hoverTilt { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

    property real ringVal: 0
    property real checkScale: 0
    property real discScale: 0

    // Reloj en cascada idéntico al de main.qml
    Cascade { id: hc; on: hi.live }

    function triggerIntro() {
        introDone = false
        idleClock = 0
        introSeq.stop()
        disconnectSeq.stop()
        if (isDisconnect) {
            introP = 1.0
            stageBounce = 1.04
            ringVal = 0
            checkScale = 0
            discScale = 0
            disconnectSeq.restart()
        } else {
            introP = 0.0
            stageBounce = 0.88
            discScale = 0
            introSeq.restart()
        }
    }

    SequentialAnimation {
        id: disconnectSeq
        PauseAnimation { duration: hi.rapido ? 80 : 240 }
        ParallelAnimation {
            SequentialAnimation {
                NumberAnimation {
                    target: hi; property: "introP"
                    from: 1; to: 0
                    duration: hi.rapido ? 620 : (hi.deviceKind === "phone" ? 1120 : (hi.deviceKind === "laptop" ? 1280 : 1450))
                    easing.type: Easing.InOutQuad
                }
                PropertyAction { target: hi; property: "introDone"; value: true }
            }
            NumberAnimation {
                target: hi; property: "stageBounce"
                from: 1.04; to: 1.0
                duration: hi.rapido ? 220 : 460
                easing.type: Easing.BezierSpline
                easing.bezierCurve: [0.04, 0, 0.08, 0.222, 0.12, 0.422, 0.173, 0.688, 0.227, 0.909, 0.28, 1.006, 0.347, 1.128, 0.413, 1.1, 0.48, 1.07, 0.56, 1.034, 0.64, 1, 0.72, 0.993, 0.813, 0.986, 0.907, 1, 1, 1]
            }
            NumberAnimation {
                target: hi; property: "ringVal"
                from: 0.75; to: 0.0
                duration: hi.rapido ? 320 : 680
                easing.type: Easing.OutCubic
            }
            SequentialAnimation {
                PropertyAction { target: hi; property: "discScale"; value: 0 }
                PauseAnimation { duration: 120 }
                NumberAnimation {
                    target: hi; property: "discScale"
                    from: 0; to: 1; duration: 380
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: [0.04, 0, 0.08, 0.222, 0.12, 0.422, 0.173, 0.688, 0.227, 0.909, 0.28, 1.006, 0.347, 1.128, 0.413, 1.1, 0.48, 1.07, 0.56, 1.034, 0.64, 1, 0.72, 0.993, 0.813, 0.986, 0.907, 1, 1, 1]
                }
            }
        }
    }

    SequentialAnimation {
        id: introSeq
        // Esperar a que la gota aterrice y Cascade revele el objeto cerrado / pantalla apagada antes de abrir
        PauseAnimation { duration: hi.rapido ? 90 : 340 }
        ParallelAnimation {
            // 144 cuadros suaves con curvas spring de estuche -> apertura -> pitch/despliegue -> salida -> reposo
            SequentialAnimation {
                NumberAnimation {
                    target: hi; property: "introP"
                    from: 0; to: 1
                    duration: hi.rapido ? 760 : (hi.deviceKind === "phone" ? 1320 : (hi.deviceKind === "laptop" ? 1560 : (hi.deviceKind === "earbuds" ? 1850 : 1780)))
                    easing.type: Easing.Linear
                }
                PropertyAction { target: hi; property: "introDone"; value: true }
            }
            // Rebote elástico firma de IslaUI al aparecer el escenario 3D
            NumberAnimation {
                target: hi; property: "stageBounce"
                from: 0.88; to: 1.0
                duration: hi.rapido ? 240 : 500
                easing.type: Easing.BezierSpline
                easing.bezierCurve: [0.04, 0, 0.08, 0.222, 0.12, 0.422, 0.173, 0.688, 0.227, 0.909, 0.28, 1.006, 0.347, 1.128, 0.413, 1.1, 0.48, 1.07, 0.56, 1.034, 0.64, 1, 0.72, 0.993, 0.813, 0.986, 0.907, 1, 1, 1]
            }
            // Llenado elástico del anillo de batería
            SequentialAnimation {
                PropertyAction { target: hi; property: "ringVal"; value: 0 }
                PauseAnimation { duration: 150 }
                NumberAnimation {
                    target: hi; property: "ringVal"
                    from: 0
                    to: hi.battery >= 0 ? Math.max(0.05, Math.min(1, hi.battery / 100)) : 1.0
                    duration: 740
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: [0.04, 0, 0.08, 0.137, 0.12, 0.274, 0.173, 0.456, 0.227, 0.639, 0.28, 0.759, 0.347, 0.909, 0.413, 0.974, 0.48, 1.002, 0.56, 1.037, 0.64, 1.026, 0.72, 1.019, 0.813, 1.012, 0.907, 1, 1, 1]
                }
            }
            // Rebote suave del check verde si va por cable
            SequentialAnimation {
                PropertyAction { target: hi; property: "checkScale"; value: 0 }
                PauseAnimation { duration: 220 }
                NumberAnimation {
                    target: hi; property: "checkScale"
                    from: 0; to: 1; duration: 400
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: [0.04, 0, 0.08, 0.222, 0.12, 0.422, 0.173, 0.688, 0.227, 0.909, 0.28, 1.006, 0.347, 1.128, 0.413, 1.1, 0.48, 1.07, 0.56, 1.034, 0.64, 1, 0.72, 0.993, 0.813, 0.986, 0.907, 1, 1, 1]
                }
            }
        }
    }

    // Flotación orgánica sutil a frecuencia nativa tras terminar la salida del estuche (cero giro 360°)
    readonly property real idleEase: {
        var r = hi.clamp(hi.idleClock / 0.45)
        return r * r * (3 - 2 * r)
    }

    FrameAnimation {
        running: hi.visible
        onTriggered: {
            hi.liveClock += frameTime
            if (hi.introDone)
                hi.idleClock += frameTime
        }
    }

    readonly property int frameIdx: Math.min(143, Math.max(0, Math.round(hi.introP * 143)))

    // ---- Cuello líquido vertical brotando del borde inferior de la píldora ----
    Item {
        x: hi.width
        width: hi.height
        height: hi.width
        transformOrigin: Item.TopLeft
        rotation: 90
        DropNeck {
            anchors.fill: parent
            cx: hi.dropY
            cy: hi.width / 2
            r: hi.dropD / 2
            n: hi.rapido || hi.drop <= 0 ? 0 : 1 - hi.phase(0.24, 0.52)
            tint: headsetGlass.color
            blurred: false
        }
    }

    // ---- Tarjeta Liquid Glass pura de IslaUI (mismo cristal, borde y Frost que toastGlass) ----
    Rectangle {
        id: headsetGlass
        property bool isGlass: true
        width: hi.dropD + (hi.cardW - hi.dropD) * hi.grow
        height: hi.dropD + (hi.cardH - hi.dropD) * hi.grow
        x: (hi.width - width) / 2
        y: hi.dropY - height / 2
        readonly property real round: Math.min(width, height) / 2
        radius: round + (Math.min(round, 24) - round) * hi.clamp(hi.grow)
        opacity: hi.clamp(hi.drop * 10)
        color: Qt.alpha(Kirigami.Theme.backgroundColor, hi.frostOk ? 0.26 : 0.94)
        border.width: 1
        border.color: Qt.alpha(Kirigami.Theme.textColor, 0.12)
        LiquidRimVivo { radius: parent.radius }
    }

    HoverHandler { id: cardHover }
    MouseArea {
        x: (hi.width - hi.cardW) / 2
        y: hi.lead
        width: hi.cardW
        height: hi.cardH
        acceptedButtons: Qt.LeftButton
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            if ((hi.deviceKind === "phone" || hi.deviceKind === "laptop") && !hi.isDisconnect && hi.host && hi.host.openDrop) {
                hi.closeRequested()
                hi.host.openDrop()
            } else {
                hi.closeRequested()
            }
        }
    }

    // ---- Contenido escalonado con Cascade + Emerge + curvas de rebote IslaUI ----
    Item {
        id: body
        x: (hi.width - hi.cardW) / 2
        y: hi.lead
        width: hi.cardW
        height: hi.cardH
        scale: hi.hovered ? 1.018 : 1.0
        transformOrigin: Item.Top
        Behavior on scale {
            NumberAnimation {
                duration: 280
                easing.type: Easing.BezierSpline
                easing.bezierCurve: [0.04, 0, 0.08, 0.222, 0.12, 0.422, 0.173, 0.688, 0.227, 0.909, 0.28, 1.006, 0.347, 1.128, 0.413, 1.1, 0.48, 1.07, 0.56, 1.034, 0.64, 1, 0.72, 0.993, 0.813, 0.986, 0.907, 1, 1, 1]
            }
        }

        readonly property real cRev: hc.reveal(190)
        opacity: hc.fade(cRev)

        // 1. Escenario 3D amplio y nítido (90x90 px)
        Item {
            id: stage3d
            readonly property real v: hc.reveal(190)
            readonly property real sz: 90
            x: 10
            y: (parent.height - height) / 2
            width: sz
            height: sz
            opacity: hc.fade(v)
            scale: hi.stageBounce
            transformOrigin: Item.Center
            transform: [
                Emerge { v: stage3d.v; ox: body.width / 2; px: stage3d.x; py: stage3d.y + 12 },
                Translate {
                    y: hi.introDone ? Math.sin(hi.liveClock * 2.05) * 1.4 * hi.idleEase : 0
                },
                Rotation {
                    origin.x: stage3d.sz / 2; origin.y: stage3d.sz / 2
                    angle: hi.introDone
                           ? (Math.sin(hi.liveClock * 1.35) * 1.4 * hi.idleEase + hi.hoverTilt * 0.45)
                           : (hi.hovered ? hi.hoverTilt * 0.25 : 0)
                }
            ]

            Item {
                width: stage3d.sz
                height: stage3d.sz
                clip: true

                Image {
                    width: stage3d.sz * 16
                    height: stage3d.sz * 9
                    x: -(hi.frameIdx % 16) * stage3d.sz
                    y: -Math.floor(hi.frameIdx / 16) * stage3d.sz
                    source: Qt.resolvedUrl("../images/" + (hi.deviceKind === "earbuds"
                                                       ? "airpods_intro_3d.webp"
                                                       : (hi.deviceKind === "phone"
                                                          ? "iphone_islaui_3d.webp"
                                                          : (hi.deviceKind === "laptop"
                                                             ? "laptop_islaui_3d.webp"
                                                             : "headset_intro_3d.webp"))))
                    smooth: true
                    mipmap: true
                    asynchronous: false
                    cache: true
                }
            }
        }

        // 2. Nombre del dispositivo + estado en paleta nativa Kirigami.Theme
        Column {
            id: textCol
            readonly property real v: hc.reveal(240)
            x: 106
            width: parent.width - 106 - 74
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2
            opacity: hc.fade(v)
            transform: Emerge { v: textCol.v; ox: body.width / 2; px: textCol.x; py: 24 }

            Text {
                renderType: hi.txtRender
                width: parent.width
                text: hi.deviceName
                color: Kirigami.Theme.textColor
                font.pixelSize: 15
                font.weight: Font.Bold
                elide: Text.ElideRight
                textFormat: Text.PlainText
            }

            Row {
                spacing: 6
                Rectangle {
                    width: 6; height: 6; radius: 3
                    anchors.verticalCenter: parent.verticalCenter
                    color: hi.ringColor
                }
                Text {
                    renderType: hi.txtRender
                    text: hi.via !== "" ? (hi.statusWord + " · " + hi.via) : hi.statusWord
                    color: Qt.alpha(Kirigami.Theme.textColor, 0.68)
                    font.pixelSize: 12
                    font.weight: Font.Medium
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                }
            }
        }

        // 3. Anillo de batería (mismo trazo limpio de IslaUI)
        Item {
            id: ringBox
            readonly property real v: hc.reveal(280)
            width: 48
            height: 48
            x: parent.width - width - 16
            anchors.verticalCenter: parent.verticalCenter
            opacity: hc.fade(v)
            transform: Emerge { v: ringBox.v; ox: body.width / 2; px: ringBox.x; py: 20 }

            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer

                ShapePath {
                    fillColor: "transparent"
                    strokeColor: Qt.alpha(Kirigami.Theme.textColor, 0.14)
                    strokeWidth: 4.2
                    capStyle: ShapePath.RoundCap
                    PathAngleArc {
                        centerX: 24; centerY: 24
                        radiusX: 19; radiusY: 19
                        startAngle: -90; sweepAngle: 360
                    }
                }

                ShapePath {
                    fillColor: "transparent"
                    strokeColor: hi.ringVal > 0.005 ? hi.ringColor : "transparent"
                    strokeWidth: 4.2
                    capStyle: ShapePath.RoundCap
                    PathAngleArc {
                        centerX: 24; centerY: 24
                        radiusX: 19; radiusY: 19
                        startAngle: -90
                        sweepAngle: Math.max(0.1, 360 * hi.ringVal)
                    }
                }
            }

            Text {
                visible: !hi.isDisconnect && hi.battery >= 0
                anchors.centerIn: parent
                renderType: hi.txtRender
                text: hi.battery + "%"
                color: Kirigami.Theme.textColor
                font.pixelSize: hi.battery >= 100 ? 10 : 12
                font.weight: Font.Bold
            }

            Shape {
                visible: !hi.isDisconnect && hi.battery < 0
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                scale: hi.checkScale
                opacity: hi.clamp(hi.checkScale * 1.3)
                transformOrigin: Item.Center

                ShapePath {
                    fillColor: "transparent"
                    strokeColor: hi.ringColor
                    strokeWidth: 2.5
                    capStyle: ShapePath.RoundCap
                    joinStyle: ShapePath.RoundJoin
                    PathSvg { path: "M 17.4 24.5 L 22.0 29.2 L 31.0 19.8" }
                }
            }

            Shape {
                visible: hi.isDisconnect
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                scale: hi.discScale
                opacity: hi.clamp(hi.discScale * 1.3)
                transformOrigin: Item.Center

                ShapePath {
                    fillColor: "transparent"
                    strokeColor: Qt.alpha(hi.ringColor, 0.9)
                    strokeWidth: 2.5
                    capStyle: ShapePath.RoundCap
                    PathSvg { path: "M 18.5 18.5 L 29.5 29.5 M 29.5 18.5 L 18.5 29.5" }
                }
            }
        }
    }
}
