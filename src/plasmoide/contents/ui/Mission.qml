// Mission Control de IslaUI: las ventanas salen de su sitio y se reparten sin encimarse; arriba, los escritorios.
import QtQuick
import QtQuick.Window
import org.kde.kirigami as Kirigami
import org.kde.layershell as LayerShell
import org.kde.taskmanager as TaskManager

Window {
    id: win
    property var targetScreen: null
    property var pinFn: null
    property bool open: false
    property real p: 0                     // 0: cada ventana en su sitio · 1: repartidas
    Behavior on p { NumberAnimation { duration: 380; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.32, 0.72, 0, 1, 1, 1] } }

    transientParent: null
    visible: open || closing.running
    color: "transparent"
    flags: Qt.FramelessWindowHint
    width: Screen.width
    height: Screen.height
    LayerShell.Window.scope: "mission"
    LayerShell.Window.layer: LayerShell.Window.LayerOverlay
    LayerShell.Window.anchors: LayerShell.Window.AnchorTop | LayerShell.Window.AnchorBottom | LayerShell.Window.AnchorLeft | LayerShell.Window.AnchorRight
    LayerShell.Window.exclusionZone: -1
    LayerShell.Window.keyboardInteractivity: open ? LayerShell.Window.KeyboardInteractivityExclusive : LayerShell.Window.KeyboardInteractivityNone
    function repin() { if (pinFn && targetScreen) pinFn(win, targetScreen) }
    Component.onCompleted: repin()
    onTargetScreenChanged: repin()
    Connections {
        target: Qt.application
        function onScreensChanged() { Qt.callLater(win.repin) }
    }

    function toggle() { if (open) close(); else show_() }
    function show_() {
        repin()
        closing.stop()
        open = true
        requestActivate()
        Qt.callLater(function () { win.relayout(); win.p = 1 })
    }
    function close() {
        if (!open) return
        open = false
        p = 0
        closing.restart()
    }
    Timer { id: closing; interval: 400 }
    Shortcut { sequence: "Escape"; onActivated: win.close() }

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
        onCountChanged: Qt.callLater(win.relayout)
    }

    // Reparte las ventanas en filas y elige el número de filas que las deja más grandes
    function arrange(rects, W, H) {
        var gap = 30, title = 30, best = null
        var order = rects.map(function (r, i) { return { i: i, x: r.x + r.width / 2, y: r.y + r.height / 2, w: r.width, h: r.height } })
        order.sort(function (a, b) { return a.y - b.y || a.x - b.x })
        for (var n = 1; n <= order.length; n++) {
            var total = order.reduce(function (s, o) { return s + o.w }, 0)
            var rows = [[]], acc = 0
            order.forEach(function (o) {
                if (rows[rows.length - 1].length && acc + o.w / 2 > total * rows.length / n && rows.length < n) rows.push([])
                rows[rows.length - 1].push(o)
                acc += o.w
            })
            var scale = 0.82, tall = 0
            rows.forEach(function (row) {
                var w = row.reduce(function (s, o) { return s + o.w }, 0)
                scale = Math.min(scale, (W - gap * (row.length - 1)) / w)
                tall += Math.max.apply(null, row.map(function (o) { return o.h }))
            })
            scale = Math.min(scale, (H - gap * (rows.length - 1) - title * rows.length) / tall)
            if (!best || scale > best.scale + 0.001) best = { scale: scale, rows: rows }
        }
        var out = []
        if (!best) return out
        var s = best.scale
        var heights = best.rows.map(function (row) { return Math.max.apply(null, row.map(function (o) { return o.h })) * s + title })
        var y = (H - heights.reduce(function (a, b) { return a + b }, 0) - gap * (best.rows.length - 1)) / 2
        best.rows.forEach(function (row, k) {
            row.sort(function (a, b) { return a.x - b.x })
            var x = (W - row.reduce(function (a, o) { return a + o.w * s }, 0) - gap * (row.length - 1)) / 2
            row.forEach(function (o) {
                out[o.i] = Qt.rect(x, y + (heights[k] - title - o.h * s) / 2, o.w * s, o.h * s)
                x += o.w * s + gap
            })
            y += heights[k] + gap
        })
        return out
    }
    readonly property real areaX: 50
    readonly property real areaY: 140
    function relayout() {
        var cards = [], rects = []
        for (var i = 0; i < rep.count; i++) {
            var c = rep.itemAt(i)
            if (c && c.shown) { cards.push(c); rects.push(c.from) }
        }
        var to = arrange(rects, width - 2 * areaX, height - areaY - 50)
        for (var k = 0; k < cards.length; k++)
            cards[k].to = Qt.rect(to[k].x + areaX, to[k].y + areaY, to[k].width, to[k].height)
    }

    Item {
        id: root
        anchors.fill: parent

        Rectangle {
            property bool isGlass: true
            property real radius: 0
            anchors.fill: parent
            color: Qt.rgba(0.04, 0.04, 0.07, frost.ok ? 0.42 : 0.86)
            opacity: win.p
        }
        MouseArea { anchors.fill: parent; onClicked: win.close() }

        // ---- escritorios ----
        Row {
            id: strip
            anchors.horizontalCenter: parent.horizontalCenter
            y: -110 + 128 * win.p
            spacing: 14
            Repeater {
                id: cards
                model: desks.desktopIds
                delegate: Column {
                    id: desk
                    required property var modelData
                    required property int index
                    readonly property bool current: String(desks.currentDesktop) === String(modelData)
                    spacing: 6
                    Rectangle {
                        width: 150; height: Math.round(150 * win.height / Math.max(1, win.width)); radius: 12
                        color: Qt.rgba(1, 1, 1, over.containsMouse ? 0.22 : 0.12)
                        border.width: desk.current ? 3 : 1
                        border.color: desk.current ? Kirigami.Theme.highlightColor : Qt.rgba(1, 1, 1, 0.28)
                        MouseArea { id: over; anchors.fill: parent; hoverEnabled: true; onClicked: desks.requestActivate(desk.modelData) }
                        Text { anchors.centerIn: parent; text: desk.index + 1; color: "white"; font.pixelSize: 24; font.weight: Font.Bold; opacity: 0.75 }
                        Rectangle {
                            x: -7; y: -7; width: 20; height: 20; radius: 10; color: "#d0303038"
                            visible: desks.numberOfDesktops > 1 && (over.containsMouse || kill.containsMouse)
                            Text { anchors.centerIn: parent; text: "\u2715"; color: "white"; font.pixelSize: 11 }
                            MouseArea { id: kill; anchors.fill: parent; hoverEnabled: true; onClicked: desks.requestRemoveDesktop(desk.index) }
                        }
                    }
                    Text {
                        width: 150; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
                        text: desks.desktopNames[desk.index] || ""; color: "white"; font.pixelSize: 12
                    }
                }
            }
            Rectangle {
                width: 46; height: Math.round(150 * win.height / Math.max(1, win.width)); radius: 12
                color: Qt.rgba(1, 1, 1, plus.containsMouse ? 0.22 : 0.10)
                Text { anchors.centerIn: parent; text: "+"; color: "white"; font.pixelSize: 26 }
                MouseArea { id: plus; anchors.fill: parent; hoverEnabled: true; onClicked: desks.requestCreateDesktop(desks.numberOfDesktops) }
            }
        }

        // ---- ventanas ----
        Repeater {
            id: rep
            model: tasks
            delegate: Item {
                id: card
                required property var model
                required property int index
                readonly property bool shown: model.IsWindow === true && model.IsMinimized !== true
                readonly property var geo: model.Geometry
                readonly property rect from: Qt.rect(geo.x - Screen.virtualX, geo.y - Screen.virtualY, Math.max(120, geo.width), Math.max(80, geo.height))
                property rect to: from
                readonly property real f: held.drag.active || dragged ? 1 : win.p
                property bool dragged: false
                property real dx: 0
                property real dy: 0
                Behavior on to { enabled: win.p > 0.99; PropertyAnimation { duration: 260; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.32, 0.72, 0, 1, 1, 1] } }
                visible: shown
                x: from.x + (to.x - from.x) * f + dx
                y: from.y + (to.y - from.y) * f + dy
                width: from.width + (to.width - from.width) * f
                height: from.height + (to.height - from.height) * f
                z: dragged ? 10 : (model.IsActive === true ? 2 : 1)
                scale: dragged ? 0.45 : 1
                Behavior on scale { NumberAnimation { duration: 160 } }
                onShownChanged: Qt.callLater(win.relayout)
                onFromChanged: Qt.callLater(win.relayout)

                function index_() { return tasks.makeModelIndex(card.index) }

                Rectangle {   // sombra y contorno al pasar el ratón
                    anchors.fill: parent; anchors.margins: -4; radius: 14
                    color: "transparent"; border.width: 4; border.color: Kirigami.Theme.highlightColor
                    opacity: held.containsMouse && !card.dragged ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: 120 } }
                }
                Rectangle {
                    anchors.fill: parent; radius: 10
                    color: "#d9222228"
                    visible: !(live.item && live.item.ready)
                    Kirigami.Icon { anchors.centerIn: parent; width: Math.min(96, parent.width * 0.4); height: width; source: card.model.decoration }
                }
                // la transmisión solo existe mientras la vista está abierta
                Loader {
                    id: live
                    anchors.fill: parent
                    active: card.shown && (win.open || closing.running)
                    source: "MissionThumb.qml"
                    onLoaded: item.winId = Qt.binding(function () { var l = card.model.WinIdList; return l && l.length ? String(l[0]) : "" })
                }
                MouseArea {
                    id: held
                    anchors.fill: parent
                    hoverEnabled: true
                    property point start
                    onPressed: (m) => start = mapToItem(root, m.x, m.y)
                    onPositionChanged: (m) => {
                        if (!pressed) return
                        var at = mapToItem(root, m.x, m.y)
                        if (!card.dragged && Math.abs(at.x - start.x) + Math.abs(at.y - start.y) < 12) return
                        card.dragged = true
                        card.dx = at.x - (card.to.x + card.to.width / 2)
                        card.dy = at.y - (card.to.y + card.to.height / 2)
                    }
                    onReleased: (m) => {
                        if (!card.dragged) { tasks.requestActivate(card.index_()); win.close(); return }
                        var at = mapToItem(root, m.x, m.y)
                        card.dragged = false; card.dx = 0; card.dy = 0
                        // ¿soltada sobre un escritorio?
                        for (var i = 0; i < cards.count; i++) {
                            var d = cards.itemAt(i), q = d.mapFromItem(root, at.x, at.y)
                            if (q.x >= 0 && q.y >= 0 && q.x <= d.width && q.y <= d.height) {
                                tasks.requestVirtualDesktops(card.index_(), [d.modelData])
                                return
                            }
                        }
                    }
                }
                Rectangle {   // cerrar
                    x: -10; y: -10; width: 26; height: 26; radius: 13; color: "#e6303038"; border.width: 1; border.color: "#50ffffff"
                    visible: win.p > 0.99 && !card.dragged && (held.containsMouse || shut.containsMouse)
                    Text { anchors.centerIn: parent; text: "\u2715"; color: "white"; font.pixelSize: 12 }
                    MouseArea { id: shut; anchors.fill: parent; hoverEnabled: true; onClicked: tasks.requestClose(card.index_()) }
                }
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter; anchors.top: parent.bottom; anchors.topMargin: 6
                    spacing: 6; opacity: card.dragged ? 0 : win.p
                    Kirigami.Icon { width: 18; height: 18; source: card.model.decoration }
                    Text { text: card.model.AppName || card.model.display || ""; color: "white"; font.pixelSize: 13; font.weight: Font.DemiBold }
                }
            }
        }
        Text {
            anchors.centerIn: parent; visible: tasks.count === 0; opacity: win.p
            text: "No hay ventanas en este escritorio"; color: "#b0ffffff"; font.pixelSize: 17
        }
    }
    Frost { id: frost; target: root; running: win.visible; interval: 16 }
}
