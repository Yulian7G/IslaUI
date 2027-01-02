/*
    Vista visual de la pantalla de bloqueo estilo macOS Tahoe.
    No depende de ningún módulo privado de Plasma: LockScreenUi.qml la conecta con la autenticación.
*/
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import QtQuick.Shapes

Item {
    id: view

    // ---- datos (los rellena LockScreenUi) ----
    property bool active: false                 // true cuando el usuario despierta la pantalla
    property string timeText: "9:41"
    property string ampmText: ""
    property string dateText: "domingo 13 de diciembre"
    property string userName: ""
    property string userImage: ""
    property string notification: ""            // mensajes de error / información
    property bool canSuspend: true
    property bool canHibernate: false
    property bool canSwitchUser: false
    property bool hasFingerprint: false
    property bool showClock: true
    property bool busy: false
    property bool batteryVisible: false
    property int batteryPercent: 0
    property bool batteryCharging: false

    readonly property bool es: Qt.locale().name.indexOf("es") === 0
    function tr(s, e) { return es ? s : e }

    // ---- acceso desde fuera ----
    property alias password: pass.text
    property alias passwordField: pass
    property alias loginBlock: login
    default property alias statusContent: statusRow.data

    signal submit(string password)
    signal suspendClicked()
    signal hibernateClicked()
    signal switchUserClicked()

    // unidad de escala (diseñado sobre 900 px de alto)
    readonly property real u: Math.max(0.6, Math.min(width / 1440, height / 900))

    readonly property color glass: Qt.rgba(1, 1, 1, 0.16)
    readonly property color glassHi: Qt.rgba(1, 1, 1, 0.28)
    readonly property color rim: Qt.rgba(1, 1, 1, 0.30)

    // Iconos (rutas SVG sobre una rejilla de 24x24, dibujados con QtQuick.Shapes)
    readonly property string pMoon: "M20.2 14.3A8.4 8.4 0 0 1 9.7 3.8 8.4 8.4 0 1 0 20.2 14.3z"
    readonly property string pArrow: "M5.5 12h13M13 6.5l5.5 5.5-5.5 5.5"
    readonly property string pUsers: "M9 4.8a3.4 3.4 0 1 0 0 6.8 3.4 3.4 0 0 0 0-6.8z M2.8 19.2c0-3.3 2.8-5.5 6.2-5.5s6.2 2.2 6.2 5.5 M16.2 5.1a3.4 3.4 0 0 1 0 6.5 M17.6 14.1c2.3.5 3.6 2.3 3.6 5.1"
    readonly property string pSnow: "M12 3v18 M4.2 7.5l15.6 9 M19.8 7.5l-15.6 9 M9.3 4.6L12 6.8l2.7-2.2 M9.3 19.4l2.7-2.2 2.7 2.2"
    readonly property string pPerson: "M12 4.2a4.2 4.2 0 1 0 0 8.4 4.2 4.2 0 0 0 0-8.4z M4.2 20.2c0-4.1 3.5-6.6 7.8-6.6s7.8 2.5 7.8 6.6z"

    // =====================================================================
    // Fecha y hora
    // =====================================================================
    // Elemento (de LockScreenUi) que se muestra de fondo: el reloj lo usa para el efecto de cristal líquido
    property Item glassSource: null
    property bool marca: false                  // con el mar de IslaUI, el reloj lleva sus colores

    Item {
        id: clockLayer
        anchors.fill: parent
        visible: view.showClock
        property real clockY: view.height * 0.105 - (view.active ? 6 * view.u : 0)
        Behavior on clockY { NumberAnimation { duration: 840; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.04, 0, 0.08, 0.137, 0.12, 0.274, 0.173, 0.456, 0.227, 0.639, 0.28, 0.759, 0.347, 0.909, 0.413, 0.974, 0.48, 1.002, 0.56, 1.037, 0.64, 1.026, 0.72, 1.019, 0.813, 1.012, 0.907, 1, 1, 1] } }

        // sin fondo disponible: texto blanco normal
        ClockTexts { v: view; y: clockLayer.clockY; visible: view.glassSource === null; col: Qt.rgba(1, 1, 1, 0.92) }

        // máscara con la forma de los números y la fecha
        // (a pantalla completa, para que la máscara coincida exactamente con el efecto)
        Item {
            id: gMask
            width: view.width
            height: view.height
            visible: false
            layer.enabled: true
            ClockTexts { id: gTexts; v: view; y: clockLayer.clockY; col: "white" }
        }

        // composición: fondo + reflejo blanco (todo a pantalla completa)
        Item {
            id: gComp
            anchors.fill: parent
            visible: false
            layer.enabled: true
            ShaderEffectSource {
                anchors.fill: parent
                sourceItem: view.glassSource
                live: true
            }
            Rectangle {
                anchors.fill: parent
                gradient: Gradient {
                    GradientStop { position: Math.max(0, Math.min(0.98, clockLayer.clockY / view.height)); color: Qt.rgba(1, 1, 1, 0.50) }
                    GradientStop { position: Math.max(0.01, Math.min(0.99, (clockLayer.clockY + gTexts.height) / view.height)); color: Qt.rgba(1, 1, 1, 0.16) }
                }
            }
            Rectangle {                              // azul, lila y rosa de la 1.7
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(parent.width, 560 * view.u); height: parent.height
                visible: view.marca
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: "#e65fa8ff" }
                    GradientStop { position: 0.5; color: "#d0a07cff" }
                    GradientStop { position: 1.0; color: "#e6f06ac4" }
                }
            }
        }
        // las letras actúan de "cristal": dejan ver el fondo aclarado con el reflejo encima
        MultiEffect {
            anchors.fill: parent
            visible: view.glassSource !== null
            source: gComp
            autoPaddingEnabled: false
            maskEnabled: true
            maskSource: gMask
            maskThresholdMin: 0.4
            maskSpreadAtMin: 0.6
            brightness: 0.35
            saturation: 0.3
        }
    }

    // =====================================================================
    // Estado (arriba a la derecha): batería, teclado, etc. (los añade LockScreenUi)
    // =====================================================================
    RowLayout {
        id: statusRow
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.topMargin: Math.round(20 * view.u)
        anchors.rightMargin: Math.round(26 * view.u)
        spacing: Math.round(14 * view.u)
        layoutDirection: Qt.RightToLeft      // la batería (declarada primero) queda a la derecha
        opacity: view.active ? 1 : 0.92

        // batería estilo macOS: porcentaje + cuerpo redondeado con relleno y tapa
        Row {
            visible: view.batteryVisible
            spacing: Math.round(7 * view.u)
            Layout.alignment: Qt.AlignVCenter
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: view.batteryPercent + "%"
                color: Qt.rgba(1, 1, 1, 0.95)
                font.pixelSize: Math.round(15 * view.u)
                font.weight: Font.DemiBold
                textFormat: Text.PlainText
            }
            Item {
                id: batt
                anchors.verticalCenter: parent.verticalCenter
                width: Math.round(33 * view.u); height: Math.round(15 * view.u)
                readonly property real bodyW: width - Math.round(3 * view.u)
                readonly property color fillCol: view.batteryCharging ? Qt.rgba(0.30, 0.85, 0.39, 1)
                                                  : (view.batteryPercent <= 20 ? Qt.rgba(1, 0.27, 0.23, 1) : Qt.rgba(1, 1, 1, 0.95))
                Rectangle {
                    id: bBody
                    width: batt.bodyW; height: parent.height
                    radius: Math.round(4.5 * view.u)
                    color: Qt.rgba(1, 1, 1, 0.16)
                    border.width: Math.max(1, Math.round(1.2 * view.u))
                    border.color: Qt.rgba(1, 1, 1, 0.55)
                    Rectangle {
                        x: Math.round(2 * view.u); y: Math.round(2 * view.u)
                        height: parent.height - 2 * Math.round(2 * view.u)
                        width: Math.max(height, (parent.width - 2 * Math.round(2 * view.u)) * Math.max(0, Math.min(100, view.batteryPercent)) / 100)
                        radius: Math.round(2.8 * view.u)
                        color: batt.fillCol
                        Behavior on width { NumberAnimation { duration: 480; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.04, 0, 0.08, 0.137, 0.12, 0.274, 0.173, 0.456, 0.227, 0.639, 0.28, 0.759, 0.347, 0.909, 0.413, 0.974, 0.48, 1.002, 0.56, 1.037, 0.64, 1.026, 0.72, 1.019, 0.813, 1.012, 0.907, 1, 1, 1] } }
                    }
                    Glyph {
                        visible: view.batteryCharging
                        anchors.centerIn: parent
                        width: parent.height * 0.78; height: width
                        d: "M13.4 2.5L5.6 13.2h5.4l-1 8.3 8-11.2h-5.5z"
                        tint: Qt.rgba(0.08, 0.1, 0.12, 0.85)
                        filled: true
                        sw: 0.6
                    }
                }
                Rectangle {
                    x: batt.bodyW + Math.round(0.8 * view.u)
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.round(2.4 * view.u); height: Math.round(5.5 * view.u)
                    radius: width / 2
                    color: Qt.rgba(1, 1, 1, 0.5)
                }
            }
        }
    }

    // =====================================================================
    // Inicio de sesión: avatar, nombre y campo de contraseña
    // =====================================================================
    Item {
        id: login
        width: Math.round(320 * view.u)
        height: avatarWrap.height + nameLabel.height + fieldPill.height + hintLabel.height + Math.round(40 * view.u)
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height - height - Math.round(170 * view.u) + (view.active ? 0 : Math.round(26 * view.u))
        opacity: view.active ? 1 : 0
        visible: opacity > 0.01
        Behavior on y { NumberAnimation { duration: 740; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.04, 0, 0.08, 0.137, 0.12, 0.274, 0.173, 0.456, 0.227, 0.639, 0.28, 0.759, 0.347, 0.909, 0.413, 0.974, 0.48, 1.002, 0.56, 1.037, 0.64, 1.026, 0.72, 1.019, 0.813, 1.012, 0.907, 1, 1, 1] } }
        Behavior on opacity { NumberAnimation { duration: view.active ? 380 : 260; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.32, 0.72, 0, 1, 1, 1] } }

        // --- avatar ---
        Item {
            id: avatarWrap
            width: Math.round(96 * view.u); height: width
            anchors.horizontalCenter: parent.horizontalCenter
            scale: view.active ? 1 : 0.78
            Behavior on scale { NumberAnimation { duration: 620; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.04, 0, 0.08, 0.137, 0.12, 0.274, 0.173, 0.456, 0.227, 0.639, 0.28, 0.759, 0.347, 0.909, 0.413, 0.974, 0.48, 1.002, 0.56, 1.037, 0.64, 1.026, 0.72, 1.019, 0.813, 1.012, 0.907, 1, 1, 1] } }

            Rectangle {
                id: avatarBg
                anchors.fill: parent
                radius: width / 2
                gradient: Gradient {
                    GradientStop { position: 0; color: Qt.rgba(0.62, 0.64, 0.70, 1) }
                    GradientStop { position: 1; color: Qt.rgba(0.40, 0.42, 0.48, 1) }
                }
                border.width: 1
                border.color: view.rim
            }
            Glyph {
                anchors.centerIn: parent
                width: parent.width * 0.6; height: width
                d: view.pPerson
                tint: Qt.rgba(1, 1, 1, 0.82)
                filled: true
                sw: 1.2
                visible: avatarImg.status !== Image.Ready
            }
            Image {
                id: avatarImg
                anchors.fill: parent
                source: view.userImage
                fillMode: Image.PreserveAspectCrop
                sourceSize: Qt.size(width * 2, height * 2)
                smooth: true
                visible: false
                layer.enabled: true
            }
            Rectangle { id: avatarMask; anchors.fill: parent; radius: width / 2; visible: false; layer.enabled: true }
            MultiEffect {
                anchors.fill: parent
                source: avatarImg
                visible: avatarImg.status === Image.Ready
                maskEnabled: true
                maskSource: avatarMask
                maskThresholdMin: 0.5
                maskSpreadAtMin: 1.0
            }
            Rectangle {
                anchors.fill: parent
                radius: width / 2
                color: "transparent"
                border.width: 1
                border.color: view.rim
            }
        }

        Text {
            id: nameLabel
            anchors.top: avatarWrap.bottom
            anchors.topMargin: Math.round(14 * view.u)
            anchors.horizontalCenter: parent.horizontalCenter
            text: view.userName
            color: "white"
            font.pixelSize: Math.round(21 * view.u)
            font.weight: Font.DemiBold
            textFormat: Text.PlainText
        }

        // --- campo de contraseña (píldora de cristal) ---
        Rectangle {
            id: fieldPill
            anchors.top: nameLabel.bottom
            anchors.topMargin: Math.round(14 * view.u)
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.round(262 * view.u)
            height: Math.round(42 * view.u)
            radius: height / 2
            color: pass.activeFocus ? Qt.rgba(1, 1, 1, 0.24) : view.glass
            border.width: 1
            border.color: pass.activeFocus ? Qt.rgba(1, 1, 1, 0.42) : view.rim
            Behavior on color { ColorAnimation { duration: 180 } }
            Behavior on border.color { ColorAnimation { duration: 180 } }
            scale: pass.activeFocus ? 1.0 : 0.985
            Behavior on scale { NumberAnimation { duration: 260; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.04, 0, 0.08, 0.222, 0.12, 0.422, 0.173, 0.688, 0.227, 0.909, 0.28, 1.006, 0.347, 1.128, 0.413, 1.1, 0.48, 1.07, 0.56, 1.034, 0.64, 1, 0.72, 0.993, 0.813, 0.986, 0.907, 1, 1, 1] } }

            TextInput {
                id: pass
                anchors.left: parent.left
                anchors.right: goBtn.left
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: Math.round(18 * view.u)
                anchors.rightMargin: Math.round(6 * view.u)
                echoMode: TextInput.Password
                passwordCharacter: "•"
                passwordMaskDelay: 0
                color: "white"
                selectionColor: Qt.rgba(1, 1, 1, 0.35)
                selectedTextColor: "white"
                font.pixelSize: Math.round(17 * view.u)
                font.letterSpacing: text.length > 0 ? 2 * view.u : 0
                clip: true
                focus: true
                enabled: !view.busy
                inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
                cursorVisible: activeFocus && view.active
                onAccepted: if (view.active && text.length > 0) view.submit(text)

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: pass.text.length === 0
                    text: view.tr("Introducir contraseña", "Enter Password")
                    color: Qt.rgba(1, 1, 1, 0.62)
                    font.pixelSize: pass.font.pixelSize
                }
            }

            // botón de enviar (aparece al escribir)
            Rectangle {
                id: goBtn
                width: parent.height - Math.round(10 * view.u); height: width
                radius: width / 2
                anchors.right: parent.right
                anchors.rightMargin: Math.round(5 * view.u)
                anchors.verticalCenter: parent.verticalCenter
                color: goMouse.pressed ? Qt.rgba(1, 1, 1, 0.5) : Qt.rgba(1, 1, 1, 0.30)
                opacity: pass.text.length > 0 ? 1 : 0
                scale: pass.text.length > 0 ? 1 : 0.5
                Behavior on opacity { NumberAnimation { duration: 180 } }
                Behavior on scale { NumberAnimation { duration: 280; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.04, 0, 0.08, 0.222, 0.12, 0.422, 0.173, 0.688, 0.227, 0.909, 0.28, 1.006, 0.347, 1.128, 0.413, 1.1, 0.48, 1.07, 0.56, 1.034, 0.64, 1, 0.72, 0.993, 0.813, 0.986, 0.907, 1, 1, 1] } }
                Behavior on color { ColorAnimation { duration: 120 } }
                Glyph {
                    anchors.centerIn: parent
                    width: parent.width * 0.52; height: width
                    d: view.pArrow
                    tint: "white"
                    sw: 2.4
                }
                MouseArea {
                    id: goMouse
                    anchors.fill: parent
                    enabled: pass.text.length > 0
                    onClicked: view.submit(pass.text)
                }
            }
        }

        // --- mensaje / pista ---
        Text {
            id: hintLabel
            anchors.top: fieldPill.bottom
            anchors.topMargin: Math.round(14 * view.u)
            anchors.horizontalCenter: parent.horizontalCenter
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            maximumLineCount: 3
            elide: Text.ElideRight
            textFormat: Text.PlainText
            font.pixelSize: Math.round(14 * view.u)
            color: view.notification.length > 0 ? Qt.rgba(1, 1, 1, 0.96) : Qt.rgba(1, 1, 1, 0.62)
            font.weight: view.notification.length > 0 ? Font.DemiBold : Font.Normal
            text: view.notification.length > 0 ? view.notification
                  : (view.hasFingerprint ? view.tr("Toca el lector de huellas o introduce la contraseña", "Touch the fingerprint reader or enter your password")
                                         : view.tr("Introduce la contraseña para desbloquear", "Enter your password to unlock"))
            Behavior on color { ColorAnimation { duration: 200 } }
        }
    }

    // =====================================================================
    // Acciones (abajo): suspender, hibernar, cambiar de usuario
    // =====================================================================
    Row {
        id: actions
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Math.round(46 * view.u)
        spacing: Math.round(34 * view.u)
        opacity: view.active ? 1 : 0
        visible: opacity > 0.01
        transform: Translate { y: view.active ? 0 : Math.round(18 * view.u); Behavior on y { NumberAnimation { duration: 740; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.04, 0, 0.08, 0.137, 0.12, 0.274, 0.173, 0.456, 0.227, 0.639, 0.28, 0.759, 0.347, 0.909, 0.413, 0.974, 0.48, 1.002, 0.56, 1.037, 0.64, 1.026, 0.72, 1.019, 0.813, 1.012, 0.907, 1, 1, 1] } } }
        Behavior on opacity { NumberAnimation { duration: view.active ? 420 : 240 } }

        Action { v: view; visible: view.canSuspend; label: view.tr("Suspender", "Sleep"); icon: view.pMoon; onClicked: view.suspendClicked() }
        Action { v: view; visible: view.canHibernate; label: view.tr("Hibernar", "Hibernate"); icon: view.pSnow; onClicked: view.hibernateClicked() }
        Action { v: view; visible: view.canSwitchUser; label: view.tr("Cambiar de usuario", "Switch User"); icon: view.pUsers; onClicked: view.switchUserClicked() }
    }

    component Action: Item {
        id: act
        property var v
        property string label
        property string icon
        signal clicked()
        width: Math.round(96 * v.u)
        height: Math.round(46 * v.u) + lbl.height + Math.round(8 * v.u)

        Rectangle {
            id: circ
            width: Math.round(46 * v.u); height: width; radius: width / 2
            anchors.horizontalCenter: parent.horizontalCenter
            color: am.pressed ? Qt.rgba(1, 1, 1, 0.36) : (am.containsMouse ? v.glassHi : v.glass)
            border.width: 1
            border.color: v.rim
            scale: am.pressed ? 0.92 : (am.containsMouse ? 1.08 : 1)
            Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.04, 0, 0.08, 0.222, 0.12, 0.422, 0.173, 0.688, 0.227, 0.909, 0.28, 1.006, 0.347, 1.128, 0.413, 1.1, 0.48, 1.07, 0.56, 1.034, 0.64, 1, 0.72, 0.993, 0.813, 0.986, 0.907, 1, 1, 1] } }
            Behavior on color { ColorAnimation { duration: 140 } }
            Glyph {
                anchors.centerIn: parent
                width: parent.width * 0.5; height: width
                d: act.icon
                tint: "white"
                sw: 1.9
            }
        }
        Text {
            id: lbl
            anchors.top: circ.bottom
            anchors.topMargin: Math.round(8 * v.u)
            anchors.horizontalCenter: parent.horizontalCenter
            text: act.label
            color: Qt.rgba(1, 1, 1, 0.85)
            font.pixelSize: Math.round(13 * v.u)
            font.weight: Font.Medium
            textFormat: Text.PlainText
        }
        MouseArea { id: am; anchors.fill: parent; hoverEnabled: true; onClicked: act.clicked() }
    }

    component ClockTexts: Item {
        id: ct
        property var v
        property color col: "white"
        width: v.width
        height: dateT.height + timeRow.height - Math.round(14 * v.u)
        Text {
            id: dateT
            anchors.horizontalCenter: parent.horizontalCenter
            text: ct.v.dateText
            color: ct.col
            font.pixelSize: Math.round(28 * ct.v.u)
            font.weight: Font.DemiBold
            textFormat: Text.PlainText
            renderType: Text.NativeRendering
        }
        Row {
            id: timeRow
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: dateT.bottom
            anchors.topMargin: -Math.round(14 * ct.v.u)
            spacing: Math.round(8 * ct.v.u)
            Text {
                id: timeT
                text: ct.v.timeText
                color: ct.col
                font.pixelSize: Math.round(172 * ct.v.u)
                font.weight: Font.Bold
                font.letterSpacing: -4 * ct.v.u
                font.features: { "tnum": 1 }
                textFormat: Text.PlainText
                renderType: Text.NativeRendering
            }
            Text {
                visible: ct.v.ampmText.length > 0
                anchors.bottom: parent.bottom
                anchors.bottomMargin: Math.round(34 * ct.v.u)
                text: ct.v.ampmText
                color: ct.col
                font.pixelSize: Math.round(46 * ct.v.u)
                font.weight: Font.DemiBold
                textFormat: Text.PlainText
                renderType: Text.NativeRendering
            }
        }
    }

    component Glyph: Item {
        id: gl
        property string d
        property color tint: "white"
        property real sw: 1.9
        property bool filled: false
        Shape {
            width: 24; height: 24
            scale: gl.width / 24
            transformOrigin: Item.TopLeft
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: gl.tint
                strokeWidth: gl.sw
                fillColor: gl.filled ? gl.tint : "transparent"
                capStyle: ShapePath.RoundCap
                joinStyle: ShapePath.RoundJoin
                PathSvg { path: gl.d }
            }
        }
    }
}
