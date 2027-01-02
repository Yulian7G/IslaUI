// El menú de IslaUI dentro de una ventana: fichas de la app arriba, tarjetas y submenús que se deslizan.
// Es el mismo dibujo que el menú del escritorio (src/menu/menu.cpp).
//   menu.abrir(x, y, fichas, grupos)     x, y en coordenadas de este elemento (que llena la ventana)
//   fichas: [{ t, g, c, f, activo }]     grupos: [[{ t, f, atajo, marcado, activo, sub: grupos }]]
import QtQuick
import QtQuick.Effects
import QtQuick.Shapes

Item {
    id: menu
    anchors.fill: parent
    z: 1000
    visible: abierto || caja.opacity > 0.01

    property bool oscuro: true
    property color tinta: oscuro ? "#f2f2f4" : "#1d1d1f"
    property Item detras: null          // el contenido de la ventana: se ve desenfocado a través del menú
    property color fondo: !detras ? (oscuro ? "#fa1f1f24" : "#fcf7f7fa") : (oscuro ? "#4d1f1f24" : "#5cf7f7fa")
    property bool abierto: false
    property bool toma: true            // false: el campo de texto de debajo conserva el foco
    property var fichas: []
    property var pila: []               // [{ titulo, grupos }]
    readonly property var pagina: pila.length ? pila[pila.length - 1] : ({ titulo: "", grupos: [] })

    readonly property var glifos: ({
        "cortar": "M6 4a2.5 2.5 0 1 0 0 5 2.5 2.5 0 0 0 0-5zM6 15a2.5 2.5 0 1 0 0 5 2.5 2.5 0 0 0 0-5zM8 8l11 9M8 16L19 7",
        "copiar": "M9 9h11v11H9zM5 15H4V4h11v1",
        "pegar": "M9 4h6v3H9zM9 5.5H6v15h12v-15h-3M9 12h6M9 16h4",
        "todo": "M4 8V4h4M16 4h4v4M20 16v4h-4M8 20H4v-4M8 12h8",
        "mas": "M12 5v14M5 12h14",
        "nota": "M6 3h9l4 4v14H6zM15 3v4h4M9 13h7M9 17h5",
        "play": "M8 5l11 7-11 7z",
        "cola": "M4 6h12M4 11h12M4 16h7M17 13v7M13.5 16.5h7",
        "siguiente": "M5 6l9 6-9 6zM18 6v12",
        "corazon": "M12 20C5 15 3 11.5 3 8.5a4.5 4.5 0 0 1 9-1 4.500 4.500 0 0 1 9 1c0 3-2 6.500-9 11.500z",
        "aleatorio": "M4 7h3l9 10h4M4 17h3l9-10h4M17.500 4.500L20 7l-2.500 2.500M17.500 14.500L20 17l-2.500 2.500",
        "alarma": "M12 6a7.500 7.500 0 1 0 0 15 7.500 7.500 0 0 0 0-15zM12 9.500v4l2.500 1.500M4 6l3-2.500M20 6l-3-2.500",
        "temporizador": "M7 3h10M7 21h10M8 3c0 5 3 6 4 9 1-3 4-4 4-9M8 21c0-5 3-6 4-9 1 3 4 4 4 9",
        "cronometro": "M12 7a7 7 0 1 0 0 14 7 7 0 0 0 0-14zM12 14V10M10 3h4M12 3v4",
        "mundo": "M12 3a9 9 0 1 0 0 18 9 9 0 0 0 0-18zM3 12h18M12 3c3 3 3 15 0 18M12 3c-3 3-3 15 0 18",
        "estrella": "M12 3.500l2.600 5.400 5.900.800-4.300 4.100 1.100 5.900L12 16.800l-5.300 2.900 1.100-5.900-4.300-4.100 5.900-.800z",
        "enviar": "M12 4v11M8 8l4-4 4 4M5 13v7h14v-7",
        "basura": "M4 7h16M10 7V4h4v3M6 7l1 13h10l1-13M10 11v5M14 11v5",
        "abrir": "M4 8V5h6l2 2h8v12H4zM4 11h16",
        "info": "M12 3a9 9 0 1 0 0 18 9 9 0 0 0 0-18zM12 11v5.500M12 7.600v.100",
        "actualizar": "M20 11a8 8 0 1 0-2 6M20 5v6h-6",
        "wifi": "M3 9c5-5 13-5 18 0M6.500 13c3-3 8-3 11 0M10 16.500c1.200-1 2.800-1 4 0M12 19.500v.100",
        "paleta": "M12 3a9 9 0 1 0 0 18c2 0 1-2 2-3s7 1 7-6-4-9-9-9zM7.500 11v.100M10 7.500v.100M14.500 7.500v.100",
        "imagen": "M4 5h16v14H4zM4 16l5-5 4 4 3-3 4 4M15.500 9v.100",
        "buscar": "M10.500 4a6.500 6.500 0 1 0 0 13 6.500 6.500 0 0 0 0-13zM15.500 15.500L20 20",
        "video": "M4 6h11v12H4zM15 10l5-3v10l-5-3z",
        "marcar": "M4 12l5 5L20 6"
    })

    function abrir(x, y, f, g) {
        fichas = f
        pila = [{ titulo: "", grupos: limpiar(g) }]
        lista.contentY = 0
        abierto = true
        caja.pideX = x; caja.pideY = y
        caja.colocar()
        entrada.restart()
        if (toma) forceActiveFocus()
    }
    function cerrar() { abierto = false }
    function limpiar(g) {
        return g.map(function (grupo) { return grupo.filter(function (a) { return !!a && a.visible !== false }) })
                .filter(function (grupo) { return grupo.length > 0 })
    }
    function elegir(a) {
        if (a.activo === false) return
        if (a.sub) {
            lista.contentY = 0
            pila = pila.concat([{ titulo: a.t, grupos: limpiar(a.sub) }])
            desliz.sentido = 1; desliz.restart()
            return
        }
        cerrar()
        // con el menú ya cerrado: así lo que abra la acción no queda debajo
        if (a.f) Qt.callLater(a.f)
    }
    function volver() {
        lista.contentY = 0
        pila = pila.slice(0, -1)
        desliz.sentido = -1; desliz.restart()
    }

    focus: abierto && toma
    Keys.onEscapePressed: pila.length > 1 ? volver() : cerrar()
    Shortcut { sequence: "Escape"; enabled: menu.abierto; onActivated: menu.pila.length > 1 ? menu.volver() : menu.cerrar() }

    MouseArea {
        anchors.fill: parent
        enabled: menu.abierto
        acceptedButtons: Qt.AllButtons
        hoverEnabled: true
        onPressed: menu.cerrar()
        onWheel: (w) => w.accepted = true
    }

    component Glifo: Shape {
        property string nombre: ""
        property color color: "white"
        width: 24; height: 24
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: color; strokeWidth: 1.9; fillColor: "transparent"
            capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin
            PathSvg { path: menu.glifos[nombre] || "" }
        }
    }

    // La ventana es de cristal, así que dibujar el desenfoque encima no basta: lo nítido se seguiría leyendo
    // detrás. Mientras el menú está abierto se redibuja el contenido con un hueco justo donde va, y en el
    // hueco queda solo la copia desenfocada.
    Item {
        anchors.fill: parent
        visible: menu.visible && !!menu.detras
        ShaderEffectSource {
            id: copia
            readonly property point donde: menu.visible && menu.detras ? menu.mapFromItem(menu.detras, 0, 0) : Qt.point(0, 0)
            x: donde.x; y: donde.y
            width: menu.detras ? menu.detras.width : 0; height: menu.detras ? menu.detras.height : 0
            sourceItem: menu.visible ? menu.detras : null
            hideSource: menu.visible
            visible: false
        }
        Item {
            id: forma
            x: copia.x; y: copia.y; width: copia.width; height: copia.height
            visible: false
            layer.enabled: true
            Rectangle { x: cristal.x - copia.x; y: cristal.y - copia.y; width: cristal.width; height: cristal.height; radius: cristal.radio; color: "black" }
        }
        MultiEffect {
            x: copia.x; y: copia.y; width: copia.width; height: copia.height
            source: copia
            autoPaddingEnabled: false
            maskEnabled: true; maskInverted: true; maskSource: forma
            maskThresholdMin: 0.5; maskSpreadAtMin: 1
        }
    }

    // cristal: lo que hay debajo, desenfocado y recortado, y encima el tinte. No va dentro de la caja que se
    // escala: sigue su tamaño en cada cuadro, para que lo desenfocado sea justo lo que queda detrás, y se
    // mantiene entero mientras ella crece o se encoge (medio transparente, el fondo se ve nítido)
    Item {
        id: cristal
        readonly property real ox: Math.max(0, Math.min(caja.width, caja.pideX - caja.x))
        readonly property real oy: Math.max(0, Math.min(caja.height, caja.pideY - caja.y))
        readonly property real radio: caja.radius * caja.talla
        x: caja.x + ox * (1 - caja.talla); y: caja.y + oy * (1 - caja.talla)
        width: caja.width * caja.talla; height: caja.height * caja.talla
        opacity: caja.opacity
        ShaderEffectSource {
            id: debajo
            anchors.fill: parent; visible: false
            sourceItem: menu.visible ? menu.detras : null
            sourceRect: {
                var x = cristal.x, y = cristal.y          // se vuelve a calcular al moverse
                if (!sourceItem) return Qt.rect(0, 0, 0, 0)
                var p = menu.mapToItem(sourceItem, x, y)
                return Qt.rect(p.x, p.y, cristal.width, cristal.height)
            }
        }
        Rectangle { id: recorte; anchors.fill: parent; radius: cristal.radio; visible: false; layer.enabled: true }
        MultiEffect {
            anchors.fill: parent
            visible: !!menu.detras
            source: debajo
            autoPaddingEnabled: false
            blurEnabled: true; blur: 1; blurMax: 64; blurMultiplier: 1.0
            saturation: 0.3
            maskEnabled: true; maskSource: recorte
            maskThresholdMin: 0.5; maskSpreadAtMin: 1
        }
        Rectangle { anchors.fill: parent; radius: cristal.radio; color: menu.fondo; border.width: 1; border.color: Qt.alpha(menu.tinta, 0.18) }
    }

    Rectangle {
        id: caja
        property real pideX: 0
        property real pideY: 0
        readonly property real arriba: menu.fichas.length ? 88 : 8
        // el tamaño lo fija la primera página: un submenú largo se desplaza
        property real alto: 100
        function colocar() {
            alto = Math.min(menu.height - 16, arriba + medir(menu.pila[0].grupos))
            x = Math.max(8, Math.min(menu.width - width - 8, pideX))
            y = Math.max(8, Math.min(menu.height - alto - 8, pideY))
        }
        function medir(g) { return g.reduce(function (s, grupo) { return s + grupo.length * 32 + 8 + 8 }, 0) }
        width: Math.min(316, menu.width - 16)
        height: alto
        radius: 20
        color: "transparent"
        clip: true
        // crece desde donde se pulsó, con un rebote corto, y al cerrarse se recoge hacia el mismo sitio
        opacity: 0
        property real talla: 0.72
        transform: Scale {
            origin.x: Math.max(0, Math.min(caja.width, caja.pideX - caja.x))
            origin.y: Math.max(0, Math.min(caja.height, caja.pideY - caja.y))
            xScale: caja.talla; yScale: caja.talla
        }
        states: State {
            name: "abierto"; when: menu.abierto
            PropertyChanges { caja.opacity: 1; caja.talla: 1 }
        }
        transitions: [
            Transition {
                to: "abierto"
                NumberAnimation { property: "opacity"; duration: 70 }
                NumberAnimation { property: "talla"; duration: 340; easing.type: Easing.OutBack; easing.overshoot: 1.3 }
            },
            Transition {
                from: "abierto"
                SequentialAnimation { PauseAnimation { duration: 90 } NumberAnimation { property: "opacity"; duration: 70 } }
                NumberAnimation { property: "talla"; duration: 160; easing.type: Easing.InCubic }
            }
        ]
        NumberAnimation { id: entrada; target: caja; property: "avance"; from: 0; to: 1; duration: 420 }
        property real avance: 1
        function llegada(y) {
            var t = Math.max(0, Math.min(1, (avance - y / 900) / 0.55)) - 1
            return 1 + t * t * (2.7 * t + 1.7)
        }
        // ni las pulsaciones ni la rueda pasan a la ventana de debajo
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; hoverEnabled: true; onWheel: (w) => w.accepted = true }

        Row {
            id: cabecera
            x: 8; y: 8
            spacing: 8
            visible: menu.pila.length < 2
            Repeater {
                model: menu.fichas
                delegate: Item {
                    id: ficha
                    required property var modelData
                    required property int index
                    readonly property bool activa: modelData.activo !== false
                    width: (caja.width - 16 - (menu.fichas.length - 1) * 8) / menu.fichas.length
                    height: 70
                    opacity: Math.min(1, caja.llegada(8)) * (activa ? 1 : 0.4)
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 48; height: 48; radius: 14.4
                        scale: (toque.pressed && ficha.activa ? 0.92 : toque.containsMouse && ficha.activa ? 1.07 : 1) * (0.7 + 0.3 * caja.llegada(8 + ficha.index * 14))
                        Behavior on scale { enabled: !entrada.running; NumberAnimation { duration: 160; easing.type: Easing.OutBack } }
                        gradient: Gradient {
                            GradientStop { position: 0; color: Qt.lighter(ficha.modelData.c, 1.28) }
                            GradientStop { position: 1; color: ficha.modelData.c }
                        }
                        border.width: 1; border.color: "#55ffffff"
                        Glifo { anchors.centerIn: parent; nombre: ficha.modelData.g }
                    }
                    Text {
                        y: 52; width: parent.width + 8; x: -4
                        horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
                        text: ficha.modelData.t; color: menu.tinta; font.pixelSize: 11
                    }
                    MouseArea {
                        id: toque
                        anchors.fill: parent; hoverEnabled: true
                        onClicked: if (ficha.activa) menu.elegir(ficha.modelData)
                    }
                }
            }
        }
        Item {
            visible: menu.pila.length > 1
            width: parent.width; height: 46
            Rectangle {
                x: 10; y: 9; width: 28; height: 28; radius: 14
                color: Qt.alpha(menu.tinta, atras.containsMouse ? 0.22 : 0.11)
                Text { anchors.centerIn: parent; anchors.verticalCenterOffset: -1; text: "‹"; color: menu.tinta; font.pixelSize: 20 }
                MouseArea { id: atras; anchors.fill: parent; hoverEnabled: true; onClicked: menu.volver() }
            }
            Text {
                anchors.centerIn: parent; width: parent.width - 96
                horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
                text: menu.pagina.titulo; color: menu.tinta; font.pixelSize: 13; font.bold: true
            }
        }

        Flickable {
            id: lista
            y: menu.pila.length > 1 ? 46 : caja.arriba
            width: parent.width
            height: caja.height - y
            contentHeight: columna.height + 8
            boundsBehavior: Flickable.StopAtBounds
            interactive: contentHeight > height
            clip: true
            WheelHandler {
                onWheel: (w) => lista.contentY = Math.max(0, Math.min(Math.max(0, lista.contentHeight - lista.height), lista.contentY - w.angleDelta.y / 3))
            }
            Column {
                id: columna
                x: 8
                width: parent.width - 16
                spacing: 8
                property real corre: 0
                transform: Translate { x: columna.corre }
                ParallelAnimation {
                    id: desliz
                    property int sentido: 1
                    NumberAnimation { target: columna; property: "corre"; from: desliz.sentido * 140; to: 0; duration: 260; easing.type: Easing.OutCubic }
                    NumberAnimation { target: columna; property: "opacity"; from: 0; to: 1; duration: 260 }
                }
                Repeater {
                    model: menu.pagina.grupos
                    delegate: Rectangle {
                        id: tarjeta
                        required property var modelData
                        required property int index
                        width: columna.width
                        height: filas.height + 8
                        radius: 14
                        color: Qt.alpha(menu.tinta, 0.07)
                        border.width: 1; border.color: Qt.alpha(menu.tinta, 0.12)
                        opacity: Math.min(1, caja.llegada(90 + index * 70))
                        transform: Translate { y: (1 - caja.llegada(90 + tarjeta.index * 70)) * 14 }
                        Column {
                            id: filas
                            x: 4; y: 4
                            width: parent.width - 8
                            Repeater {
                                model: tarjeta.modelData
                                delegate: Rectangle {
                                    id: fila
                                    required property var modelData
                                    readonly property bool activa: modelData.activo !== false
                                    readonly property bool sobre: activa && encima.containsMouse
                                    width: filas.width; height: 32; radius: 10
                                    color: sobre ? "#e12f7bff" : "transparent"
                                    opacity: activa ? 1 : 0.38
                                    Glifo {
                                        x: 9; anchors.verticalCenter: parent.verticalCenter
                                        width: 24; height: 24; scale: 0.7; transformOrigin: Item.Left
                                        nombre: fila.modelData.marcado ? "marcar" : ""
                                        color: fila.sobre ? "white" : menu.tinta
                                    }
                                    Text {
                                        x: 32; anchors.verticalCenter: parent.verticalCenter
                                        width: parent.width - x - (atajo.text !== "" ? atajo.width + 18 : 24)
                                        elide: Text.ElideRight
                                        text: fila.modelData.t; color: fila.sobre ? "white" : menu.tinta; font.pixelSize: 13
                                    }
                                    Text {
                                        id: atajo
                                        anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                                        text: fila.modelData.sub ? "›" : (fila.modelData.atajo || "")
                                        color: fila.sobre ? "white" : Qt.alpha(menu.tinta, fila.modelData.sub ? 1 : 0.47)
                                        font.pixelSize: fila.modelData.sub ? 18 : 12
                                    }
                                    MouseArea { id: encima; anchors.fill: parent; hoverEnabled: true; onClicked: menu.elegir(fila.modelData) }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
