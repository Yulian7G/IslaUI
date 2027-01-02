import QtQuick
import QtQuick.Shapes
import QtQuick.Window
import CristalBackend

// La versión en cifras de cristal sobre el agua, siempre con su reflejo. Al buscar se eleva y un destello
// la recorre; después vuelve a posarse. El agua se mece mientras la estés mirando; con la ventana en segundo
// plano o minimizada se detiene.
Item {
    id: m
    property string version: ""
    property bool buscando: false
    property bool ahorrar: false        // perfil ligero: el agua solo se mueve al buscar

    // mismas medidas que las imágenes de diseno/marca.py: 40 de alto, trazo 9 y 8 de margen
    readonly property string carpeta: "file://" + encodeURI(Backend.homePath() + "/.local/share/plasma/plasmoids/org.local.dynamicisland/contents/icons/marca/")
    readonly property var anchos: ({ "0": 26, "1": 12, "2": 26, "3": 26, "4": 28, "5": 26, "6": 26, "7": 26, "8": 26, "9": 26, "punto": 0 })
    readonly property var piezas: {
        var r = [], x = 0, t = version.replace(/[^0-9.]/g, "")
        for (var i = 0; i < t.length; i++) {
            var c = t.charAt(i) === "." ? "punto" : t.charAt(i)
            r.push({ c: c, x: x, w: anchos[c], tono: i === 0 ? "a" : i === t.length - 1 ? "r" : "l" })
            x += anchos[c] + 13
        }
        return r
    }
    readonly property real total: piezas.length ? piezas[piezas.length - 1].x + piezas[piezas.length - 1].w : 0

    implicitWidth: 480; implicitHeight: 240
    readonly property real s: width / 480
    readonly property real k: Math.min(2.175, total > 0 ? 360 / total : 2.175) * s     // píxeles por unidad
    readonly property real horizonte: 173 * s
    readonly property real arriba: horizonte - 40 * k - 16 * s                        // las cifras en reposo

    property real vuelo: buscando ? 1 : 0            // cuánto está levantado
    Behavior on vuelo { NumberAnimation { duration: 1700; easing.type: Easing.InOutCubic } }
    property real viva: buscando ? 1 : ahorrar ? 0 : 0.45             // cuánto se mueve el agua
    Behavior on viva { NumberAnimation { duration: 1400; easing.type: Easing.InOutSine } }
    property real fase: 0
    property real brillo: 0                          // el destello, de 0 a 1
    readonly property bool aLaVista: visible && (!Window.window || Window.window.active)
    Timer {   // en reposo, menos cuadros por segundo
        interval: m.buscando ? 33 : 50; repeat: true; running: m.aLaVista && m.viva > 0.001
        onTriggered: m.fase += interval / 33 * 0.24 * (0.4 + 0.6 * m.viva)
    }
    function destellar() { destello.restart() }
    Component.onCompleted: entrada.start()
    onBuscandoChanged: {
        if (buscando) { aros.restart() }
        else { destello.restart(); posar.restart() }
    }
    Timer { id: entrada; interval: 500; onTriggered: m.destellar() }
    Timer { id: posar; interval: 1500; onTriggered: aros.restart() }
    NumberAnimation { id: destello; target: m; property: "brillo"; from: 0; to: 1; duration: 1100; easing.type: Easing.InOutSine }
    Timer { interval: 1300; repeat: true; running: m.buscando && m.aLaVista; triggeredOnStart: false; onTriggered: m.destellar() }

    readonly property real alturaCifras: arriba - vuelo * 24 * s + Math.sin(fase * 0.7) * 2.2 * (0.35 + 0.65 * vuelo) * s * Math.min(1, viva * 2.5)

    component Cifras: Item {
        id: cif
        property string clase: ""          // "" = con color; "luz" = solo el filo blanco
        width: m.total * m.k; height: 40 * m.k
        Repeater {
            model: m.piezas
            delegate: Image {
                required property var modelData
                source: m.carpeta + modelData.c + "-" + (cif.clase || modelData.tono) + ".png"
                x: (modelData.x - 8) * m.k; y: -8 * m.k
                width: (modelData.w + 16) * m.k; height: 56 * m.k
                smooth: true; mipmap: true
            }
        }
    }

    Image { anchors.fill: parent; source: m.carpeta + "resplandor.png"; smooth: true }

    Shape {   // ondas al elevarse y al posarse
        id: ondas
        property real f: 0
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        visible: f > 0 && f < 1
        opacity: (1 - f) * 0.7
        ShapePath {
            strokeColor: "#e1d8ff"; strokeWidth: 1.8 * m.s; fillColor: "transparent"
            PathAngleArc { centerX: m.width / 2; centerY: m.horizonte + 4 * m.s; radiusX: (30 + 150 * ondas.f) * m.s; radiusY: (4 + 17 * ondas.f) * m.s; startAngle: 0; sweepAngle: 360 }
        }
        ShapePath {
            strokeColor: "#80e1d8ff"; strokeWidth: 1.4 * m.s; fillColor: "transparent"
            PathAngleArc { centerX: m.width / 2; centerY: m.horizonte + 4 * m.s; radiusX: (20 + 95 * ondas.f) * m.s; radiusY: (3 + 11 * ondas.f) * m.s; startAngle: 0; sweepAngle: 360 }
        }
        NumberAnimation { id: aros; target: ondas; property: "f"; from: 0; to: 1; duration: 1500; easing.type: Easing.OutCubic }
    }

    Item {   // lo que se refleja
        id: sobre
        anchors.fill: parent
        Cifras { id: numero; x: (m.width - width) / 2; y: m.alturaCifras }

        Repeater {   // el destello: una franja del filo blanco que cruza
            model: [[70, 0.3], [40, 0.4], [16, 0.55]]
            delegate: Item {
                required property var modelData
                readonly property real w: modelData[0] * m.s
                x: numero.x - 40 * m.s + m.brillo * (numero.width + 80 * m.s) - w / 2
                y: numero.y - 8 * m.k
                width: w; height: 56 * m.k
                clip: true
                opacity: modelData[1]
                visible: m.brillo > 0 && m.brillo < 1
                Cifras { clase: "luz"; x: numero.x - parent.x; y: 8 * m.k }
            }
        }
    }

    // el reflejo: lo de arriba boca abajo, ondulando (reflejo.frag)
    ShaderEffectSource {
        id: copia
        sourceItem: sobre
        sourceRect: Qt.rect(0, m.horizonte - espejo.height / 0.72, m.width, espejo.height / 0.72)
        visible: false
        smooth: true
    }
    ShaderEffect {
        id: espejo
        y: m.horizonte
        width: m.width; height: m.height - m.horizonte
        property var source: copia
        property real fase: m.fase * 1.4
        property real amplitud: (0.9 + 1.1 * m.viva) / 480
        property real ondas: 3.2
        property real fuerza: 0.72
        fragmentShader: m.carpeta + "reflejo.frag.qsb"
    }
}
