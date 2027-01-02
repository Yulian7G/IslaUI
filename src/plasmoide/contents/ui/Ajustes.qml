// Ajustes de IslaUI: ventana de cristal con barra lateral. Cada cambio se guarda y se aplica al momento.
import QtQuick
import "turno.js" as Turno
import QtQuick.Window
import QtQuick.Shapes
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasma5support as P5Support

Window {
    id: win
    property string scriptDir: ""
    property var host: null
    Component.onCompleted: if (host && host.pinScreen) host.pinScreen(win)
    property var o: ({})
    property string aviso: ""
    property string pagina: ""
    title: "Ajustes de IslaUI"
    width: Math.min(800, Screen.width - 60); height: Math.min(620, Screen.height - 120)
    minimumWidth: width; minimumHeight: height
    color: "transparent"
    flags: Qt.Window | Qt.FramelessWindowHint
    transientParent: null

    readonly property color ink: Kirigami.Theme.textColor
    readonly property color soft: Qt.alpha(ink, 0.6)
    readonly property color accent: Kirigami.Theme.highlightColor
    property int n: 0
    function q(t) { return "'" + String(t).replace(/'/g, "'\\''") + "'" }
    function sh(cmd) { exec.connectSource(cmd + " # " + Turno.s("ajustes:27")) }
    function ask(args) { sh("python3 " + q(scriptDir + "/ajustes.py") + " " + args) }
    function put(k, v) {
        // el control se mueve ya; el script confirma después
        var c = Object.assign({}, o), t = typeof c[k]
        c[k] = t === "boolean" ? String(v) === "1" : t === "number" ? Number(v) : String(v)
        o = c
        ask("set " + k + " " + q(v))
    }

    // ---------- abrir, cambiar de apartado y cerrar ----------
    property real reveal: 1
    property int seccion: 0
    signal entrar()
    readonly property var secciones: [
        { n: "Apariencia", c1: "#5ab0ff", c2: "#0a63e8", d: "M12 3a9 9 0 1 0 0 18Z M12 3a9 9 0 0 1 0 18" },
        { n: "Dock", c1: "#8b8cff", c2: "#4b3fd6", d: "M4 5h16v14H4Z M7 15.5h10" },
        { n: "Escritorio", c1: "#4fd6c0", c2: "#0d9a86", d: "M3 5h18v11H3Z M9 20h6 M12 16v4" },
        { n: "Fotos de Isla", c1: "#ffb454", c2: "#f0563a", d: "M4 5h16v14H4Z M4 17l5-5 4 4 3-3 4 4 M15.5 9h.1" },
        { n: "Concentración", c1: "#a48bff", c2: "#6a3fd0", d: "M19 14.5A7.5 7.5 0 0 1 9.500 5 7.500 7.500 0 1 0 19 14.500Z" },
        { n: "Sistema", c1: "#a9b0ba", c2: "#5f6875", d: "M4 7h9 M17 7h3 M15 5v4 M4 17h3 M11 17h9 M9 15v4" },
        { n: "Actualizaciones", c1: "#5fd97a", c2: "#1d9c48", d: "M19 12a7 7 0 1 1-2-4.900 M19 4v4h-4" }
    ]
    onSeccionChanged: { flick.contentY = 0; entrar() }
    function open() {
        aviso = ""; pagina = ""; ask("get")
        // abrir y cerrar los anima KWin, igual que las demás ventanas
        show(); raise(); requestActivate(); entrar()
    }
    function dismiss() { close() }

    P5Support.DataSource {
        id: exec
        engine: "executable"
        onNewData: (source, data) => {
            disconnectSource(source)
            if (source.indexOf("ajustes.py") < 0) return
            try {
                var r = JSON.parse(data["stdout"])
                win.o = r
                if (r.aviso !== undefined) { win.aviso = r.aviso; win.pagina = r.pagina || "" }
                if (win.host) win.host.prefs = r
            } catch (e) { win.aviso = "No se pudo leer los ajustes." }
        }
    }
    Shortcut { sequence: "Escape"; onActivated: win.dismiss() }
    Frost { id: glassOk; target: backdrop; running: win.visible; interval: 33 }

    // ---------- piezas ----------
    component Glifo: Item {
        property string d: ""
        property color tinta: "white"
        width: 24; height: 24
        Shape {
            width: 24; height: 24; preferredRendererType: Shape.CurveRenderer
            scale: parent.width / 24; transformOrigin: Item.TopLeft
            ShapePath { strokeColor: tinta; strokeWidth: 2; fillColor: "transparent"; capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin; PathSvg { path: d } }
        }
    }
    component Ficha: Rectangle {
        property var s: ({})
        width: 26; height: 26; radius: width * 0.28
        gradient: Gradient {
            GradientStop { position: 0; color: s.c1 || "#888" }
            GradientStop { position: 1; color: s.c2 || "#555" }
        }
        Glifo { anchors.centerIn: parent; width: parent.width * 0.68; height: width; d: parent.s.d || "" }
    }
    // tarjeta: entra deslizándose, una detrás de otra
    component Grupo: Rectangle {
        id: gr
        default property alias filas: col.data
        property int orden: 0
        property real e: 1
        width: parent ? parent.width : 0; height: col.height + 20; radius: 20
        color: Qt.alpha(win.ink, 0.07); border.width: 1; border.color: Qt.alpha(win.ink, 0.06)
        opacity: e
        transform: Translate { y: (1 - gr.e) * 22 }
        Column { id: col; x: 16; y: 10; width: parent.width - 32; spacing: 6 }
        SequentialAnimation {
            id: llega
            PropertyAction { target: gr; property: "e"; value: 0 }
            PauseAnimation { duration: 40 + gr.orden * 70 }
            NumberAnimation { target: gr; property: "e"; to: 1; duration: 340; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.32, 0.72, 0, 1, 1, 1] }
        }
        Connections { target: win; function onEntrar() { llega.restart() } }
    }
    component Fila: Item {
        property string texto: ""
        property string nota: ""
        width: parent ? parent.width : 0; height: nota === "" ? 40 : 50
        Column {
            anchors.verticalCenter: parent.verticalCenter
            Text { text: texto; color: win.ink; font.pixelSize: 14 }
            Text { visible: nota !== ""; text: nota; color: win.soft; font.pixelSize: 11 }
        }
    }
    component Nota: Text { width: parent ? parent.width : 0; wrapMode: Text.Wrap; color: win.soft; font.pixelSize: 11; bottomPadding: 4 }
    component Interruptor: Rectangle {
        id: sw
        property bool activo: false
        signal cambiar(bool v)
        anchors.right: parent ? parent.right : undefined; anchors.verticalCenter: parent ? parent.verticalCenter : undefined
        width: 52; height: 30; radius: 15
        color: activo ? win.accent : Qt.alpha(win.ink, 0.18)
        Behavior on color { ColorAnimation { duration: 220 } }
        Rectangle {
            y: 3; height: 24; radius: 12; color: "white"
            width: toque.pressed ? 30 : 24
            x: sw.activo ? sw.width - width - 3 : 3
            border.width: 1; border.color: "#22000000"
            Behavior on x { NumberAnimation { duration: 320; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.04, 0, 0.08, 0.137, 0.12, 0.274, 0.173, 0.456, 0.227, 0.639, 0.28, 0.759, 0.347, 0.909, 0.413, 0.974, 0.48, 1.002, 0.56, 1.037, 0.64, 1.026, 0.72, 1.019, 0.813, 1.012, 0.907, 1, 1, 1] } }
            Behavior on width { NumberAnimation { duration: 170; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.04, 0, 0.08, 0.137, 0.12, 0.274, 0.173, 0.456, 0.227, 0.639, 0.28, 0.759, 0.347, 0.909, 0.413, 0.974, 0.48, 1.002, 0.56, 1.037, 0.64, 1.026, 0.72, 1.019, 0.813, 1.012, 0.907, 1, 1, 1] } }
        }
        MouseArea { id: toque; anchors.fill: parent; anchors.margins: -5; onClicked: sw.cambiar(!sw.activo) }
    }
    component Desliza: Fila {
        id: ds
        property real desde: 0
        property real hasta: 1
        property real valor: 0
        property string muestra: ""
        signal cambiado(real v)
        property real vivo: -1
        readonly property real actual: vivo >= 0 ? vivo : valor
        readonly property real f: Math.max(0, Math.min(1, (actual - desde) / (hasta - desde)))
        Text { anchors.right: riel.left; anchors.rightMargin: 14; anchors.verticalCenter: parent.verticalCenter; text: ds.muestra; color: win.soft; font.pixelSize: 12 }
        Rectangle {
            id: riel
            anchors.right: parent.right; anchors.rightMargin: 4; anchors.verticalCenter: parent.verticalCenter
            width: 230; height: 6; radius: 3; color: Qt.alpha(win.ink, 0.18)
            Rectangle { width: parent.width * ds.f; height: 6; radius: 3; color: win.accent }
            Rectangle {
                x: parent.width * ds.f - width / 2; y: (6 - height) / 2
                width: mano.pressed ? 34 : 24; height: mano.pressed ? 24 : 20; radius: height / 2
                color: mano.pressed ? "#d9ffffff" : "white"; border.width: 1; border.color: "#33000000"
                Behavior on width { NumberAnimation { duration: 220; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.04, 0, 0.08, 0.222, 0.12, 0.422, 0.173, 0.688, 0.227, 0.909, 0.28, 1.006, 0.347, 1.128, 0.413, 1.1, 0.48, 1.07, 0.56, 1.034, 0.64, 1, 0.72, 0.993, 0.813, 0.986, 0.907, 1, 1, 1] } }
                Behavior on height { NumberAnimation { duration: 220; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.04, 0, 0.08, 0.222, 0.12, 0.422, 0.173, 0.688, 0.227, 0.909, 0.28, 1.006, 0.347, 1.128, 0.413, 1.1, 0.48, 1.07, 0.56, 1.034, 0.64, 1, 0.72, 0.993, 0.813, 0.986, 0.907, 1, 1, 1] } }
            }
            MouseArea {
                id: mano
                anchors.fill: parent; anchors.margins: -12; preventStealing: true
                function v(x) { return ds.desde + (ds.hasta - ds.desde) * Math.max(0, Math.min(1, (x - 12) / riel.width)) }
                onPressed: (m) => ds.vivo = v(m.x)
                onPositionChanged: (m) => ds.vivo = v(m.x)
                onReleased: { ds.cambiado(ds.vivo); ds.vivo = -1 }
            }
        }
    }
    component Chip: Rectangle {
        property string texto: ""
        property bool activo: false
        signal pulsado()
        width: t.implicitWidth + 26; height: 30; radius: 15
        color: activo ? win.accent : Qt.alpha(win.ink, ma.containsMouse ? 0.18 : 0.10)
        scale: ma.pressed ? 0.93 : 1
        Behavior on color { ColorAnimation { duration: 180 } }
        Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.04, 0, 0.08, 0.222, 0.12, 0.422, 0.173, 0.688, 0.227, 0.909, 0.28, 1.006, 0.347, 1.128, 0.413, 1.1, 0.48, 1.07, 0.56, 1.034, 0.64, 1, 0.72, 0.993, 0.813, 0.986, 0.907, 1, 1, 1] } }
        Text { id: t; anchors.centerIn: parent; text: texto; font.pixelSize: 13; color: activo ? "white" : win.ink }
        MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; onClicked: pulsado() }
    }
    component Chips: Row { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; spacing: 6 }
    component Pagina: Column {
        property int indice: 0
        width: parent ? parent.width : 0; spacing: 12
        visible: win.seccion === indice
    }

    Item {
        id: marco
        anchors.fill: parent
        opacity: Math.min(1, win.reveal * 1.5)
        scale: 0.9 + 0.1 * win.reveal

        Item {
            id: backdrop
            anchors.fill: parent
            Rectangle {
                property bool isGlass: true
                anchors.fill: parent; radius: 26
                color: Qt.alpha(Kirigami.Theme.backgroundColor, glassOk.ok ? 0.60 : 0.97)
                border.width: 1; border.color: Qt.alpha(win.ink, 0.12)
                LiquidRim { radius: parent.radius }
            }
        }
        MouseArea { anchors.fill: parent; onPressed: win.startSystemMove() }

        // ---------- barra lateral ----------
        Rectangle {
            id: lateral
            x: 10; y: 10; width: 212; height: parent.height - 20; radius: 20
            color: Qt.alpha(win.ink, 0.06); border.width: 1; border.color: Qt.alpha(win.ink, 0.08)
            Rectangle {
                x: win.o.botones === "derecha" ? marco.width - 42 : 16; y: 16; width: 14; height: 14; radius: 7; color: "#ff5f57"; z: 9
                Text { anchors.centerIn: parent; visible: cerrar.containsMouse; text: "×"; color: "#80000000"; font.pixelSize: 13; font.weight: Font.Bold }
                MouseArea { id: cerrar; anchors.fill: parent; anchors.margins: -5; hoverEnabled: true; onClicked: win.dismiss() }
            }
            Rectangle {
                x: 8; y: 48 + win.seccion * 40; width: parent.width - 16; height: 36; radius: 12
                color: win.accent
                Behavior on y { NumberAnimation { duration: 340; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.04, 0, 0.08, 0.137, 0.12, 0.274, 0.173, 0.456, 0.227, 0.639, 0.28, 0.759, 0.347, 0.909, 0.413, 0.974, 0.48, 1.002, 0.56, 1.037, 0.64, 1.026, 0.72, 1.019, 0.813, 1.012, 0.907, 1, 1, 1] } }
            }
            Repeater {
                model: win.secciones
                Item {
                    required property var modelData
                    required property int index
                    x: 8; y: 48 + index * 40; width: lateral.width - 16; height: 36
                    Rectangle { anchors.fill: parent; radius: 12; color: win.ink; opacity: sobre.containsMouse && win.seccion !== index ? 0.08 : 0; Behavior on opacity { NumberAnimation { duration: 140 } } }
                    Ficha { x: 6; anchors.verticalCenter: parent.verticalCenter; s: modelData; scale: sobre.pressed ? 0.88 : 1; Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.04, 0, 0.08, 0.222, 0.12, 0.422, 0.173, 0.688, 0.227, 0.909, 0.28, 1.006, 0.347, 1.128, 0.413, 1.1, 0.48, 1.07, 0.56, 1.034, 0.64, 1, 0.72, 0.993, 0.813, 0.986, 0.907, 1, 1, 1] } } }
                    Text { x: 42; anchors.verticalCenter: parent.verticalCenter; text: modelData.n; font.pixelSize: 13; color: win.seccion === index ? "white" : win.ink }
                    MouseArea { id: sobre; anchors.fill: parent; hoverEnabled: true; onClicked: win.seccion = index }
                }
            }
            Text { anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: 14; text: "IslaUI " + (win.o.version || ""); color: win.soft; font.pixelSize: 11 }
        }

        // ---------- contenido ----------
        Row {
            x: 242; y: 18; spacing: 12
            Ficha { id: grande; width: 34; height: 34; s: win.secciones[win.seccion] }
            Text { anchors.verticalCenter: parent.verticalCenter; text: win.secciones[win.seccion].n; color: win.ink; font.pixelSize: 21; font.weight: Font.Bold }
        }
        NumberAnimation { id: salta; target: grande; property: "scale"; from: 0.5; to: 1; duration: 420; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.04, 0, 0.08, 0.222, 0.12, 0.422, 0.173, 0.688, 0.227, 0.909, 0.28, 1.006, 0.347, 1.128, 0.413, 1.1, 0.48, 1.07, 0.56, 1.034, 0.64, 1, 0.72, 0.993, 0.813, 0.986, 0.907, 1, 1, 1] }
        Connections { target: win; function onEntrar() { salta.restart() } }

        Flickable {
            id: flick
            x: 242; y: 66; width: parent.width - x - 20; height: parent.height - y - 18
            contentHeight: hojas.childrenRect.height; clip: true; boundsBehavior: Flickable.DragAndOvershootBounds
            Item {
                id: hojas
                width: flick.width; height: childrenRect.height

                // ----- Apariencia -----
                Pagina {
                    indice: 0
                    Grupo {
                        Row {
                            anchors.horizontalCenter: parent.horizontalCenter; spacing: 22; topPadding: 6; bottomPadding: 4
                            Repeater {
                                model: [["Oscuras", "oscuro", "#1c1c20", "#1c1c20"], ["Claras (Beta)", "claro", "#f2f2f6", "#f2f2f6"], ["Automático", "auto", "#f2f2f6", "#1c1c20"]]
                                Column {
                                    id: modo
                                    required property var modelData
                                    readonly property bool sel: win.o.apariencia === modelData[1]
                                    spacing: 8
                                    Rectangle {
                                        width: 132; height: 88; radius: 16; color: "transparent"
                                        border.width: 3; border.color: modo.sel ? win.accent : "transparent"
                                        Behavior on border.color { ColorAnimation { duration: 220 } }
                                        scale: elige.pressed ? 0.94 : elige.containsMouse ? 1.04 : 1
                                        Behavior on scale { NumberAnimation { duration: 240; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.04, 0, 0.08, 0.222, 0.12, 0.422, 0.173, 0.688, 0.227, 0.909, 0.28, 1.006, 0.347, 1.128, 0.413, 1.1, 0.48, 1.07, 0.56, 1.034, 0.64, 1, 0.72, 0.993, 0.813, 0.986, 0.907, 1, 1, 1] } }
                                        Row {
                                            x: 6; y: 6
                                            Repeater {
                                                model: [modo.modelData[2], modo.modelData[3]]
                                                Rectangle {
                                                    required property string modelData
                                                    required property int index
                                                    width: 60; height: 76; color: modelData
                                                    topLeftRadius: index === 0 ? 11 : 0; bottomLeftRadius: topLeftRadius
                                                    topRightRadius: index === 1 ? 11 : 0; bottomRightRadius: topRightRadius
                                                }
                                            }
                                        }
                                        Rectangle { x: 20; y: 22; width: 92; height: 46; radius: 9; color: "#80808890"
                                            Row { x: 7; y: 6; spacing: 3; Repeater { model: ["#ff5f57", "#febc2e", "#28c840"]; Rectangle { required property string modelData; width: 5; height: 5; radius: 3; color: modelData } } }
                                            Rectangle { x: 8; y: 20; width: 54; height: 6; radius: 3; color: win.accent }
                                            Rectangle { x: 8; y: 31; width: 74; height: 6; radius: 3; color: "#90ffffff" }
                                        }
                                        MouseArea { id: elige; anchors.fill: parent; hoverEnabled: true; onClicked: win.put("apariencia", modo.modelData[1]) }
                                    }
                                    Text { anchors.horizontalCenter: parent.horizontalCenter; text: modo.modelData[0]; color: modo.sel ? win.ink : win.soft; font.pixelSize: 12; font.weight: modo.sel ? Font.Bold : Font.Normal }
                                }
                            }
                        }
                        Nota {
                            horizontalAlignment: Text.AlignHCenter
                            text: win.o.tema === false ? "Para el modo claro instala el «Tema Isla en las aplicaciones»."
                                  : "Automático: claras de " + win.o.claroDesde + ":00 a " + win.o.claroHasta + ":00. La barra, el dock y las apps GTK siguen oscuros."
                        }
                    }
                    Grupo {
                        orden: 1
                        Fila {
                            texto: "Color de acento"
                            Chips {
                                spacing: 10
                                Repeater {
                                    model: ["#0a84ff", "#bf5af2", "#ff375f", "#ff9f0a", "#30d158", "#8e8e93"]
                                    Item {
                                        id: color_
                                        required property string modelData
                                        readonly property bool sel: (win.o.acento || "#0a84ff") === modelData
                                        width: 28; height: 28
                                        Rectangle { anchors.centerIn: parent; width: 30; height: 30; radius: 15; color: "transparent"; border.width: 2; border.color: color_.modelData; opacity: color_.sel ? 1 : 0; scale: color_.sel ? 1 : 0.6
                                            Behavior on opacity { NumberAnimation { duration: 200 } } Behavior on scale { NumberAnimation { duration: 320; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.04, 0, 0.08, 0.222, 0.12, 0.422, 0.173, 0.688, 0.227, 0.909, 0.28, 1.006, 0.347, 1.128, 0.413, 1.1, 0.48, 1.07, 0.56, 1.034, 0.64, 1, 0.72, 0.993, 0.813, 0.986, 0.907, 1, 1, 1] } } }
                                        Rectangle { anchors.centerIn: parent; width: color_.sel ? 20 : 24; height: width; radius: width / 2; color: color_.modelData; scale: punto.containsMouse ? 1.12 : 1
                                            Behavior on width { NumberAnimation { duration: 260; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.04, 0, 0.08, 0.137, 0.12, 0.274, 0.173, 0.456, 0.227, 0.639, 0.28, 0.759, 0.347, 0.909, 0.413, 0.974, 0.48, 1.002, 0.56, 1.037, 0.64, 1.026, 0.72, 1.019, 0.813, 1.012, 0.907, 1, 1, 1] } } Behavior on scale { NumberAnimation { duration: 160 } } }
                                        MouseArea { id: punto; anchors.fill: parent; hoverEnabled: true; onClicked: win.put("acento", color_.modelData) }
                                    }
                                }
                            }
                        }
                        Desliza { texto: "Opacidad de ventanas"; desde: 20; hasta: 100; valor: win.o.ventanas || 62; muestra: Math.round(actual) + " %"; onCambiado: (v) => win.put("ventanas", Math.round(v)) }
                    }
                }

                // ----- Dock -----
                Pagina {
                    indice: 1
                    Grupo {
                        // vista previa: responde mientras mueves los controles
                        Item {
                            id: previa
                            width: parent.width; height: 118
                            property real raton: -1
                            Rectangle {
                                anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: 8
                                width: iconos.width + 20; height: tam.actual + 16; radius: height * 0.34
                                color: Qt.alpha(win.ink, 0.06 + cristal.actual * 0.3); border.width: 1; border.color: Qt.alpha(win.ink, 0.2)
                                Row {
                                    id: iconos
                                    x: 10; anchors.bottom: parent.bottom; anchors.bottomMargin: 8; spacing: 8
                                    Repeater {
                                        model: [0, 2, 3, 4, 6]
                                        Item {
                                            id: hueco
                                            required property int modelData
                                            readonly property real cerca: previa.raton < 0 ? 0 : Math.max(0, 1 - Math.abs(previa.raton - (parent.parent.x + 10 + x + width / 2)) / (tam.actual * 2.2))
                                            property real z_: cerca * zoom.actual
                                            Behavior on z_ { NumberAnimation { duration: 90 } }
                                            width: tam.actual * (1 + z_ * 0.55); height: tam.actual
                                            Ficha { anchors.bottom: parent.bottom; anchors.horizontalCenter: parent.horizontalCenter; width: hueco.width; height: width; s: win.secciones[hueco.modelData] }
                                        }
                                    }
                                }
                            }
                            MouseArea { anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.NoButton; onPositionChanged: (m) => previa.raton = m.x; onExited: previa.raton = -1 }
                        }
                        Nota { horizontalAlignment: Text.AlignHCenter; text: "Pasa el ratón por encima para probar la ampliación." }
                    }
                    Grupo {
                        orden: 1
                        Desliza { id: tam; texto: "Tamaño de iconos"; desde: 36; hasta: 64; valor: win.o.dockTamano || 52; muestra: Math.round(actual) + " px"; onCambiado: (v) => win.put("dockTamano", Math.round(v)) }
                        Desliza { id: zoom; texto: "Ampliación"; desde: 0; hasta: 1; valor: win.o.dockZoom === undefined ? 0.55 : win.o.dockZoom; muestra: Math.round(actual * 100) + " %"; onCambiado: (v) => win.put("dockZoom", v.toFixed(2)) }
                        Desliza { id: cristal; texto: "Opacidad del cristal"; desde: 0.1; hasta: 0.9; valor: win.o.dockCristal || 0.3; muestra: Math.round(actual * 100) + " %"; onCambiado: (v) => win.put("dockCristal", v.toFixed(2)) }
                        Fila {
                            texto: "Al pasar el cursor"
                            Chips {
                                Repeater {
                                    model: [["Lupa", "lupa"], ["Ola", "ola"], ["Vivo", "vivo"], ["Luz", "luz"]]
                                    Chip { required property var modelData; texto: modelData[0]; activo: (win.o.dockHover || "lupa") === modelData[1]; onPulsado: win.put("dockHover", modelData[1]) }
                                }
                            }
                        }
                        Fila {
                            texto: "Animación al abrir apps"
                            Chips {
                                Repeater {
                                    model: [["Brincos", "brincos"], ["Flotar", "flotar"], ["Salto", "salto"], ["Gelatina", "gelatina"]]
                                    Chip { required property var modelData; texto: modelData[0]; activo: (win.o.dockAnim || "salto") === modelData[1]; onPulsado: win.put("dockAnim", modelData[1]) }
                                }
                            }
                        }
                        Fila { texto: "Siempre visible"; nota: "Las ventanas maximizadas quedan encima."; Interruptor { activo: win.o.dockFijo === true; onCambiar: (v) => win.put("dockFijo", v ? "1" : "0") } }
                        Fila { visible: win.o.dockFijo !== true; texto: "Esquivar ventanas"; nota: "Se esconde si una ventana lo tapa."; Interruptor { activo: win.o.dockEsquivar === true; onCambiar: (v) => win.put("dockEsquivar", v ? "1" : "0") } }
                    }
                }

                // ----- Escritorio -----
                Pagina {
                    indice: 2
                    Grupo {
                        Fila { texto: "Miniatura de capturas"; Interruptor { activo: win.o.capturas === true; onCambiar: (v) => win.put("capturas", v ? "1" : "0") } }
                        Fila { texto: "Sonidos de IslaUI"; Interruptor { activo: win.o.sonidos !== false; onCambiar: (v) => win.put("sonidos", v ? "1" : "0") } }
                        Fila { texto: "Widgets"; Chips { Chip { texto: "Editar widgets"; onPulsado: { win.dismiss(); win.host.editWidgets() } } } }
                    }
                    Grupo {
                        orden: 1
                        Text { text: "Esquinas activas"; color: win.ink; font.pixelSize: 14; font.weight: Font.Bold }
                        Nota { text: "Toca una esquina para cambiar lo que hace." }
                        Rectangle {
                            id: pantalla
                            width: parent.width; height: 190; radius: 14
                            gradient: Gradient {
                                GradientStop { position: 0; color: Qt.alpha(win.accent, 0.32) }
                                GradientStop { position: 1; color: Qt.alpha(win.accent, 0.08) }
                            }
                            border.width: 1; border.color: Qt.alpha(win.ink, 0.16)
                            Repeater {
                                model: ["esq_tl", "esq_tr", "esq_bl", "esq_br"]
                                Item {
                                    id: esq
                                    required property string modelData
                                    required property int index
                                    readonly property var acciones: ["nada", "mission", "escritorio", "bloquear", "stage", "spotlight"]
                                    readonly property var nombres: ["Nada", "Mission Control", "Mostrar escritorio", "Bloquear", "IslaStage", "Faro"]
                                    readonly property int actual: Math.max(0, acciones.indexOf(win.o[modelData] || "nada"))
                                    readonly property bool derecha: index % 2 === 1
                                    readonly property bool abajo: index > 1
                                    anchors.fill: parent
                                    Rectangle {
                                        width: 10; height: 10; radius: 5; color: esq.actual > 0 ? win.accent : Qt.alpha(win.ink, 0.3)
                                        x: esq.derecha ? esq.width - width - 8 : 8; y: esq.abajo ? esq.height - height - 8 : 8
                                        Behavior on color { ColorAnimation { duration: 200 } }
                                    }
                                    Chip {
                                        x: esq.derecha ? esq.width - width - 24 : 24; y: esq.abajo ? esq.height - height - 16 : 16
                                        Behavior on width { NumberAnimation { duration: 260; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.04, 0, 0.08, 0.137, 0.12, 0.274, 0.173, 0.456, 0.227, 0.639, 0.28, 0.759, 0.347, 0.909, 0.413, 0.974, 0.48, 1.002, 0.56, 1.037, 0.64, 1.026, 0.72, 1.019, 0.813, 1.012, 0.907, 1, 1, 1] } }
                                        texto: esq.nombres[esq.actual]; activo: esq.actual > 0
                                        onPulsado: win.put(esq.modelData, esq.acciones[(esq.actual + 1) % esq.acciones.length])
                                    }
                                }
                            }
                        }
                    }
                }

                // ----- Fotos -----
                Pagina {
                    indice: 3
                    Grupo {
                        Fila { texto: "Videos en la biblioteca"; nota: "Apagado: solo salen en el apartado Videos."; Interruptor { activo: win.o.fotosVideos !== false; onCambiar: (v) => win.put("fotosVideos", v ? "1" : "0") } }
                        Fila { texto: "Tus fotos y videos"; Chips { Chip { texto: "Abrir Fotos"; onPulsado: { win.dismiss(); win.host.openGallery() } } } }
                    }
                }

                // ----- Concentración -----
                Pagina {
                    indice: 4
                    Grupo {
                        Fila { texto: "No molestar"; nota: win.host && win.host.dnd ? "Activo: sin avisos" : "Los avisos llegan normalmente"; Interruptor { activo: !!(win.host && win.host.dnd); onCambiar: (v) => v ? win.host.focusFor(0) : win.host.focusOff() } }
                        Fila {
                            texto: "Silenciar durante"
                            Chips {
                                Chip { texto: "30 min"; onPulsado: win.host.focusFor(30) }
                                Chip { texto: "1 hora"; onPulsado: win.host.focusFor(60) }
                                Chip { texto: "2 horas"; onPulsado: win.host.focusFor(120) }
                            }
                        }
                    }
                }

                // ----- Sistema -----
                Pagina {
                    indice: 5
                    Grupo {
                        Fila { texto: "IslaStage"; nota: "Tus ventanas recientes, a un lado."; Interruptor { activo: win.o.stage === true; onCambiar: (v) => win.put("stage", v ? "1" : "0") } }
                        Fila {
                            texto: "Monitores de IslaStage"
                            Chips {
                                Chip { texto: "Solo el de IslaUI"; activo: win.o.stageTodas !== true; onPulsado: win.put("stageTodas", "0") }
                                Chip { texto: "Usar todos"; activo: win.o.stageTodas === true; onPulsado: win.put("stageTodas", "1") }
                            }
                        }
                    }
                    Grupo {
                        orden: 1
                        Fila {
                            texto: "Bloqueo y apagado de IslaUI"
                            Chips {
                                Text { anchors.verticalCenter: parent.verticalCenter; visible: win.o.bloqueo !== true; text: "No instalado"; color: win.soft; font.pixelSize: 12 }
                                Chip { visible: win.o.bloqueo === true; texto: "Quitar"; onPulsado: win.put("bloqueo", "0") }
                            }
                        }
                    }
                }

                // ----- Actualizaciones -----
                Pagina {
                    indice: 6
                    Grupo {
                        Fila { texto: "Versión instalada"; Text { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; text: win.o.version || ""; color: win.soft; font.pixelSize: 13 } }
                        Fila {
                            texto: "Repositorio"
                            Rectangle {
                                anchors.right: buscar.left; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter
                                width: 240; height: 30; radius: 15; color: Qt.alpha(win.ink, 0.10)
                                border.width: 2; border.color: repo.activeFocus ? win.accent : "transparent"
                                Behavior on border.color { ColorAnimation { duration: 160 } }
                                TextInput {
                                    id: repo
                                    anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12
                                    verticalAlignment: TextInput.AlignVCenter; clip: true; color: win.ink; font.pixelSize: 13
                                    text: win.o.repo || ""
                                    onEditingFinished: if (text !== (win.o.repo || "")) win.put("repo", text.trim())
                                    Text { anchors.verticalCenter: parent.verticalCenter; visible: repo.text === ""; text: "usuario/IslaUI"; color: win.soft; font.pixelSize: 13 }
                                }
                            }
                            Chip { id: buscar; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; texto: "Buscar"; onPulsado: { win.aviso = "Buscando…"; if (repo.text.trim() !== (win.o.repo || "")) win.put("repo", repo.text.trim()); actualizarLuego.restart() } }
                        }
                        Fila { texto: "Avisarme de versiones nuevas"; Interruptor { activo: win.o.avisos !== false; onCambiar: (v) => win.put("avisos", v ? "1" : "0") } }
                        Nota { visible: win.aviso !== ""; color: win.ink; font.pixelSize: 12; text: win.aviso }
                        Chip { visible: win.pagina !== ""; texto: "Actualizar en Configuración"; onPulsado: win.sh("if [ -x \"$HOME/.local/bin/cristal-settings\" ]; then \"$HOME/.local/bin/cristal-settings\" islaupdate; else xdg-open " + win.q(win.pagina) + "; fi") }
                    }
                }
            }
        }
    }
    Timer { id: actualizarLuego; interval: 500; onTriggered: win.ask("actualizar") }
}
