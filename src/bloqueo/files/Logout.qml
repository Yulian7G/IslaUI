/*
 * Menú de apagado de IslaUI: el mar al amanecer y botones de cristal.
 * Sustituye contents/logout/Logout.qml del paquete Look-and-Feel activo.
 * Contrato de ksmserver-logout-greeter: señales logoutRequested, haltRequested,
 * rebootRequested, suspendRequested(int), cancelRequested; contexto: maysd, canLogout, spdMethods.
 */
import QtCore
import QtQuick
import QtQuick.Shapes
import org.kde.plasma.plasma5support as P5Support
import org.kde.plasma.private.sessions
import "despedida.js" as Compartido

Item {
    id: root

    signal logoutRequested()
    signal haltRequested()
    signal suspendRequested(int spdMethod)
    signal rebootRequested()
    signal rebootRequested2(int opt)
    signal cancelRequested()
    signal lockScreenRequested()
    signal haltUpdateRequested()
    signal rebootUpdateRequested()
    signal cancelSoftwareUpdateRequested()

    // propiedades del contexto (con valores por defecto si no existen, p. ej. en pruebas)
    readonly property bool okShutdown: typeof maysd !== "undefined" ? maysd : true
    readonly property bool okLogout: typeof canLogout !== "undefined" ? canLogout : true
    readonly property bool okSuspend: typeof spdMethods !== "undefined" ? !!spdMethods.SuspendState : true
    readonly property bool es: Qt.locale().name.indexOf("es") === 0
    readonly property real u: Math.max(0.55, Math.min(width / 1440, height / 900))

    // progreso del deslizador activo (0..1): oscurece el fondo y desvanece el resto
    readonly property real slide: Math.max(powerPill.progress, restartPill.progress)
    property bool leaving: false
    function finish(sig) {
        if (leaving) return;
        leaving = true;
        pending = sig;
        // al salir de verdad, despedida; en lo demás, el menú solo se cierra
        if (sig === "halt" || sig === "reboot" || sig === "logout") despedida.empezar(sig);
        else closeAnim.start();
    }
    property string pending: ""
    function fire() {
        switch (pending) {
        case "halt": haltRequested(); break;
        case "reboot": rebootRequested(); break;
        case "logout": logoutRequested(); break;
        case "suspend": suspendRequested(2); break;
        case "switch": sm.switchUser(); cancelRequested(); break;
        case "lock": lockScreenRequested(); break;
        default: cancelRequested();
        }
    }

    SessionManagement { id: sm }

    focus: true
    Keys.onEscapePressed: finish("cancel")

    // ---- fondo: amanecer y mar en movimiento (las imágenes son las de la pantalla de inicio) ----
    readonly property string imagenes: StandardPaths.writableLocation(StandardPaths.GenericDataLocation) + "/islaui/arranque/images/"
    Rectangle {
        id: dim
        anchors.fill: parent
        color: "#080912"
        opacity: 0
        clip: true

        readonly property real k: Math.max(width / 1600, height / 1000)
        readonly property real horizonte: height / 2 + 112 * k
        property real fase: 0
        NumberAnimation on fase { from: 0; to: 2 * Math.PI; duration: 8000; loops: Animation.Infinite; running: !despedida.visible }

        Item {
            id: escena
            anchors.fill: parent
            Rectangle { anchors.fill: parent; color: "#080912" }
            Image { anchors.fill: parent; source: root.imagenes + "fondo.jpg"; fillMode: Image.PreserveAspectCrop }
            ShaderEffect {
                y: dim.horizonte
                width: parent.width; height: parent.height - y
                visible: height > 0
                property real fase: dim.fase
                property real proporcion: height > 0 ? width / height : 1
                fragmentShader: root.imagenes + "mar.frag.qsb"
            }
        }
        ShaderEffectSource {      // copia pequeña del fondo: es lo que desenfocan los botones
            id: copia
            sourceItem: escena
            textureSize: Qt.size(Math.max(1, dim.width / 4), Math.max(1, dim.height / 4))
            visible: false
            smooth: true
        }
        MouseArea { anchors.fill: parent; onClicked: root.finish("cancel") }
    }

    Rectangle {      // oscurecimiento extra mientras se desliza
        anchors.fill: parent
        color: "#06070d"
        opacity: root.slide * 0.85
    }

    // ---- contenido ----
    Item {
        id: content
        anchors.fill: parent
        opacity: 0
        scale: 1.04

        Column {
            anchors.centerIn: parent
            anchors.verticalCenterOffset: -Math.round(70 * root.u)
            spacing: Math.round(26 * root.u)

            SlidePill {
                id: powerPill
                fade: restartPill.progress
                enabled: root.okShutdown
                big: true
                label: root.es ? "desliza para apagar" : "slide to power off"
                d: "M12 3v8 M7.3 6.2a7.5 7.5 0 1 0 9.4 0"
                onActivated: root.finish("halt")
            }
            SlidePill {
                id: restartPill
                fade: powerPill.progress
                visible: root.okShutdown
                enabled: root.okShutdown
                label: root.es ? "desliza para reiniciar" : "slide to restart"
                d: "M20 12a8 8 0 1 1-2.6-5.9 M20 4v4.5h-4.5"
                onActivated: root.finish("reboot")
            }
        }

        // botones inferiores
        Row {
            opacity: Math.max(0, 1 - root.slide * 1.25)
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: Math.round(80 * root.u)
            spacing: Math.round(34 * root.u)

            GlassButton {
                label: root.es ? "Bloquear pantalla" : "Lock Screen"
                d: "M7 11V8a5 5 0 0 1 10 0v3 M5.5 11h13a1.5 1.5 0 0 1 1.5 1.5v7a1.5 1.5 0 0 1-1.5 1.5h-13A1.5 1.5 0 0 1 4 19.5v-7A1.5 1.5 0 0 1 5.5 11z"
                onActivated: { root.finish("lock") }
            }
            GlassButton {
                visible: root.okSuspend
                label: root.es ? "Suspender" : "Sleep"
                d: "M20 14.5A8.5 8.5 0 1 1 9.5 4a6.8 6.8 0 0 0 10.5 10.5z"
                onActivated: root.finish("suspend")
            }
            GlassButton {
                visible: sm.canSwitchUser
                label: root.es ? "Cambiar de usuario" : "Switch User"
                d: "M9 11a3.2 3.2 0 1 0 0-6.4 3.2 3.2 0 0 0 0 6.4z M3 20c0-3.3 2.7-5.5 6-5.5s6 2.2 6 5.5 M16.5 5.2a3.2 3.2 0 0 1 0 5.8 M18 14.8c1.9.6 3 2.4 3 5.2"
                onActivated: root.finish("switch")
            }
            GlassButton {
                visible: root.okLogout
                label: root.es ? "Cerrar sesión" : "Log Out"
                d: "M9 4H5v16h4 M16 8l4 4-4 4 M20 12H9"
                onActivated: root.finish("logout")
            }
        }

        // cancelar (X) arriba a la derecha
        Item {
            id: closeBtn
            opacity: Math.max(0, 1 - root.slide * 1.25)
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.topMargin: Math.round(34 * root.u)
            anchors.rightMargin: Math.round(40 * root.u)
            width: Math.round(64 * root.u); height: width
            Glass {
                anchors.fill: parent
                hot: closeMa.pressed ? 2 : (closeMa.containsMouse ? 1 : 0)
            }
            Glyph { anchors.centerIn: parent; width: parent.width * 0.38; height: width; d: "M6 6l12 12 M18 6L6 18"; sw: 2.4 }
            MouseArea { id: closeMa; anchors.fill: parent; hoverEnabled: true; onClicked: root.finish("cancel") }
        }
    }

    // ---- despedida: dice lo que está pasando, con una animación para cada caso ----
    P5Support.DataSource {
        id: orden
        engine: "executable"
        onNewData: source => disconnectSource(source)
    }
    // las ventanas de los otros monitores se enteran por aquí
    Timer { interval: 60; repeat: true; running: !despedida.visible; onTriggered: if (Compartido.motivo) despedida.mostrar(Compartido.motivo) }

    Adios {
        id: despedida
        anchors.fill: parent
        visible: false
        opacity: 0
        imagenes: root.imagenes

        function mostrar(sig) {
            motivo = sig;
            t0 = Compartido.t0;
            visible = true;
            entrada.start();
        }
        function empezar(sig) {                        // solo la ventana donde se eligió
            Compartido.t0 = Date.now();
            Compartido.motivo = sig;
            mostrar(sig);
            var datos = decodeURIComponent(StandardPaths.writableLocation(StandardPaths.GenericDataLocation).toString().replace("file://", ""))
                        .replace(/'/g, "'\\''") + "/islaui/arranque/";
            var bin = datos + "islaui-arranque", ogg = datos + "cierre.ogg";
            // la copia que se queda debajo: cuando Plasma cierre este menú, la pantalla no cambia
            orden.connectSource("[ -x '" + bin + "' ] && systemd-run --user --collect --quiet --slice=session.slice "
                + "--property=Before=plasma-kwin_wayland.service '" + bin + "' despedida " + sig + " " + Compartido.t0
                + " '" + Qt.application.font.family.replace(/'/g, "") + "'");
            // suena salvo que en los ajustes se haya elegido el de Plasma o ninguno
            orden.connectSource("grep -qE '\"sonidoInicio\" *: *\"(plasma|no)\"' \"${XDG_CONFIG_HOME:-$HOME/.config}/islaui/ajustes.json\" 2>/dev/null || "
                + "{ p=$(command -v pw-play || command -v paplay); [ -n \"$p\" ] && [ -f '" + ogg + "' ] && "
                + "systemd-run --user --collect --quiet --slice=session.slice \"$p\" '" + ogg + "'; }");
            salir.start();
        }
        // primero la animación entera y después se cierra
        Timer { id: salir; interval: 2800; onTriggered: root.fire() }
        MouseArea { anchors.fill: parent; cursorShape: Qt.BlankCursor }      // ya no hay nada que tocar
        NumberAnimation { id: entrada; target: despedida; property: "opacity"; to: 1; duration: 220; easing.type: Easing.OutCubic }
    }

    // ---- animaciones de entrada / salida ----
    ParallelAnimation {
        running: true
        NumberAnimation { target: dim; property: "opacity"; to: 1; duration: 350; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.32, 0.72, 0, 1, 1, 1] }
        NumberAnimation { target: content; property: "opacity"; to: 1; duration: 380; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.32, 0.72, 0, 1, 1, 1] }
        NumberAnimation { target: content; property: "scale"; to: 1; duration: 620; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.04, 0, 0.08, 0.137, 0.12, 0.274, 0.173, 0.456, 0.227, 0.639, 0.28, 0.759, 0.347, 0.909, 0.413, 0.974, 0.48, 1.002, 0.56, 1.037, 0.64, 1.026, 0.72, 1.019, 0.813, 1.012, 0.907, 1, 1, 1] }
    }
    SequentialAnimation {
        id: closeAnim
        ParallelAnimation {
            NumberAnimation { target: dim; property: "opacity"; to: 0; duration: 260; easing.type: Easing.InCubic }
            NumberAnimation { target: content; property: "opacity"; to: 0; duration: 220; easing.type: Easing.InCubic }
            NumberAnimation { target: content; property: "scale"; to: 0.97; duration: 260; easing.type: Easing.InCubic }
        }
        ScriptAction { script: root.fire() }
    }

    // =====================================================================
    component SlidePill: Item {
        id: sp
        property string label
        property string d
        property bool big: false
        property real fade: 0
        signal activated()
        anchors.horizontalCenter: parent ? parent.horizontalCenter : undefined
        width: Math.round(640 * root.u)
        height: Math.round((big ? 100 : 86) * root.u)
        opacity: (enabled ? 1 : 0.4) * Math.max(0, 1 - fade * 1.25)
        readonly property real pad: Math.round(6 * root.u)
        readonly property real knobSize: height - 2 * pad
        readonly property real travel: width - knobSize - 2 * pad
        readonly property real progress: Math.max(0, Math.min(1, (knob.x - pad) / travel))
        property bool fired: false

        function go() {
            if (fired || root.leaving) return;
            fired = true;
            knob.x = pad + travel;
            sp.activated();
        }

        Glass { anchors.fill: parent }
        
        // texto con destello que recorre de izquierda a derecha
        Item {
            id: textArea
            x: sp.pad + sp.knobSize
            width: sp.width - x - sp.pad
            height: parent.height
            opacity: Math.max(0, 1 - sp.progress * 1.8)
            Text {
                id: base
                anchors.centerIn: parent
                text: sp.label
                font.pixelSize: Math.round((sp.big ? 32 : 28) * root.u)
                font.weight: Font.Light
                color: "#dcd8f6"
                textFormat: Text.PlainText
            }
            Item {
                id: shine
                height: parent.height
                width: Math.round(90 * root.u)
                clip: true
                visible: !root.leaving
                NumberAnimation on x {
                    from: base.x - shine.width; to: base.x + base.width
                    duration: 2600; loops: Animation.Infinite
                    running: !root.leaving
                }
                Text {
                    x: base.x - shine.x
                    y: base.y
                    text: sp.label
                    font: base.font
                    color: "white"
                    textFormat: Text.PlainText
                }
            }
        }

        // perilla
        Item {
            id: knob
            x: sp.pad; y: sp.pad
            width: sp.knobSize; height: sp.knobSize
            Glass { anchors.fill: parent; hot: drag.active ? 2 : 1 }
            Behavior on x {
                enabled: !drag.active
                NumberAnimation { duration: 380; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.04, 0, 0.08, 0.137, 0.12, 0.274, 0.173, 0.456, 0.227, 0.639, 0.28, 0.759, 0.347, 0.909, 0.413, 0.974, 0.48, 1.002, 0.56, 1.037, 0.64, 1.026, 0.72, 1.019, 0.813, 1.012, 0.907, 1, 1, 1] }
            }
            Glyph {
                anchors.centerIn: parent
                width: parent.width * 0.44; height: width
                d: sp.d
                sw: 2.1
            }
            DragHandler {
                id: drag
                enabled: sp.enabled && !root.leaving && !sp.fired
                target: knob
                xAxis.minimum: sp.pad
                xAxis.maximum: sp.pad + sp.travel
                yAxis.enabled: false
                onActiveChanged: {
                    if (!active) {
                        if (sp.progress > 0.9) sp.go();
                        else knob.x = sp.pad;
                    }
                }
            }
        }
    }

    // Cristal esmerilado: desenfoca el mar que tiene detrás (diseno/vidrio.frag)
    component Glass: Item {
        id: gs
        property int hot: 0          // 0 normal, 1 hover, 2 pulsado
        property point donde: Qt.point(0, 0)
        property real escala: 1
        FrameAnimation {             // sigue al botón mientras entra el menú o se desliza
            running: gs.visible && !despedida.visible
            onTriggered: {
                var p = gs.mapToItem(dim, 0, 0), q = gs.mapToItem(dim, gs.width, 0)
                gs.donde = p
                gs.escala = gs.width > 0 ? (q.x - p.x) / gs.width : 1
            }
        }
        ShaderEffect {
            id: efecto
            anchors.fill: parent
            property var fondo: copia
            property point origen: Qt.point(gs.donde.x / Math.max(1, dim.width), gs.donde.y / Math.max(1, dim.height))
            property point parte: Qt.point(gs.width * gs.escala / Math.max(1, dim.width), gs.height * gs.escala / Math.max(1, dim.height))
            property point radio: Qt.point(34 * root.u / Math.max(1, dim.width), 34 * root.u / Math.max(1, dim.height))
            property point tam: Qt.point(gs.width, gs.height)
            property real estado: gs.hot
            fragmentShader: root.imagenes + "vidrio.frag.qsb"
        }
        Rectangle {                  // sin las imágenes de inicio instaladas, un cristal liso
            anchors.fill: parent
            visible: efecto.status === ShaderEffect.Error
            radius: height / 2
            color: gs.hot ? "#3dcdb8ff" : "#22cdb8ff"
            border.width: 1; border.color: "#88cdb8ff"
        }
    }

    component GlassButton: Item {
        id: gb
        property string label
        property string d
        signal activated()
        width: Math.round(150 * root.u)
        height: circle.height + lbl.height + Math.round(16 * root.u)
        Item {
            id: circle
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.round(92 * root.u); height: width
            scale: gbm.pressed ? 0.93 : 1
            Behavior on scale { NumberAnimation { duration: 120 } }
            Glass { anchors.fill: parent; hot: gbm.pressed ? 2 : (gbm.containsMouse ? 1 : 0) }
            Glyph { anchors.centerIn: parent; width: parent.width * 0.40; height: width; d: gb.d; sw: 2 }
        }
        Text {
            id: lbl
            anchors.top: circle.bottom
            anchors.topMargin: Math.round(16 * root.u)
            anchors.horizontalCenter: parent.horizontalCenter
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            text: gb.label
            color: Qt.rgba(1, 1, 1, 0.92)
            font.pixelSize: Math.round(19 * root.u)
            font.weight: Font.Medium
            textFormat: Text.PlainText
        }
        MouseArea { id: gbm; anchors.fill: parent; hoverEnabled: true; enabled: !root.leaving; onClicked: gb.activated() }
    }

    component Glyph: Item {
        id: gl
        property string d
        property color tint: "white"
        property real sw: 1.9
        Shape {
            width: 24; height: 24
            scale: gl.width / 24
            transformOrigin: Item.TopLeft
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: gl.tint
                strokeWidth: gl.sw
                fillColor: "transparent"
                capStyle: ShapePath.RoundCap
                joinStyle: ShapePath.RoundJoin
                PathSvg { path: gl.d }
            }
        }
    }
}
