// Ventana "Acerca de este equipo", al estilo de macOS: el equipo arriba y sus especificaciones en tarjetas.
import QtQuick
import QtQuick.Window
import QtQuick.Shapes
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasma5support as P5Support

Window {
    id: win
    property string scriptDir: ""
    property var targetScreen: null
    property var pinFn: null
    property var info: ({})
    Component.onCompleted: if (pinFn) pinFn(win, targetScreen)
    signal moreInfo()
    title: "Acerca de este equipo"
    width: 640
    height: page.implicitHeight + 66
    color: "transparent"
    flags: Qt.Window | Qt.FramelessWindowHint
    transientParent: null

    function v(k) { return info[k] !== undefined && info[k] !== "" ? info[k] : "—" }
    function open() {
        src.connectSource("python3 '" + (scriptDir + "/sysinfo.py").replace(/'/g, "'\\''") + "' # " + Date.now())
        visible = true
        requestActivate()
        leave.stop()
        appear.restart()
    }
    function dismiss() { appear.stop(); leave.restart() }
    onClosing: (close) => { if (visible) { close.accepted = false; dismiss() } }
    P5Support.DataSource {
        id: src
        engine: "executable"
        onNewData: (source, data) => {
            try { win.info = JSON.parse(data["stdout"]) } catch (e) {}
            disconnectSource(source)
        }
    }
    Shortcut { sequence: "Escape"; onActivated: win.dismiss() }

    // dibujos de línea en una cuadrícula de 24 × 24
    readonly property var glyphs: ({
        laptop: "M5 5.5h14a1 1 0 0 1 1 1V16H4V6.5a1 1 0 0 1 1-1z M2 18.5h20",
        system: "M4 4.5h16a1.5 1.5 0 0 1 1.5 1.5v12a1.5 1.5 0 0 1-1.5 1.5H4A1.5 1.5 0 0 1 2.5 18V6A1.5 1.5 0 0 1 4 4.5z M2.5 9h19 M5.5 6.8h.1 M8 6.8h.1",
        desktop: "M4 3.5h16a1.5 1.5 0 0 1 1.5 1.5v10a1.5 1.5 0 0 1-1.5 1.5H4A1.5 1.5 0 0 1 2.5 15V5A1.5 1.5 0 0 1 4 3.5z M9 20.5h6 M12 16.5v4 M6 13.5h12",
        gpu: "M2.5 4v16 M2.5 6.5h18a1 1 0 0 1 1 1v8a1 1 0 0 1-1 1h-18 M14.5 8.5a3 3 0 1 0 .01 0z M5.5 9.5h4 M5.5 13h4 M6 16.5v3 M9 16.5v3 M12 16.5v3",
        battery: "M4 7h13.5A1.5 1.5 0 0 1 19 8.500v7a1.5 1.5 0 0 1-1.5 1.5H4a1.5 1.5 0 0 1-1.500-1.500v-7A1.5 1.5 0 0 1 4 7z M21.5 10.500v3 M11.500 8.800l-3 3.700h4l-3 3.300",
        kernel: "M7 6h10a1 1 0 0 1 1 1v10a1 1 0 0 1-1 1H7a1 1 0 0 1-1-1V7a1 1 0 0 1 1-1z M10 10h4v4h-4z M9 2.500V6 M15 2.500V6 M9 18v3.500 M15 18v3.500 M2.500 9H6 M2.500 15H6 M18 9h3.500 M18 15h3.500"
    })

    readonly property color ink: Kirigami.Theme.textColor
    readonly property color soft: Qt.alpha(Kirigami.Theme.textColor, 0.58)

    // mismo cristal que la barra y los menús: desenfoque detrás, tinte ligero y filo de luz
    Frost { id: frost; target: win.contentItem; running: win.visible; interval: 16 }

    Rectangle {
        id: card
        property bool isGlass: true
        anchors.fill: parent
        radius: 26
        color: Qt.alpha(Kirigami.Theme.backgroundColor, frost.ok ? 0.45 : 0.94)
        border.width: 1
        border.color: Qt.alpha(win.ink, 0.12)
        LiquidRim { radius: parent.radius }
        ParallelAnimation {
            id: appear
            NumberAnimation { target: card; property: "scale"; from: 0.92; to: 1; duration: 360; easing.type: Easing.OutBack; easing.overshoot: 1.1 }
            NumberAnimation { target: card; property: "opacity"; from: 0; to: 1; duration: 220 }
        }
        SequentialAnimation {
            id: leave
            ParallelAnimation {
                NumberAnimation { target: card; property: "scale"; to: 0.9; duration: 200; easing.type: Easing.InCubic }
                NumberAnimation { target: card; property: "opacity"; to: 0; duration: 200; easing.type: Easing.InQuad }
            }
            ScriptAction { script: win.visible = false }
        }
        MouseArea { anchors.fill: parent; onPressed: win.startSystemMove() }

        // botón de cerrar, como el semáforo de macOS
        Rectangle {
            x: win.info.botones === "derecha" ? parent.width - 31 : 18; y: 18; width: 13; height: 13; radius: 7
            color: "#ff5f57"
            Text { anchors.centerIn: parent; text: "×"; font.pixelSize: 12; font.bold: true; color: "#7a1712"; visible: closeMa.containsMouse }
            MouseArea { id: closeMa; anchors.fill: parent; anchors.margins: -5; hoverEnabled: true; onClicked: win.dismiss() }
        }

        Column {
            id: page
            x: 24; y: 42
            width: parent.width - 48
            spacing: 16

            // la marca
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 12
                Image { width: 46; height: 46; sourceSize: Qt.size(92, 92); source: Qt.resolvedUrl("../icons/islaui.svg") }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    Text { text: "IslaUI"; color: win.ink; font.pixelSize: 24; font.weight: Font.Bold }
                    Text { text: "Basada en " + win.v("os") + " y KDE Plasma"; color: win.soft; font.pixelSize: 12 }
                }
            }

            Item {
                width: parent.width; height: 250
                // tu foto del equipo, si la pusiste; si no, un portátil dibujado
                Text {
                    y: 205; width: 250
                    horizontalAlignment: Text.AlignHCenter
                    text: win.v("model"); color: win.ink; font.pixelSize: 17; font.weight: Font.Bold; wrapMode: Text.WordWrap
                }
                Image {
                    id: photo
                    width: 250; height: 195
                    fillMode: Image.PreserveAspectFit
                    asynchronous: true
                    source: win.info.photo ? "file://" + encodeURI(win.info.photo) : ""
                }
                Item {
                    width: 250; height: 150
                    y: 40
                    visible: photo.status !== Image.Ready
                    Rectangle {
                        x: 25; y: 4; width: 200; height: 130; radius: 9
                        color: "#15161a"; border.width: 1; border.color: "#8d9097"
                        Rectangle {
                            anchors.fill: parent; anchors.margins: 6; radius: 4
                            gradient: Gradient {
                                orientation: Gradient.Horizontal
                                GradientStop { position: 0; color: "#1d3f8f" }
                                GradientStop { position: 0.55; color: "#7b4fc9" }
                                GradientStop { position: 1; color: "#e9896a" }
                            }
                            Image {
                                anchors.centerIn: parent
                                width: 62; height: 62; sourceSize: Qt.size(124, 124)
                                source: Qt.resolvedUrl("../icons/islaui.svg")
                            }
                        }
                    }
                    Rectangle {
                        x: 2; y: 134; width: 246; height: 10
                        bottomLeftRadius: 9; bottomRightRadius: 9; topLeftRadius: 2; topRightRadius: 2
                        gradient: Gradient {
                            GradientStop { position: 0; color: "#c9ccd2" }
                            GradientStop { position: 1; color: "#6f737b" }
                        }
                        Rectangle { anchors.horizontalCenter: parent.horizontalCenter; width: 44; height: 4; bottomLeftRadius: 4; bottomRightRadius: 4; color: "#80848c" }
                    }
                }
                Column {
                    x: 272
                    width: parent.width - x
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 11
                    Repeater {
                        model: [
                            { l: "Procesador", v: win.v("cpu"),
                              d: [win.info.cores ? win.info.cores + " núcleos" : "", win.info.threads ? win.info.threads + " hilos" : "", win.info.ghz || ""] },
                            { l: "Memoria", v: [win.info.ram, win.info.ramtype].filter(Boolean).join(" ") || "—", d: [win.info.ramspeed || ""] },
                            { l: "Almacenamiento", v: win.v("disk"), d: [win.info.free || ""] },
                            { l: "Pantalla", v: [win.info.panel].filter(Boolean).join(" ") || "Integrada", d: [win.info.screen || ""] }
                        ]
                        delegate: Column {
                            required property var modelData
                            width: parent.width
                            Text { text: modelData.l; color: win.soft; font.pixelSize: 12 }
                            Text { width: parent.width; text: modelData.v; color: win.ink; font.pixelSize: 16; font.weight: Font.DemiBold; wrapMode: Text.WordWrap }
                            Text { width: parent.width; visible: text !== ""; text: modelData.d.filter(Boolean).join(" · "); color: win.ink; opacity: 0.8; font.pixelSize: 12; wrapMode: Text.WordWrap }
                        }
                    }
                }
            }

            Grid {
                columns: 3
                spacing: 12
                Repeater {
                    model: [
                        { i: "laptop", v: win.v("host"), l: "Nombre del equipo" },
                        { i: "system", v: win.v("os"), l: "Sistema" },
                        { i: "desktop", v: "Plasma " + win.v("plasma"), l: "Escritorio" },
                        { i: "gpu", v: win.v("gpu"), l: "Gráficos" },
                        { i: "battery", v: win.v("battery"), l: "Batería" + (win.info.health ? " · " + win.info.health : "") },
                        { i: "kernel", v: win.v("kernel"), l: "Kernel" }
                    ]
                    delegate: Rectangle {
                        required property var modelData
                        width: (page.width - 24) / 3; height: 100; radius: 18
                        color: Qt.alpha(win.ink, 0.08)
                        Column {
                            anchors.centerIn: parent
                            width: parent.width - 16
                            spacing: 5
                            Shape {
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: 28; height: 28
                                preferredRendererType: Shape.CurveRenderer
                                ShapePath {
                                    scale: Qt.size(28 / 24, 28 / 24)
                                    strokeColor: win.ink; strokeWidth: 1.6; fillColor: "transparent"
                                    capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin
                                    PathSvg { path: win.glyphs[modelData.i] }
                                }
                            }
                            Text { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: modelData.v; color: win.ink; font.pixelSize: 12; wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight }
                            Text { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: modelData.l; color: win.soft; font.pixelSize: 11; elide: Text.ElideRight }
                        }
                    }
                }
            }

            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                width: moreText.implicitWidth + 36; height: 30; radius: 15
                color: Qt.alpha(win.ink, moreMa.containsMouse ? 0.18 : 0.11)
                Text { id: moreText; anchors.centerIn: parent; text: "Más información…"; color: win.ink; font.pixelSize: 13 }
                MouseArea { id: moreMa; anchors.fill: parent; hoverEnabled: true; onClicked: { win.moreInfo(); win.dismiss() } }
            }
        }
    }
}
