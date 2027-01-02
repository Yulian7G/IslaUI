// Un widget de cristal líquido, con sus variantes, a cualquier tamaño.
import QtQuick
import QtQuick.Effects
import org.kde.kirigami as Kirigami
import "catalog.js" as Cat

Item {
    id: face
    property string kind: "clock"
    property var host: null
    property int v: 0                    // variante
    property var sys: null               // {cpu, ram, ramUsed, ramTotal, disk, diskFree}
    property var extra: null             // {nota: {titulo, texto}, ciudades: [{nombre, desfase}]}
    property var photos: []              // rutas para el widget de fotos
    function url(p) { return "file://" + String(p).split("/").map(encodeURIComponent).join("/") }
    function mmss(t) { t = Math.max(0, Math.round(t)); var s = t % 60; return Math.floor(t / 60) + ":" + (s < 10 ? "0" : "") + s }
    property real k: 1                   // tamaño
    property bool solid: false           // sin desenfoque detrás: cristal más opaco
    property string wall: ""             // fondo de pantalla (vacío = no se dibuja el cristal esmerilado)
    property point at                    // dónde está el widget en la pantalla
    property real screenW: 1920
    property real screenH: 1080
    readonly property bool frosted: wall !== "" && esmeril.status === Image.Ready
    property date now: new Date()

    readonly property var base: Cat.size(kind, v)
    width: base[0] * k
    height: base[1] * k

    Timer { interval: 1000; repeat: true; running: face.visible; onTriggered: face.now = new Date() }
    function sky(c, day) {
        if (c === 0) return day ? "Despejado" : "Noche despejada"
        if (c <= 3) return "Nublado"
        if (c === 45 || c === 48) return "Niebla"
        if (c >= 95) return "Tormenta"
        if ((c >= 71 && c <= 77) || c === 85 || c === 86) return "Nieve"
        return "Lluvia"
    }
    // botones de reproducción rellenos, como los de Apple Music
    component Tecla: Item {
        property string accion: "play-pause"
        property real lado: 28
        width: lado; height: lado
        scale: tm.pressed ? 0.82 : 1
        Behavior on scale { NumberAnimation { duration: 130; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.04, 0, 0.08, 0.222, 0.12, 0.422, 0.173, 0.688, 0.227, 0.909, 0.28, 1.006, 0.347, 1.128, 0.413, 1.1, 0.48, 1.07, 0.56, 1.034, 0.64, 1, 0.72, 0.993, 0.813, 0.986, 0.907, 1, 1, 1] } }
        Canvas {
            id: tc
            anchors.fill: parent
            readonly property bool playing: face.host !== null && face.host.mStatus === "Playing"
            onPlayingChanged: requestPaint()
            onWidthChanged: requestPaint()
            onPaint: {
                var c = getContext("2d"), s = width / 24
                c.reset(); c.scale(s, s); c.fillStyle = "white"; c.strokeStyle = "white"; c.lineWidth = 2; c.lineJoin = "round"
                function tri(x, w, h, dir) { c.beginPath(); c.moveTo(x, 12 - h); c.lineTo(x + w * dir, 12); c.lineTo(x, 12 + h); c.closePath(); c.fill(); c.stroke() }
                if (parent.accion === "next") { tri(3, 9, 6, 1); tri(13, 9, 6, 1) }
                else if (parent.accion === "previous") { tri(21, 9, 6, -1); tri(11, 9, 6, -1) }
                else if (playing) { c.fillRect(6, 4, 4, 16); c.fillRect(14, 4, 4, 16) }
                else tri(7, 13, 8, 1)
            }
        }
        MouseArea { id: tm; anchors.fill: parent; anchors.margins: -5; onClicked: if (face.host) face.host.mediaCmd("playerctl " + parent.accion) }
    }
    component Redonda: Item {
        property url source: ""
        property real radius: 20
        readonly property bool ready: img.status === Image.Ready
        Image { id: img; anchors.fill: parent; source: parent.source; fillMode: Image.PreserveAspectCrop; asynchronous: true; sourceSize.width: 700; visible: false; layer.enabled: true }
        Rectangle { id: mask; anchors.fill: parent; radius: parent.radius; visible: false; layer.enabled: true }
        MultiEffect { anchors.fill: parent; source: img; maskEnabled: true; maskSource: mask; maskThresholdMin: 0.5; maskSpreadAtMin: 1; visible: parent.ready }
    }
    component Aro: Item {
        id: aro
        property string nombre: ""
        property int valor: 0
        property color tinta: "#0a84ff"
        width: 84; height: nombre === "" ? 84 : 104
        Canvas {
            id: cv
            width: 84; height: 84
            property real shown: aro.valor
            Behavior on shown { NumberAnimation { duration: 700; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.32, 0.72, 0, 1, 1, 1] } }
            onShownChanged: requestPaint()
            onPaint: {
                var c = getContext("2d"); c.reset(); c.lineWidth = 8; c.lineCap = "round"
                c.strokeStyle = "rgba(127,127,127,0.35)"; c.beginPath(); c.arc(42, 42, 37, 0, 2 * Math.PI); c.stroke()
                c.strokeStyle = aro.tinta; c.beginPath(); c.arc(42, 42, 37, -Math.PI / 2, -Math.PI / 2 + 2 * Math.PI * Math.max(0.01, shown / 100)); c.stroke()
            }
        }
        Letra { anchors.centerIn: cv; text: aro.valor + "%"; font.pixelSize: 18; font.weight: Font.DemiBold }
        Letra { anchors.horizontalCenter: parent.horizontalCenter; y: 90; text: aro.nombre; font.pixelSize: 11; opacity: 0.75 }
    }
    component Letra: Text { color: Kirigami.Theme.textColor; textFormat: Text.PlainText; elide: Text.ElideRight }

    Rectangle {
        id: card
        property bool isGlass: !face.frosted    // si ya trae su fondo desenfocado no se le pide a KWin (dejaba rastros al moverlo)
        width: face.base[0]; height: face.base[1]
        scale: face.k; transformOrigin: Item.TopLeft
        radius: 26
        color: face.frosted ? "transparent" : Qt.alpha(Kirigami.Theme.backgroundColor, face.solid ? 0.80 : 0.30)
        // cristal esmerilado: el trozo del fondo que queda detrás, desenfocado (no depende del compositor)
        Item {
            id: behind
            readonly property real m: 40                 // margen para que el borde no se aclare al desenfocar
            x: -m; y: -m; width: card.width + 2 * m; height: card.height + 2 * m
            visible: false
            layer.enabled: true      // fijo: si se activa al cargar la imagen, el desenfoque no se dibuja
            clip: true
            Image {
                id: esmeril
                source: face.wall
                asynchronous: true
                sourceSize.width: 720                    // pequeño: ya sale suavizado y gasta poco
                fillMode: Image.PreserveAspectCrop
                width: face.screenW / face.k; height: face.screenH / face.k
                x: behind.m - face.at.x / face.k; y: behind.m - face.at.y / face.k
                clip: true
            }
        }
        Item {
            id: shape
            x: behind.x; y: behind.y; width: behind.width; height: behind.height
            visible: false
            layer.enabled: true      // fijo: si se activa al cargar la imagen, el desenfoque no se dibuja
            Rectangle { x: behind.m; y: behind.m; width: card.width; height: card.height; radius: card.radius }
        }
        MultiEffect {
            x: behind.x; y: behind.y; width: behind.width; height: behind.height
            visible: face.frosted
            source: behind
            autoPaddingEnabled: false
            blurEnabled: true; blur: 1; blurMax: 48
            saturation: 0.25
            maskEnabled: true; maskSource: shape; maskThresholdMin: 0.5; maskSpreadAtMin: 1
        }
        Rectangle { anchors.fill: parent; radius: card.radius; visible: face.frosted; color: Qt.alpha(Kirigami.Theme.backgroundColor, 0.38) }
        LiquidRim { radius: card.radius }

        Item {
            anchors.fill: parent; anchors.topMargin: 19
            visible: face.kind === "clock" && face.v === 0
            Letra { x: 20; y: 12; text: face.now.toLocaleDateString(Qt.locale("es_MX"), "dddd d 'de' MMMM"); font.pixelSize: 14; font.weight: Font.DemiBold; color: "#ff6961" }
            Letra { x: 18; y: 34; text: face.now.toLocaleTimeString(Qt.locale(), "h:mm"); font.pixelSize: 62; font.weight: Font.Light }
        }
        Item {
            anchors.fill: parent
            visible: face.kind === "weather" && face.v === 0
            readonly property bool ok: face.host !== null && face.host.wxTemp > -900
            Letra { x: 18; y: 14; width: 120; text: parent.ok ? face.host.wxCity : "Clima"; font.pixelSize: 13; font.weight: Font.DemiBold }
            Letra { x: 16; y: 36; text: parent.ok ? Math.round(face.host.wxTemp) + "°" : "--"; font.pixelSize: 46; font.weight: Font.Light }
            WeatherGlyph { visible: parent.ok; x: parent.width - 58; y: 46; width: 44; height: 44; code: parent.ok ? face.host.wxCode : 0; day: parent.ok && face.host.wxDay }
            Letra { x: 18; y: 112; width: 124; text: parent.ok ? face.sky(face.host.wxCode, face.host.wxDay) : ""; font.pixelSize: 12 }
            Letra { x: 18; y: 130; text: parent.ok ? "Sensación " + Math.round(face.host.wxFeels) + "°" : ""; font.pixelSize: 11; opacity: 0.7 }
        }
        Item {
            anchors.fill: parent
            visible: face.kind === "battery" && face.v === 0
            Canvas {
                id: ring
                readonly property int pct: face.host ? Math.max(0, face.host.stBat) : 0
                onPctChanged: requestPaint()
                anchors.horizontalCenter: parent.horizontalCenter; y: 16; width: 92; height: 92
                onPaint: {
                    var c = getContext("2d"); c.reset(); c.lineWidth = 9; c.lineCap = "round"
                    c.strokeStyle = "rgba(127,127,127,0.35)"; c.beginPath(); c.arc(46, 46, 40, 0, 2 * Math.PI); c.stroke()
                    c.strokeStyle = pct <= 20 ? "#ff453a" : "#30d158"
                    c.beginPath(); c.arc(46, 46, 40, -Math.PI / 2, -Math.PI / 2 + 2 * Math.PI * Math.max(0.01, pct / 100)); c.stroke()
                }
                Letra { anchors.centerIn: parent; text: ring.pct + "%"; font.pixelSize: 20; font.weight: Font.DemiBold }
            }
            Letra { anchors.horizontalCenter: parent.horizontalCenter; y: 122; text: face.host && face.host.stCharging ? "Cargando" : "Batería"; font.pixelSize: 12 }
        }
        Item {
            width: 240; height: 232; anchors.centerIn: parent; scale: 1.36
            visible: face.kind === "calendar" && face.v === 0
            readonly property int first: (new Date(face.now.getFullYear(), face.now.getMonth(), 1).getDay() + 6) % 7
            readonly property int days: new Date(face.now.getFullYear(), face.now.getMonth() + 1, 0).getDate()
            Letra { x: 18; y: 12; text: face.now.toLocaleDateString(Qt.locale("es_MX"), "MMMM yyyy"); font.pixelSize: 15; font.weight: Font.Bold; color: "#ff6961" }
            Grid {
                x: 15; y: 42; columns: 7
                Repeater {
                    model: ["L", "M", "M", "J", "V", "S", "D"]
                    Letra { required property string modelData; width: 30; height: 24; horizontalAlignment: Text.AlignHCenter; text: modelData; font.pixelSize: 11; opacity: 0.6 }
                }
                Repeater {
                    model: 42
                    Item {
                        id: day
                        required property int index
                        readonly property int num: index - parent.parent.first + 1
                        width: 30; height: 26
                        Rectangle { anchors.centerIn: parent; width: 24; height: 24; radius: 12; color: "#ff453a"; visible: day.num === face.now.getDate() }
                        Letra { anchors.centerIn: parent; text: day.num > 0 && day.num <= day.parent.parent.days ? day.num : ""; font.pixelSize: 12; color: day.num === face.now.getDate() ? "white" : Kirigami.Theme.textColor }
                    }
                }
            }
        }

        // ----- reloj analógico -----
        Item {
            id: dial
            anchors.fill: parent
            visible: face.kind === "clock" && face.v === 1
            Repeater {
                model: 12
                Item {
                    required property int index
                    anchors.centerIn: parent; width: 3; height: 136; rotation: index * 30
                    Rectangle { width: parent.width; height: parent.parent && index % 3 === 0 ? 11 : 6; radius: 1.5; color: Kirigami.Theme.textColor; opacity: index % 3 === 0 ? 0.9 : 0.4 }
                }
            }
            Repeater {
                model: [[36, 6, "h"], [54, 4, "m"], [60, 1.6, "s"]]
                Item {
                    required property var modelData
                    anchors.centerIn: parent; width: 1; height: 1
                    rotation: modelData[2] === "h" ? (face.now.getHours() % 12) * 30 + face.now.getMinutes() * 0.5
                              : (modelData[2] === "m" ? face.now.getMinutes() * 6 : face.now.getSeconds() * 6)
                    Rectangle { x: -parent.modelData[1] / 2; y: -parent.modelData[0]; width: parent.modelData[1]; height: parent.modelData[0] + 6; radius: width / 2; color: parent.modelData[2] === "s" ? "#ff9f0a" : Kirigami.Theme.textColor }
                }
            }
            Rectangle { anchors.centerIn: parent; width: 9; height: 9; radius: 4.5; color: "#ff9f0a" }
        }
        Column {
            anchors.centerIn: parent; spacing: -14
            visible: face.kind === "clock" && face.v === 2
            Letra { anchors.horizontalCenter: parent.horizontalCenter; text: face.now.toLocaleTimeString(Qt.locale(), "hh"); font.pixelSize: 66; font.weight: Font.Bold }
            Letra { anchors.horizontalCenter: parent.horizontalCenter; text: face.now.toLocaleTimeString(Qt.locale(), "mm"); font.pixelSize: 66; font.weight: Font.Bold; color: "#64d2ff" }
        }
        // ----- hoy -----
        Item {
            anchors.fill: parent
            visible: face.kind === "calendar" && face.v === 1
            Letra { anchors.horizontalCenter: parent.horizontalCenter; y: 16; text: face.now.toLocaleDateString(Qt.locale("es_MX"), "dddd"); font.pixelSize: 15; font.weight: Font.Bold; color: "#ff6961" }
            Letra { anchors.horizontalCenter: parent.horizontalCenter; y: 36; text: face.now.getDate(); font.pixelSize: 72; font.weight: Font.Light }
            Letra { anchors.horizontalCenter: parent.horizontalCenter; y: 124; text: face.now.toLocaleDateString(Qt.locale("es_MX"), "MMMM"); font.pixelSize: 13; opacity: 0.75 }
        }
        // ----- clima -----
        Item {
            anchors.fill: parent
            visible: face.kind === "weather" && (face.v === 1 || face.v === 2)
            readonly property bool ok: face.host !== null && face.host.wxTemp > -900
            Rectangle {
                anchors.fill: parent; radius: card.radius; opacity: face.frosted || !face.solid ? 0.36 : 0.55
                gradient: Gradient {
                    GradientStop { position: 0; color: !face.host || !face.host.wxDay ? "#1b2250" : (face.host.wxCode === 0 ? "#2f8cff" : "#5b7796") }
                    GradientStop { position: 1; color: !face.host || !face.host.wxDay ? "#3b3f7a" : (face.host.wxCode === 0 ? "#8fd0ff" : "#9fb3c8") }
                }
            }
            WeatherGlyph {
                x: parent.width - width - (face.v === 1 ? 20 : 10); y: face.v === 1 ? 14 : 14
                width: face.v === 1 ? 96 : 48; height: width
                code: parent.ok ? face.host.wxCode : 0; day: parent.ok && face.host.wxDay
            }
            Letra { x: 18; y: face.v === 1 ? 14 : 8; width: face.v === 1 ? 190 : 80; text: parent.ok ? face.host.wxCity : "Clima"; font.pixelSize: face.v === 1 ? 15 : 11; font.weight: Font.DemiBold; color: "white" }
            Letra { x: 16; y: face.v === 1 ? 40 : 22; text: parent.ok ? Math.round(face.host.wxTemp) + "°" : "--"; font.pixelSize: face.v === 1 ? 58 : 36; font.weight: Font.Light; color: "white" }
            Letra { visible: face.v === 1; x: 18; y: 122; width: 290; text: parent.ok ? face.sky(face.host.wxCode, face.host.wxDay) + " · Sensación " + Math.round(face.host.wxFeels) + "°" : ""; font.pixelSize: 13; color: "white" }
        }
        // ----- batería en barra -----
        Item {
            anchors.fill: parent
            visible: face.kind === "battery" && face.v === 1
            readonly property int pct: face.host ? Math.max(0, face.host.stBat) : 0
            Letra { x: 20; y: 11; text: face.host && face.host.stCharging ? "Cargando" : "Batería"; font.pixelSize: 14; font.weight: Font.DemiBold }
            Letra { anchors.right: parent.right; anchors.rightMargin: 20; y: 6; text: parent.pct + "%"; font.pixelSize: 22; font.weight: Font.DemiBold }
            Rectangle {
                x: 20; y: 40; width: parent.width - 40; height: 20; radius: 10; color: Qt.alpha(Kirigami.Theme.textColor, 0.14)
                Rectangle { width: Math.max(20, parent.width * parent.parent.pct / 100); height: 20; radius: 10; color: parent.parent.pct <= 20 ? "#ff453a" : "#30d158"; Behavior on width { NumberAnimation { duration: 500; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.32, 0.72, 0, 1, 1, 1] } } }
            }
        }
        // ----- música -----
        Item {
            id: music
            anchors.fill: parent
            visible: face.kind === "music"
            // en pausa sigue a la vista, igual que en el centro de control
            readonly property bool on: face.host !== null && face.host.mTitle !== "" && (face.host.mStatus === "Playing" || face.host.mStatus === "Paused")
            readonly property string art: on ? String(face.host.artSource) : ""
            readonly property real len: on && face.host.mLen ? face.host.mLen : 0
            readonly property real pos: on && face.host.mPos ? face.host.mPos : 0
            readonly property string title: on ? face.host.mTitle : "No suena nada"
            readonly property string artist: on ? face.host.mArtist : "Pon algo de música"

            // fondo teñido por la portada
            Item {
                id: tint
                anchors.fill: parent
                Rectangle { id: tintMask; anchors.fill: parent; radius: card.radius; visible: false; layer.enabled: true }
                Item {
                    id: tintSrc
                    anchors.fill: parent; visible: false; layer.enabled: true
                    Rectangle {
                        anchors.fill: parent
                        gradient: Gradient {
                            GradientStop { position: 0; color: "#fa586a" }
                            GradientStop { position: 1; color: "#8e1f3c" }
                        }
                    }
                    Image { id: wash; anchors.fill: parent; source: music.art; sourceSize: Qt.size(48, 48); fillMode: Image.PreserveAspectCrop; smooth: true; asynchronous: true }
                    Rectangle { anchors.fill: parent; color: "#000000"; opacity: wash.status === Image.Ready ? 0.45 : 0.12 }
                }
                MultiEffect { anchors.fill: parent; source: tintSrc; maskEnabled: true; maskSource: tintMask; maskThresholdMin: 0.5; maskSpreadAtMin: 1; blurEnabled: wash.status === Image.Ready; blur: 1; blurMax: 48; autoPaddingEnabled: false }
                opacity: face.frosted || !face.solid ? 0.64 : 0.94
            }
            // portada
            Redonda {
                id: cover
                x: face.v === 1 ? 50 : (face.v === 2 ? 14 : 16); y: face.v === 1 ? 16 : (face.v === 2 ? 14 : 16)
                width: face.v === 1 ? 230 : (face.v === 2 ? 66 : 76); height: width
                radius: face.v === 1 ? 16 : 10
                source: face.kind === "music" ? music.art : ""
                scale: music.on && face.host.mStatus === "Playing" ? 1 : 0.9      // como Apple Music al pausar
                Behavior on scale { NumberAnimation { duration: 420; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.04, 0, 0.08, 0.222, 0.12, 0.422, 0.173, 0.688, 0.227, 0.909, 0.28, 1.006, 0.347, 1.128, 0.413, 1.1, 0.48, 1.07, 0.56, 1.034, 0.64, 1, 0.72, 0.993, 0.813, 0.986, 0.907, 1, 1, 1] } }
                Rectangle {
                    anchors.fill: parent; radius: cover.radius; visible: !cover.ready; color: "#33ffffff"
                    Text { anchors.centerIn: parent; text: "\u266b"; color: "white"; font.pixelSize: parent.width * 0.42 }
                }
            }
            Letra {
                x: face.v === 0 ? 106 : 18; y: face.v === 0 ? 24 : (face.v === 1 ? 254 : 92)
                width: face.v === 0 ? 206 : (face.v === 1 ? 292 : 122)
                text: music.title; color: "white"; font.pixelSize: face.v === 2 ? 13 : 15; font.weight: Font.Bold
            }
            Letra {
                x: face.v === 0 ? 106 : 18; y: face.v === 0 ? 46 : (face.v === 1 ? 274 : 110)
                width: face.v === 0 ? 206 : (face.v === 1 ? 160 : 122)
                text: music.artist; color: "#bfffffff"; font.pixelSize: face.v === 2 ? 11 : 13
            }
            // avance
            Item {
                visible: face.v !== 2
                x: 18; y: face.v === 0 ? 100 : 294; width: parent.width - 36; height: 18
                Rectangle {
                    width: parent.width; height: bar.pressed ? 8 : 5; radius: height / 2; color: "#40ffffff"
                    Behavior on height { NumberAnimation { duration: 140 } }
                    Rectangle { width: music.len > 0 ? parent.width * Math.min(1, music.pos / music.len) : 0; height: parent.height; radius: height / 2; color: "white" }
                }
                Letra { y: 8; visible: face.v === 0; text: face.mmss(music.pos); color: "#99ffffff"; font.pixelSize: 9 }
                Letra { y: 8; visible: face.v === 0; anchors.right: parent.right; text: "-" + face.mmss(music.len - music.pos); color: "#99ffffff"; font.pixelSize: 9 }
                MouseArea {
                    id: bar; anchors.fill: parent; anchors.margins: -4
                    onClicked: (m) => {
                        if (music.len <= 0) return
                        var t = Math.max(0, Math.min(1, (m.x - 4) / parent.width)) * music.len
                        face.host.mPos = t
                        face.host.mediaCmd("playerctl position " + t.toFixed(1))
                    }
                }
            }
            Row {
                visible: face.v !== 2
                x: face.v === 0 ? (parent.width - width) / 2 : parent.width - width - 14
                y: face.v === 0 ? 121 : 304
                spacing: face.v === 0 ? 34 : 2
                Repeater {
                    model: ["previous", "play-pause", "next"]
                    delegate: Tecla { required property string modelData; accion: modelData; lado: face.v === 0 ? 28 : 24 }
                }
            }
            Tecla { visible: face.v === 2; accion: "play-pause"; lado: 30; anchors.right: parent.right; anchors.rightMargin: 12; y: 16 }
        }
        // ----- sistema -----
        Row {
            anchors.centerIn: parent; spacing: 16
            visible: face.kind === "system" && face.v === 0
            Aro { nombre: "Procesador"; valor: face.sys ? face.sys.cpu : 0; tinta: "#0a84ff" }
            Aro { nombre: "Memoria"; valor: face.sys ? face.sys.ram : 0; tinta: "#bf5af2" }
            Aro { nombre: "Disco"; valor: face.sys ? face.sys.disk : 0; tinta: "#ff9f0a" }
        }
        Column {
            anchors.centerIn: parent; spacing: 6
            visible: face.kind === "system" && face.v === 1
            Aro { anchors.horizontalCenter: parent.horizontalCenter; nombre: "Memoria"; valor: face.sys ? face.sys.ram : 0; tinta: "#bf5af2" }
            Letra { anchors.horizontalCenter: parent.horizontalCenter; text: face.sys ? face.sys.ramUsed + " de " + face.sys.ramTotal + " GB" : ""; font.pixelSize: 11; opacity: 0.7 }
        }
        // ----- fotos -----
        Item {
            id: album
            anchors.fill: parent
            visible: face.kind === "photo"
            property int at: 0
            property bool second: false
            readonly property var list: face.kind === "photo" && face.photos ? face.photos : []
            onListChanged: { at = 0; second = false; a.source = list.length ? face.url(list[0]) : ""; b.source = "" }
            Timer {
                interval: 20000; repeat: true; running: album.visible && album.list.length > 1
                onTriggered: {
                    album.at = (album.at + 1) % album.list.length
                    var next = album.second ? a : b
                    next.source = face.url(album.list[album.at])
                    album.second = !album.second
                }
            }
            Redonda { id: a; anchors.fill: parent; radius: card.radius; opacity: album.second ? 0 : 1; Behavior on opacity { NumberAnimation { duration: 900 } } }
            Redonda { id: b; anchors.fill: parent; radius: card.radius; opacity: album.second ? 1 : 0; Behavior on opacity { NumberAnimation { duration: 900 } } }
            Letra { anchors.centerIn: parent; visible: !album.list.length; text: "Sin fotos aquí"; font.pixelSize: 12; opacity: 0.7 }
        }
        // ----- progreso -----
        Item {
            anchors.fill: parent; anchors.topMargin: 24
            visible: face.kind === "progress" && face.v === 0
            readonly property real part: (face.now - new Date(face.now.getFullYear(), 0, 1)) / (new Date(face.now.getFullYear() + 1, 0, 1) - new Date(face.now.getFullYear(), 0, 1))
            Letra { x: 20; y: 16; text: "Año " + face.now.getFullYear(); font.pixelSize: 15; font.weight: Font.Bold }
            Letra { anchors.right: parent.right; anchors.rightMargin: 20; y: 16; text: Math.floor(parent.part * 100) + "%"; font.pixelSize: 15; color: "#64d2ff"; font.weight: Font.Bold }
            Grid {
                x: 20; y: 46; columns: 26; spacing: 4.6
                Repeater {
                    model: 52
                    Rectangle { required property int index; width: 6.6; height: 16; radius: 3.3; color: index < Math.floor(parent.parent.part * 52) ? "#64d2ff" : Qt.alpha(Kirigami.Theme.textColor, 0.16) }
                }
            }
            Letra { x: 20; y: 86; text: "Cada barra es una semana"; font.pixelSize: 10; opacity: 0.6 }
        }
        Item {
            anchors.fill: parent
            visible: face.kind === "progress" && face.v === 1
            Aro { anchors.centerIn: parent; anchors.verticalCenterOffset: -6; scale: 1.25; nombre: ""; valor: Math.round((face.now.getHours() * 60 + face.now.getMinutes()) / 14.4); tinta: "#30d158" }
            Letra { anchors.horizontalCenter: parent.horizontalCenter; y: 136; text: "del día"; font.pixelSize: 11; opacity: 0.7 }
        }
        // ----- clima por horas y semana -----
        Item {
            id: horas
            anchors.fill: parent
            visible: face.kind === "weather" && face.v === 3
            readonly property bool ok: face.host !== null && face.host.wxTemp > -900
            readonly property var lista: ok ? face.host.wxHourly.slice(0, 6) : []
            Letra { x: 18; y: 14; width: 200; text: horas.ok ? face.host.wxCity : "Clima"; font.pixelSize: 14; font.weight: Font.DemiBold }
            Letra { anchors.right: parent.right; anchors.rightMargin: 18; y: 10; text: horas.ok ? Math.round(face.host.wxTemp) + "°" : "--"; font.pixelSize: 26; font.weight: Font.Light }
            Row {
                x: (parent.width - width) / 2; y: 54
                Repeater {
                    model: horas.lista
                    delegate: Column {
                        required property var modelData
                        width: 50.6; spacing: 6
                        Letra { anchors.horizontalCenter: parent.horizontalCenter; text: modelData.h + " h"; font.pixelSize: 11; opacity: 0.7 }
                        WeatherGlyph { anchors.horizontalCenter: parent.horizontalCenter; width: 30; height: 30; code: modelData.c; day: modelData.d !== 0 }
                        Letra { anchors.horizontalCenter: parent.horizontalCenter; text: modelData.t + "°"; font.pixelSize: 15; font.weight: Font.DemiBold }
                    }
                }
            }
        }
        Item {
            id: semana
            anchors.fill: parent
            visible: face.kind === "weather" && face.v === 4
            readonly property bool ok: face.host !== null && face.host.wxTemp > -900
            readonly property var lista: ok ? face.host.wxDaily.slice(0, 5) : []
            readonly property int frio: lista.reduce(function (m, d) { return Math.min(m, d.min) }, 99)
            readonly property int calor: lista.reduce(function (m, d) { return Math.max(m, d.max) }, -99)
            Letra { x: 18; y: 14; width: 290; text: semana.ok ? face.host.wxCity : "Clima"; font.pixelSize: 14; font.weight: Font.DemiBold }
            Column {
                x: 19; y: 48
                Repeater {
                    model: semana.lista
                    delegate: Item {
                        id: dia
                        required property var modelData
                        required property int index
                        width: 292; height: 52
                        Letra {
                            anchors.verticalCenter: parent.verticalCenter; width: 48; font.pixelSize: 13
                            text: dia.index === 0 ? "Hoy" : new Date(dia.modelData.date + "T12:00:00").toLocaleDateString(Qt.locale("es_MX"), "ddd")
                        }
                        WeatherGlyph { x: 52; anchors.verticalCenter: parent.verticalCenter; width: 26; height: 26; code: dia.modelData.c; day: true }
                        Letra { x: 88; anchors.verticalCenter: parent.verticalCenter; text: dia.modelData.min + "°"; font.pixelSize: 13; opacity: 0.6 }
                        Rectangle {
                            x: 120; anchors.verticalCenter: parent.verticalCenter; width: 130; height: 5; radius: 2.5; color: Qt.alpha(Kirigami.Theme.textColor, 0.16)
                            readonly property real tramo: Math.max(1, semana.calor - semana.frio)
                            Rectangle {
                                x: parent.width * (dia.modelData.min - semana.frio) / parent.tramo
                                width: Math.max(6, parent.width * (dia.modelData.max - dia.modelData.min) / parent.tramo); height: 5; radius: 2.5
                                gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position: 0; color: "#64d2ff" } GradientStop { position: 1; color: "#ff9f0a" } }
                            }
                        }
                        Letra { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; text: dia.modelData.max + "°"; font.pixelSize: 13; font.weight: Font.DemiBold }
                    }
                }
            }
        }
        // ----- disco -----
        Item {
            id: disco
            anchors.fill: parent
            visible: face.kind === "system" && face.v === 2
            readonly property int pct: face.sys ? face.sys.disk : 0
            Letra { x: 20; y: 11; text: "Disco"; font.pixelSize: 14; font.weight: Font.DemiBold }
            Letra { anchors.right: parent.right; anchors.rightMargin: 20; y: 8; text: disco.pct + "% usado"; font.pixelSize: 18; font.weight: Font.DemiBold }
            Rectangle {
                x: 20; y: 40; width: parent.width - 40; height: 20; radius: 10; color: Qt.alpha(Kirigami.Theme.textColor, 0.14)
                Rectangle { width: Math.max(20, parent.width * disco.pct / 100); height: 20; radius: 10; color: disco.pct >= 90 ? "#ff453a" : "#ff9f0a" }
            }
        }
        // ----- reloj mundial -----
        Item {
            id: mundo
            anchors.fill: parent
            visible: face.kind === "world"
            readonly property var ciudades: face.extra && face.extra.ciudades ? face.extra.ciudades : []
            function alli(c) { return new Date(face.now.getTime() + (c.desfase + face.now.getTimezoneOffset()) * 60000) }
            function diferencia(c) {
                var h = (c.desfase + face.now.getTimezoneOffset()) / 60
                return h === 0 ? "Misma hora" : (h > 0 ? "+" : "") + h + " h"
            }
            Column {
                visible: face.v === 0
                x: 20; y: 12
                Repeater {
                    model: face.v === 0 ? mundo.ciudades : []
                    delegate: Item {
                        required property var modelData
                        width: 288; height: 34
                        Letra { anchors.verticalCenter: parent.verticalCenter; width: 150; text: modelData.nombre; font.pixelSize: 14; font.weight: Font.DemiBold }
                        Letra { x: 156; anchors.verticalCenter: parent.verticalCenter; text: mundo.diferencia(modelData); font.pixelSize: 11; opacity: 0.6 }
                        Letra { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; text: mundo.alli(modelData).toLocaleTimeString(Qt.locale(), "h:mm"); font.pixelSize: 22; font.weight: Font.Light }
                    }
                }
            }
            Column {
                visible: face.v === 1 && mundo.ciudades.length > 0
                anchors.centerIn: parent; spacing: 2
                readonly property var c: mundo.ciudades.length ? mundo.ciudades[0] : ({ nombre: "", desfase: 0 })
                Letra { anchors.horizontalCenter: parent.horizontalCenter; width: Math.min(implicitWidth, 130); text: parent.c.nombre; font.pixelSize: 13; font.weight: Font.Bold; color: "#64d2ff" }
                Letra { anchors.horizontalCenter: parent.horizontalCenter; text: mundo.alli(parent.c).toLocaleTimeString(Qt.locale(), "h:mm"); font.pixelSize: 46; font.weight: Font.Light }
                Letra { anchors.horizontalCenter: parent.horizontalCenter; text: mundo.diferencia(parent.c); font.pixelSize: 11; opacity: 0.6 }
            }
        }
        // ----- la última nota -----
        Item {
            id: nota
            anchors.fill: parent
            visible: face.kind === "note"
            readonly property var n: face.extra ? face.extra.nota : null
            Rectangle { x: 16; y: 16; width: 8; height: 8; radius: 4; color: "#ffd60a" }
            Letra { x: 30; y: 11; width: parent.width - 44; text: nota.n ? (nota.n.titulo || "Sin título") : "Notas"; font.pixelSize: 13; font.weight: Font.Bold }
            Letra {
                x: 16; y: 36; width: parent.width - 32; height: parent.height - 46
                wrapMode: Text.Wrap; maximumLineCount: 7; clip: true
                text: nota.n ? nota.n.texto : "Aún no tienes notas. Toca para escribir una."
                font.pixelSize: 12; opacity: 0.85
            }
            MouseArea { anchors.fill: parent; enabled: face.kind === "note"; onClicked: if (face.host) face.host.mediaCmd("gtk-launch org.islaui.notas") }
        }
        // ----- accesos a las apps de IslaUI -----
        Item {
            anchors.fill: parent
            visible: face.kind === "apps"
            Grid {
                anchors.centerIn: parent
                columns: face.v === 0 ? 6 : 2
                spacing: face.v === 0 ? 8 : 18
                Repeater {
                    model: face.kind !== "apps" ? [] : face.v === 0
                           ? [["archivos", "tahoe-files"], ["terminal", "terminal-isla"], ["musica", "org.islaui.musica"], ["notas", "org.islaui.notas"], ["reloj", "org.islaui.reloj"], ["configuracion", "io.github.cristal.settings"]]
                           : [["archivos", "tahoe-files"], ["musica", "org.islaui.musica"], ["notas", "org.islaui.notas"], ["configuracion", "io.github.cristal.settings"]]
                    delegate: Item {
                        id: acceso
                        required property var modelData
                        width: face.v === 0 ? 42 : 54; height: width
                        scale: am.pressed ? 0.88 : (am.containsMouse ? 1.1 : 1)
                        Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutBack } }
                        Kirigami.Icon { anchors.fill: parent; roundToIconSize: false; source: "islaui-" + acceso.modelData[0] }
                        MouseArea { id: am; anchors.fill: parent; hoverEnabled: true; onClicked: if (face.host) face.host.mediaCmd("gtk-launch " + acceso.modelData[1]) }
                    }
                }
            }
        }
        // ----- cuenta atrás -----
        Item {
            id: falta
            anchors.fill: parent
            visible: face.kind === "count"
            readonly property int hastaSabado: (6 - face.now.getDay() + 7) % 7
            readonly property bool finde: face.now.getDay() === 0 || face.now.getDay() === 6
            readonly property int hastaAnio: Math.round((new Date(face.now.getFullYear() + 1, 0, 1) - new Date(face.now.getFullYear(), face.now.getMonth(), face.now.getDate())) / 86400000)
            readonly property int dias: face.v === 0 ? (finde ? 0 : hastaSabado) : hastaAnio
            Letra { anchors.horizontalCenter: parent.horizontalCenter; y: 16; text: face.v === 0 ? "Fin de semana" : String(face.now.getFullYear() + 1); font.pixelSize: 14; font.weight: Font.Bold; color: face.v === 0 ? "#30d158" : "#bf5af2" }
            Letra { anchors.horizontalCenter: parent.horizontalCenter; y: 36; text: face.v === 0 && falta.finde ? "¡Ya!" : falta.dias; font.pixelSize: 66; font.weight: Font.Light }
            Letra { anchors.horizontalCenter: parent.horizontalCenter; y: 124; text: face.v === 0 && falta.finde ? "Disfrútalo" : (falta.dias === 1 ? "día" : "días"); font.pixelSize: 13; opacity: 0.75 }
        }
        // ----- fase de la luna -----
        Item {
            id: luna
            anchors.fill: parent
            visible: face.kind === "moon"
            // edad en días desde una luna nueva conocida (6 de enero de 2000), sobre el mes sinódico
            readonly property real fase: (((face.now.getTime() - Date.UTC(2000, 0, 6, 18, 14)) / 86400000 / 29.530588853) % 1 + 1) % 1
            readonly property string nombre: ["Luna nueva", "Creciente", "Cuarto creciente", "Gibosa creciente", "Luna llena", "Gibosa menguante", "Cuarto menguante", "Menguante"][Math.round(fase * 8) % 8]
            Canvas {
                id: disco2
                anchors.horizontalCenter: parent.horizontalCenter; y: 18; width: 86; height: 86
                property real f: luna.fase
                onFChanged: requestPaint()
                onPaint: {
                    var c = getContext("2d"), r = 41, x = 43, y = 43, k = Math.cos(2 * Math.PI * f), lado = f < 0.5 ? 1 : -1
                    c.reset()
                    c.fillStyle = "rgba(127,127,127,0.35)"; c.beginPath(); c.arc(x, y, r, 0, 2 * Math.PI); c.fill()
                    // la parte iluminada: medio disco y una elipse que se le suma o se le quita
                    c.fillStyle = "#f4f1dc"; c.beginPath()
                    var i, a
                    for (i = 0; i <= 40; i++) { a = -Math.PI / 2 + Math.PI * i / 40; c.lineTo(x + lado * r * Math.cos(a), y + r * Math.sin(a)) }
                    for (i = 40; i >= 0; i--) { a = -Math.PI / 2 + Math.PI * i / 40; c.lineTo(x + lado * r * k * Math.cos(a), y + r * Math.sin(a)) }
                    c.closePath(); c.fill()
                }
            }
            Letra { anchors.horizontalCenter: parent.horizontalCenter; y: 116; text: luna.nombre; font.pixelSize: 12; font.weight: Font.DemiBold }
            Letra { anchors.horizontalCenter: parent.horizontalCenter; y: 134; text: Math.round((1 - Math.cos(2 * Math.PI * luna.fase)) * 50) + "% iluminada"; font.pixelSize: 10; opacity: 0.6 }
        }
    }
}
