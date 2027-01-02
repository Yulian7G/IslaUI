// Pantalla de arranque de IslaUI: amanece sobre el agua, la isla se ve a lo lejos y un destello
// descubre «ISLA UI» en letras de cristal. Las imágenes las dibuja diseno/marca.py.
import QtQuick

Item {
    id: root
    property bool salir: true            // al terminar se desvanece y avisa
    signal terminada()

    // todo está dibujado sobre un lienzo de 1600×1000 con el horizonte en 610
    readonly property real u: Math.min(width / 1600, height / 1000)

    // las animaciones empiezan cuando la ventana ya tiene tamaño
    property bool lista: true            // en falso, espera en oscuro sin empezar
    property bool ya: false
    Timer { interval: 30; running: root.lista && root.height > 100; onTriggered: root.ya = true }

    // el tirón más largo entre fotogramas queda anotado en el registro del sistema
    property real peor: 0
    property real cuandoPeor: 0
    FrameAnimation { running: root.ya; onTriggered: if (currentFrame > 2 && frameTime > root.peor) { root.peor = frameTime; root.cuandoPeor = elapsedTime } }

    property real luz: 0                 // amanecer
    property real llega: 0               // la isla
    property real destello: 0            // descubre las letras
    property real fase: 0                // el reflejo
    property real marea: 0               // las olas

    NumberAnimation on fase { running: root.ya; from: 0; to: 2 * Math.PI; duration: 2600; loops: Animation.Infinite }
    NumberAnimation on marea { running: root.ya; from: 0; to: 2 * Math.PI; duration: 8000; loops: Animation.Infinite }

    Item {
        id: todo
        anchors.fill: parent

        Rectangle { anchors.fill: parent; color: "#080912" }

        Item {
            id: lienzo
            width: 1600 * root.u; height: 1000 * root.u
            anchors.centerIn: parent
            readonly property real u: root.u

            Image { anchors.fill: parent; source: "images/fondo.jpg"; opacity: 0.3 + 0.7 * root.luz; smooth: true }
            // el mar del menú de apagado (diseno/mar.frag), de lado a lado de la pantalla
            ShaderEffect {
                x: -lienzo.x; y: 612 * lienzo.u
                width: root.width; height: root.height - lienzo.y - y
                opacity: root.luz
                property real fase: root.marea
                property real proporcion: height > 0 ? width / height : 1
                fragmentShader: "images/mar.frag.qsb"
            }

            Item {   // lo que se refleja
                id: sobre
                anchors.fill: parent

                // la isla, a lo lejos: su orilla, justo donde empieza el reflejo
                Image {
                    readonly property real ancho: 161 * lienzo.u
                    width: ancho; height: ancho * 576 / 672
                    x: (1345 * lienzo.u) - width / 2
                    y: 616 * lienzo.u - height * 566 / 576 + (1 - root.llega) * 8 * lienzo.u
                    source: "images/isla.png"; opacity: Math.max(0.004, root.llega); smooth: true; mipmap: true
                }

                // «ISLA UI»
                Item {
                    id: palabra
                    readonly property real ancho: 820 * lienzo.u          // 205 unidades a 4 px
                    readonly property real alto: 224 * lienzo.u
                    readonly property real borde: root.destello * 1.2     // hasta dónde ha llegado el destello
                    x: 800 * lienzo.u - ancho / 2
                    y: 340 * lienzo.u + Math.sin(root.fase) * 3 * lienzo.u
                    width: ancho; height: alto

                    Item {   // las letras aparecen al paso del destello
                        width: palabra.ancho * Math.min(1, palabra.borde); height: palabra.alto
                        clip: true
                        Image { width: palabra.ancho; height: palabra.alto; source: "images/letras.png"; smooth: true; mipmap: true }
                    }
                    Repeater {   // el filo blanco que lo recorre, más fuerte en el centro
                        model: [[0.13, 0.25], [0.08, 0.35], [0.035, 0.5]]
                        delegate: Item {
                            required property var modelData
                            readonly property real w: modelData[0] * palabra.ancho
                            x: palabra.borde * palabra.ancho - palabra.ancho * 0.065 - w / 2
                            width: w; height: palabra.alto
                            clip: true
                            opacity: root.destello > 0 && root.destello < 1 ? modelData[1] : 0.004
                            Image { x: -parent.x; width: palabra.ancho; height: palabra.alto; source: "images/letras-luz.png"; smooth: true; mipmap: true }
                        }
                    }
                }
            }

            // el reflejo, boca abajo y ondulando (diseno/reflejo.frag)
            ShaderEffectSource {
                id: copia
                sourceItem: sobre
                sourceRect: Qt.rect(0, 616 * lienzo.u - espejo.height / 0.72, lienzo.width, espejo.height / 0.72)
                visible: false
                smooth: true
            }
            ShaderEffect {
                id: espejo
                y: 616 * lienzo.u
                width: lienzo.width; height: 200 * lienzo.u
                property var source: copia
                property real fase: root.fase
                property real amplitud: 0.0045
                property real ondas: 2.2
                property real fuerza: 0.5
                fragmentShader: "images/reflejo.frag.qsb"
            }
        }

        Rectangle {
            id: riel
            anchors.horizontalCenter: parent.horizontalCenter
            y: lienzo.y + 938 * root.u
            width: 260 * root.u; height: Math.max(4, 8 * root.u); radius: height / 2
            color: "#22ffffff"
            opacity: 0
            Rectangle {
                id: avance
                property real f: 0
                width: Math.max(height, parent.width * f); height: parent.height; radius: height / 2
                color: "#cdb8ff"
            }
        }

        // secuencia de entrada
        ParallelAnimation {
            running: root.ya
            SequentialAnimation {
                PauseAnimation { duration: 150 }
                NumberAnimation { target: root; property: "luz"; to: 1; duration: 1600; easing.type: Easing.InOutSine }
            }
            SequentialAnimation {
                PauseAnimation { duration: 600 }
                NumberAnimation { target: root; property: "llega"; to: 1; duration: 1500; easing.type: Easing.InOutSine }
            }
            SequentialAnimation {
                PauseAnimation { duration: 1750 }
                NumberAnimation { target: root; property: "destello"; to: 1; duration: 1600; easing.type: Easing.InOutSine }
            }
            SequentialAnimation {
                PauseAnimation { duration: 1650 }
                NumberAnimation { target: riel; property: "opacity"; to: 1; duration: 400 }
                NumberAnimation { target: avance; property: "f"; to: 0.72; duration: 1600; easing.type: Easing.InOutSine }
                NumberAnimation { target: avance; property: "f"; to: 1; duration: 900; easing.type: Easing.InOutCubic }
            }
        }
    }

    // salida: se desvanece y deja ver el escritorio
    SequentialAnimation {
        running: root.salir && root.ya
        PauseAnimation { duration: 4550 }
        NumberAnimation { target: todo; property: "opacity"; to: 0; duration: 600; easing.type: Easing.InOutQuad }
        ScriptAction { script: { console.warn("IslaUI: mayor pausa entre fotogramas " + Math.round(root.peor * 1000) + " ms, a los " + root.cuandoPeor.toFixed(1) + " s"); root.terminada() } }
    }
}
