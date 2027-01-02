// Columna de IslaStage: las apps guardadas, en miniaturas apiladas e inclinadas. Un clic las pone en escena.
import QtQuick
import "turno.js" as Turno
import QtQuick.Window
import org.kde.kirigami as Kirigami
import org.kde.layershell as LayerShell
import org.kde.taskmanager as TaskManager
import org.kde.plasma.plasma5support as P5Support

Window {
    id: win
    property string scriptDir: ""
    property var targetScreen: null
    property bool todas: false              // encendido: cada monitor tiene su columna
    property bool extra: false              // columna de otro monitor: KWin solo lo maneja la principal
    property var pinFn: null
    property var remapFn: null
    property bool _wantVisible: true
    property bool _remapping: false
    property bool _sawPlaceholder: false
    property var groups: []                 // [{app, icon, wins: [{row, uuid, ratio}]}]
    property var hidden_: []                 // todas las guardadas, quepan o no en la columna
    property var jefe: null                  // la isla: ahí viven las apps marcadas, para todas las columnas
    readonly property var juntas: jefe ? jefe.stageJuntas : []
    readonly property string juntasTexto: juntas.join(" ")
    property bool acomoda: false             // al marcar una, se ponen lado a lado
    onJuntasTextoChanged: { acomoda = jefe !== null && jefe.stageAcomodar; if (_wantVisible) guion("on"); Qt.callLater(rebuild) }
    readonly property int strip: 184
    // la pantalla de IslaUI, desde el primer momento. «Screen» dice otra hasta que la ventana queda
    // fijada: la columna salía con las ventanas de la otra pantalla y al instante se vaciaba
    readonly property rect zona: targetScreen && targetScreen.width > 0
        ? Qt.rect(targetScreen.virtualX, targetScreen.virtualY, targetScreen.width, targetScreen.height)
        : Qt.rect(Screen.virtualX, Screen.virtualY, Screen.width, Screen.height)

    transientParent: null
    visible: false
    function syncVisible() {
        var want = _wantVisible && !_remapping && targetScreen !== null
        if (win.visible !== want) win.visible = want
    }
    function repinStage() {
        if (!targetScreen || !pinFn) return
        var need = _sawPlaceholder || (remapFn && remapFn(win, targetScreen))
        _sawPlaceholder = false
        if (!need) {
            pinFn(win, targetScreen)
            syncVisible()
            return
        }
        _remapping = true
        syncVisible()
        pinFn(win, targetScreen)
        remapBackStageT.restart()
    }
    Timer { id: remapBackStageT; interval: 60; onTriggered: { win._remapping = false; win.syncVisible(); Qt.callLater(win.rebuild) } }
    Timer { id: repinStageT; interval: 180; onTriggered: win.repinStage() }
    Connections {
        target: Qt.application
        function onScreensChanged() {
            if (!win.targetScreen) win._sawPlaceholder = true
            repinStageT.restart()
        }
    }
    onTargetScreenChanged: {
        if (!targetScreen) _sawPlaceholder = true
        repinStageT.restart()
    }
    color: "transparent"
    flags: Qt.FramelessWindowHint
    // sin ventanas encima se queda a la vista; si una la tapa (maximizada), se esconde
    // y vuelve al llevar el ratón al borde izquierdo
    property bool covered: false
    readonly property bool shown: !covered || hover.hovered
    readonly property int edge: visible && shown && piles.count > 0 ? 176 : 0     // los widgets se apartan de aquí
    property bool wide: true
    onShownChanged: if (shown) { shrink.stop(); wide = true } else shrink.restart()
    Timer { id: shrink; interval: 320; onTriggered: if (!win.shown) win.wide = false }
    width: wide ? strip : 3
    height: zona.height
    LayerShell.Window.scope: "stage"
    LayerShell.Window.layer: LayerShell.Window.LayerTop
    LayerShell.Window.anchors: LayerShell.Window.AnchorTop | LayerShell.Window.AnchorBottom | LayerShell.Window.AnchorLeft
    LayerShell.Window.exclusionZone: 0              // no le quita espacio a las ventanas ni a la barra
    LayerShell.Window.keyboardInteractivity: LayerShell.Window.KeyboardInteractivityNone

    TaskManager.VirtualDesktopInfo { id: desks }
    TaskManager.ActivityInfo { id: acts }
    TaskManager.TasksModel {
        id: tasks
        groupMode: TaskManager.TasksModel.GroupDisabled
        sortMode: TaskManager.TasksModel.SortDisabled
        filterByVirtualDesktop: true
        virtualDesktop: desks.currentDesktop
        filterByActivity: true
        activity: acts.currentActivity
        onCountChanged: Qt.callLater(win.rebuild)
        onDataChanged: Qt.callLater(win.rebuild)
        onRowsMoved: Qt.callLater(win.rebuild)
    }

    // en la columna, las apps que no tienen ninguna ventana a la vista
    function rebuild() {
        var by = {}, order = [], over = false
        for (var i = 0; i < seen.count; i++) {
            var it = seen.itemAt(i)
            if (!it || it.model.IsWindow !== true) continue
            var g = it.model.Geometry
            if (g && g.width > 0) {                 // cada columna guarda las de su monitor
                var cx = g.x + g.width / 2, cy = g.y + g.height / 2
                if (cx < zona.x || cx >= zona.x + zona.width || cy < zona.y || cy >= zona.y + zona.height) continue
            }
            var app = it.model.AppName || it.model.display || "?"
            var id = String(it.model.AppId || "").replace(/\.desktop$/, "")
            if (!by[app]) { by[app] = { app: app, id: id, icon: it.model.decoration, wins: [], onStage: false }; order.push(by[app]) }
            if (it.model.IsMinimized !== true) by[app].onStage = true
            var l = it.model.WinIdList
            if (it.model.IsMinimized !== true && g && g.width > 0 && g.x < zona.x + strip - 8
                    && g.x + g.width > zona.x
                    && g.y < zona.y + zona.height && g.y + g.height > zona.y) over = true     // en otra pantalla no la tapa
            by[app].wins.push({ row: i, uuid: l && l.length ? String(l[0]) : "", ratio: g && g.width > 0 ? g.height / g.width : 0.62 })
        }
        // las marcadas siguen en la columna (arriba) aunque estén a la vista, para poder desmarcarlas
        var fijas = order.filter(function (a) { return win.juntas.indexOf(a.id) >= 0 })
        hidden_ = fijas.concat(order.filter(function (a) { return !a.onStage && win.juntas.indexOf(a.id) < 0 }))
        var next = hidden_.slice(0, Math.max(1, Math.floor((height - 40) / 150)))
        covered = over
        sync(next)
    }
    // la lista se actualiza sin rehacerse, para que las miniaturas entren, salgan y se recorran animadas
    property var apps: ({})
    function sync(next) {
        var all = Object.assign({}, apps), changed = false, names = next.map(function (a) { return a.app })
        var sig = function (a) { return a ? a.wins.map(function (w) { return w.uuid + "@" + w.row }).join(",") : "" }
        next.forEach(function (a) { if (sig(all[a.app]) !== sig(a)) { all[a.app] = a; changed = true } })
        if (changed) apps = all
        for (var i = piles.count - 1; i >= 0; i--) if (names.indexOf(piles.get(i).app) < 0) piles.remove(i)
        for (var k = 0; k < names.length; k++) {
            var at = -1
            for (var j = 0; j < piles.count; j++) if (piles.get(j).app === names[k]) at = j
            if (at < 0) piles.insert(Math.min(k, piles.count), { app: names[k] })
            else if (at !== k) piles.move(at, k, 1)
        }
    }
    ListModel { id: piles }
    Repeater { id: seen; model: tasks; delegate: Item { required property var model; visible: false } }

    // la casilla de cada miniatura: marcarla la deja a la vista junto a lo que ya estás usando
    function marcar(g) {
        if (!jefe || !g.id) return
        var l = juntas.slice(), i = l.indexOf(g.id)
        if (i >= 0) {
            l.splice(i, 1)
            if (l.length === 1) l = []                 // una sola no acompaña a nadie
            for (var k = 0; k < g.wins.length; k++) {  // la desmarcada vuelve a la columna
                var idx = tasks.makeModelIndex(g.wins[k].row)
                if (seen.itemAt(g.wins[k].row).model.IsMinimized !== true) tasks.requestToggleMinimized(idx)
            }
        } else {
            l.push(g.id)
            // junto con lo que está en escena en este monitor
            for (var j = 0; j < seen.count; j++) {
                var it = seen.itemAt(j)
                if (!it || it.model.IsWindow !== true || it.model.IsMinimized === true) continue
                var r = it.model.Geometry, id = String(it.model.AppId || "").replace(/\.desktop$/, "")
                if (r && r.width > 0 && (r.x + r.width / 2 < zona.x || r.x + r.width / 2 >= zona.x + zona.width)) continue
                if (id && l.indexOf(id) < 0) l.push(id)
            }
        }
        jefe.stageAcomodar = i < 0
        jefe.stageJuntas = l
    }
    function show_(g) {
        // la última usada queda delante
        for (var i = g.wins.length - 1; i >= 0; i--) tasks.requestActivate(tasks.makeModelIndex(g.wins[i].row))
    }

    P5Support.DataSource { id: exec; engine: "executable"; onNewData: (source, data) => disconnectSource(source) }
    // al cambiar de monitor (o su tamaño) las animaciones se vuelven a cargar apuntando ahí
    // las pantallas con columna: la de IslaUI y, con «Usar todos», las demás
    readonly property string pantalla: {
        var l = [[zona.x, zona.y, zona.width, zona.height]], s = Qt.application.screens
        for (var i = 0; todas && i < s.length; i++)
            if (s[i].width >= 64 && s[i].name !== "" && !(targetScreen && s[i].name === targetScreen.name))
                l.push([s[i].virtualX, s[i].virtualY, s[i].width, s[i].height])
        return l.map(function (r) { return r.map(Math.round).join(" ") }).join(" ")
    }
    onPantallaChanged: reapuntar.restart()
    Timer { id: reapuntar; interval: 500; onTriggered: if (win._wantVisible) { win.guion("on"); win.rebuild() } }
    function guion(on) {
        if (extra) return
        var antes = on === "on" ? "ISLA_JUNTAS='" + juntasTexto.replace(/[^A-Za-z0-9._ -]/g, "") + "' ISLA_ACOMODAR=" + (acomoda ? 1 : 0) + " " : ""
        acomoda = false
        exec.connectSource(antes + "sh '" + scriptDir.replace(/'/g, "'\\''") + "/stage.sh' " + on + (on === "on" ? " " + pantalla : "") + " # " + Turno.s("stage:94"))
    }
    Component.onCompleted: { if (pinFn && targetScreen) pinFn(win, targetScreen); syncVisible(); guion("on"); Qt.callLater(rebuild) }
    // al apagarlo, las ventanas guardadas se quedan minimizadas: vuelven desde el dock cuando quieras
    function stop() { guion("off"); _wantVisible = false; syncVisible() }
    HoverHandler { id: hover }
    ListView {
        id: column
        x: win.shown ? 18 : -win.strip
        Behavior on x { NumberAnimation { duration: 360; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.04, 0, 0.08, 0.137, 0.12, 0.274, 0.173, 0.456, 0.227, 0.639, 0.28, 0.759, 0.347, 0.909, 0.413, 0.974, 0.48, 1.002, 0.56, 1.037, 0.64, 1.026, 0.72, 1.019, 0.813, 1.012, 0.907, 1, 1, 1] } }
        width: 144
        height: piles.count * 146
        anchors.verticalCenter: parent.verticalCenter
        spacing: 22
        interactive: false
        model: piles
        add: Transition {
            SequentialAnimation {
                PropertyAction { property: "opacity"; value: 0 }
                PauseAnimation { duration: 180 }
                ParallelAnimation {
                    NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 260 }
                    NumberAnimation { property: "scale"; from: 0.7; to: 1; duration: 340; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.04, 0, 0.08, 0.222, 0.12, 0.422, 0.173, 0.688, 0.227, 0.909, 0.28, 1.006, 0.347, 1.128, 0.413, 1.1, 0.48, 1.07, 0.56, 1.034, 0.64, 1, 0.72, 0.993, 0.813, 0.986, 0.907, 1, 1, 1] }
                }
            }
        }
        remove: Transition {
            NumberAnimation { property: "opacity"; to: 0; duration: 220 }
            NumberAnimation { property: "scale"; to: 1.5; duration: 310; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.04, 0, 0.08, 0.137, 0.12, 0.274, 0.173, 0.456, 0.227, 0.639, 0.28, 0.759, 0.347, 0.909, 0.413, 0.974, 0.48, 1.002, 0.56, 1.037, 0.64, 1.026, 0.72, 1.019, 0.813, 1.012, 0.907, 1, 1, 1] }
            NumberAnimation { property: "x"; to: 90; duration: 310; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.04, 0, 0.08, 0.137, 0.12, 0.274, 0.173, 0.456, 0.227, 0.639, 0.28, 0.759, 0.347, 0.909, 0.413, 0.974, 0.48, 1.002, 0.56, 1.037, 0.64, 1.026, 0.72, 1.019, 0.813, 1.012, 0.907, 1, 1, 1] }
        }
        displaced: Transition {
            NumberAnimation { property: "y"; duration: 410; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.04, 0, 0.08, 0.137, 0.12, 0.274, 0.173, 0.456, 0.227, 0.639, 0.28, 0.759, 0.347, 0.909, 0.413, 0.974, 0.48, 1.002, 0.56, 1.037, 0.64, 1.026, 0.72, 1.019, 0.813, 1.012, 0.907, 1, 1, 1] }
            NumberAnimation { properties: "opacity,scale"; to: 1; duration: 200 }
        }
        delegate: Item {
                id: pile
                required property string app
                property var modelData: ({ app: app, icon: "", wins: [] })
                readonly property var live_: win.apps[app]
                onLive_Changed: if (live_) modelData = live_
                width: 144; height: 124

                Item {
                    anchors.fill: parent
                    scale: hit.containsMouse ? 1.08 : 1
                    Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.04, 0, 0.08, 0.137, 0.12, 0.274, 0.173, 0.456, 0.227, 0.639, 0.28, 0.759, 0.347, 0.909, 0.413, 0.974, 0.48, 1.002, 0.56, 1.037, 0.64, 1.026, 0.72, 1.019, 0.813, 1.012, 0.907, 1, 1, 1] } }

                Item {
                    anchors.fill: parent
                    transform: Rotation { origin.x: 72; origin.y: 62; axis { x: 0; y: 1; z: 0 } angle: hit.containsMouse ? 6 : 24; Behavior on angle { NumberAnimation { duration: 220; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.32, 0.72, 0, 1, 1, 1] } } }
                    // se dibuja al doble y con margen antes de inclinarlo: así los bordes no salen en escalera
                    Item {
                    id: lienzo
                    anchors.fill: parent; anchors.margins: -18
                    layer.enabled: true
                    layer.smooth: true
                    layer.textureSize: Qt.size(Math.ceil(width * 2 * Screen.devicePixelRatio), Math.ceil(height * 2 * Screen.devicePixelRatio))
                    Item {
                    x: 18; y: 18; width: 144; height: 124
                    Repeater {
                        model: pile.modelData.wins.slice(0, 3).reverse()
                        delegate: Item {
                            id: shot
                            required property var modelData
                            required property int index
                            readonly property int depth: Math.min(3, pile.modelData.wins.length) - 1 - index
                            width: 144 - depth * 14
                            height: Math.min(108, width * modelData.ratio)
                            x: depth * 12; y: (112 - height) / 2 - depth * 7
                            Rectangle {
                                anchors.fill: parent; radius: 9; color: "#e6232328"
                                border.width: 1; border.color: "#40ffffff"
                                visible: !(live.item && live.item.ready)
                            }
                            Loader {
                                id: live
                                anchors.fill: parent
                                source: "MissionThumb.qml"
                                onLoaded: item.winId = shot.modelData.uuid
                                // la ventana entera reducida a miniatura: con mapas intermedios no se rompe el detalle
                                layer.enabled: true
                                layer.smooth: true
                                layer.mipmap: true
                                layer.textureSize: Qt.size(Math.ceil(width * 3 * Screen.devicePixelRatio), Math.ceil(height * 3 * Screen.devicePixelRatio))
                            }
                        }
                    }
                    }
                    }
                }
                Kirigami.Icon { width: 40; height: 40; x: 2; anchors.bottom: parent.bottom; source: pile.modelData.icon }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter; anchors.top: parent.bottom
                    visible: hit.containsMouse; text: pile.modelData.app; color: "white"; font.pixelSize: 12; font.weight: Font.DemiBold
                    style: Text.Outline; styleColor: "#80000000"
                }
                MouseArea { id: hit; anchors.fill: parent; hoverEnabled: true; onClicked: win.show_(pile.modelData) }
                Rectangle {
                    id: casilla
                    readonly property bool puesta: win.juntas.indexOf(pile.modelData.id) >= 0
                    width: 22; height: 22; radius: 11; x: 0; y: 0
                    visible: !!win.jefe && !!pile.modelData.id && (puesta || hit.containsMouse || toque.containsMouse)
                    color: puesta ? Kirigami.Theme.highlightColor : "#b3202028"
                    border.width: 1.5; border.color: "#e6ffffff"
                    Text { anchors.centerIn: parent; visible: casilla.puesta; text: "\u2713"; color: "white"; font.pixelSize: 13; font.weight: Font.Bold }
                    MouseArea { id: toque; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; onClicked: win.marcar(pile.modelData) }
                }
                }
        }
    }
}
