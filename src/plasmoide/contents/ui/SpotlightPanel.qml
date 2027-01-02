// El contenido de Faro: barra, apps por categorías y resultados de la búsqueda.
import QtQuick
import org.kde.kirigami as Kirigami

Rectangle {
    id: panel
    property bool isGlass: true
    property var groups: []                 // [{title, apps: [{name, icon, path}]}]
    property var results: null              // modelo de resultados (KRunner)
    property alias query: field.text
    property string expanded: ""            // categoría abierta con «Mostrar todo»
    property bool glassy: true
    signal launch(string path)
    signal run(int row)
    signal dismiss()
    signal assistant(string text)

    readonly property color ink: Kirigami.Theme.textColor
    readonly property color faint: Qt.alpha(ink, 0.55)
    property bool clipMode: false           // historial del portapapeles
    property var clips: []
    signal wantClips()
    signal paste(string text)
    readonly property var shownClips: {
        var f = field.text.toLowerCase()
        return clips.filter(function (c) { return c.toLowerCase().indexOf(f) >= 0 }).slice(0, 60)
    }
    onClipModeChanged: if (clipMode) wantClips()
    // «timer 10», «temporizador 90 s», «timer 1 h»
    readonly property int timerSecs: {
        var m = field.text.match(/^\s*(?:timer|temporizador)\s+(\d+(?:[.,]\d+)?)\s*(h|horas?|m|min|mins|minutos?|s|seg|segundos?)?\s*$/i)
        if (!m) return 0
        var u = (m[2] || "m").charAt(0).toLowerCase()
        return Math.min(86400, Math.round(parseFloat(m[1].replace(",", ".")) * (u === "h" ? 3600 : (u === "s" ? 1 : 60))))
    }
    readonly property bool searching: field.text !== ""

    function reset() { field.text = ""; clipMode = false; expanded = ""; flick.contentY = 0; list.currentIndex = 0; field.forceActiveFocus() }
    function accept() {
        if (timerSecs > 0) { assistant("@timer:" + timerSecs); return }
        if (clipMode) { if (shownClips.length) paste(shownClips[0]); return }
        if (searching) { if (list.count > 0) run(list.currentIndex); return }
        if (groups.length && groups[0].apps.length) launch(groups[0].apps[0].path)
    }

    width: 660
    height: 640
    radius: 30
    color: Qt.alpha(Kirigami.Theme.backgroundColor, glassy ? 0.55 : 0.97)

    MouseArea { anchors.fill: parent }      // un clic dentro no cierra

    Item {
        id: head
        x: 22; width: parent.width - 44; height: 68
        Kirigami.Icon { id: lens; width: 24; height: 24; anchors.verticalCenter: parent.verticalCenter; source: "search-symbolic"; color: panel.faint; isMask: true }
        Rectangle {
            id: clipBtn
            anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
            width: 36; height: 36; radius: 18
            color: panel.clipMode ? Kirigami.Theme.highlightColor : Qt.alpha(panel.ink, clipArea.containsMouse ? 0.18 : 0.09)
            Kirigami.Icon { anchors.centerIn: parent; width: 18; height: 18; source: "edit-paste-symbolic"; isMask: true; color: panel.clipMode ? "white" : panel.ink }
            MouseArea { id: clipArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: { panel.clipMode = !panel.clipMode; field.text = ""; field.forceActiveFocus() } }
        }
        TextInput {
            id: field
            anchors { left: lens.right; leftMargin: 14; right: clipBtn.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
            color: panel.ink
            selectionColor: Kirigami.Theme.highlightColor
            font.pixelSize: 22
            clip: true
            onTextChanged: { list.currentIndex = 0; if (!activeFocus || cursorPosition === 0) cursorPosition = length }
            Keys.onEscapePressed: { if (text !== "") text = ""; else panel.dismiss() }
            Keys.onDownPressed: list.incrementCurrentIndex()
            Keys.onUpPressed: list.decrementCurrentIndex()
            Keys.onReturnPressed: (e) => { if (e.modifiers & Qt.ControlModifier) panel.assistant(text); else panel.accept() }
            Keys.onEnterPressed: (e) => { if (e.modifiers & Qt.ControlModifier) panel.assistant(text); else panel.accept() }
            Text { visible: field.text === ""; text: panel.clipMode ? "Buscar en lo copiado" : "Buscar"; color: Qt.alpha(panel.ink, 0.35); font.pixelSize: 22; anchors.verticalCenter: parent.verticalCenter }
        }
    }
    Rectangle { x: 22; y: 68; width: parent.width - 44; height: 1; color: Qt.alpha(panel.ink, 0.12) }

    // temporizador escrito
    Rectangle {
        visible: panel.timerSecs > 0
        z: 5; x: 14; y: 76; width: parent.width - 28; height: 56; radius: 16; color: Kirigami.Theme.highlightColor
        Text {
            x: 16; anchors.verticalCenter: parent.verticalCenter; color: "white"; font.pixelSize: 16
            text: "\u23F1  Iniciar temporizador de " + (panel.timerSecs >= 60 ? Math.round(panel.timerSecs / 6) / 10 + " min" : panel.timerSecs + " s") + "   \u21B5"
        }
        MouseArea { anchors.fill: parent; onClicked: panel.accept() }
    }
    // lo copiado
    ListView {
        id: clipList
        visible: panel.clipMode
        anchors { fill: parent; topMargin: 76; bottomMargin: 14; leftMargin: 14; rightMargin: 14 }
        clip: true; spacing: 4
        model: panel.shownClips
        boundsBehavior: Flickable.StopAtBounds
        delegate: Rectangle {
            required property string modelData
            width: clipList.width; height: 52; radius: 14
            color: Qt.alpha(panel.ink, overClip.containsMouse ? 0.14 : 0.05)
            Text {
                x: 14; width: parent.width - 28; anchors.verticalCenter: parent.verticalCenter
                text: parent.modelData.slice(0, 300).replace(/\s+/g, " ").trim()
                textFormat: Text.PlainText; color: panel.ink; font.pixelSize: 13; maximumLineCount: 2; wrapMode: Text.Wrap; elide: Text.ElideRight
            }
            MouseArea { id: overClip; anchors.fill: parent; hoverEnabled: true; onClicked: panel.paste(parent.modelData) }
        }
        Text { anchors.centerIn: parent; visible: clipList.count === 0; text: "No hay texto copiado"; color: panel.faint; font.pixelSize: 14 }
    }

    Flickable {
        id: flick
        visible: !panel.searching && !panel.clipMode
        anchors { fill: parent; topMargin: 70; bottomMargin: 14; leftMargin: 14; rightMargin: 14 }
        contentHeight: col.height
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        Column {
            id: col
            width: flick.width
            Repeater {
                model: panel.groups
                delegate: Column {
                    id: section
                    required property var modelData
                    required property int index
                    readonly property bool all: panel.expanded === modelData.title
                    width: col.width
                    Item {
                        width: parent.width; height: 40
                        Rectangle { visible: section.index > 0; x: 8; width: parent.width - 16; height: 1; color: Qt.alpha(panel.ink, 0.12) }
                        Text { x: 8; y: 14; text: section.modelData.title; color: panel.faint; font.pixelSize: 14; font.weight: Font.DemiBold }
                        Text {
                            visible: section.modelData.apps.length > 5
                            anchors { right: parent.right; rightMargin: 8 }
                            y: 15
                            text: section.all ? "Mostrar menos" : "Mostrar todo"
                            color: panel.faint; font.pixelSize: 12
                            MouseArea { anchors.fill: parent; anchors.margins: -6; cursorShape: Qt.PointingHandCursor
                                        onClicked: panel.expanded = section.all ? "" : section.modelData.title }
                        }
                    }
                    Grid {
                        columns: 5
                        Repeater {
                            model: section.all ? section.modelData.apps : section.modelData.apps.slice(0, 5)
                            delegate: Item {
                                id: cell
                                required property var modelData
                                width: Math.floor(col.width / 5); height: 108
                                Rectangle { anchors.fill: parent; anchors.margins: 3; radius: 18; color: Qt.alpha(panel.ink, over.containsMouse ? 0.10 : 0) }
                                Kirigami.Icon {
                                    width: 60; height: 60; y: 12; anchors.horizontalCenter: parent.horizontalCenter
                                    source: cell.modelData.icon
                                    roundToIconSize: false      // si no, baja a 48 y los animables se ven más grandes
                                    visible: !vivo.active
                                    scale: over.pressed ? 0.9 : 1
                                    Behavior on scale { NumberAnimation { duration: 90 } }
                                }
                                Loader {
                                    id: vivo
                                    width: 60; height: 60; y: 12; anchors.horizontalCenter: parent.horizontalCenter
                                    readonly property string app: clases.cual(cell.modelData.path)
                                    active: app !== ""
                                    scale: over.pressed ? 0.9 : 1
                                    Behavior on scale { NumberAnimation { duration: 90 } }
                                    sourceComponent: IconoVivo { app: vivo.app }
                                }
                                Text {
                                    x: 6; y: 80; width: parent.width - 12
                                    text: cell.modelData.name
                                    color: panel.ink; font.pixelSize: 12
                                    horizontalAlignment: Text.AlignHCenter
                                    elide: Text.ElideRight
                                }
                                MouseArea { id: over; anchors.fill: parent; hoverEnabled: true
                                            onClicked: { if (vivo.item) vivo.item.animar(); abrir.restart() } }
                                // Faro se cierra al abrir: que la animación alcance a verse
                                Timer { id: abrir; interval: vivo.active ? 420 : 0; onTriggered: panel.launch(cell.modelData.path) }
                            }
                        }
                    }
                }
            }
        }
    }

    IconoVivo { id: clases; visible: false }

    ListView {
        id: list
        visible: panel.searching && !panel.clipMode && panel.timerSecs === 0
        anchors { fill: parent; topMargin: 74; bottomMargin: 14; leftMargin: 14; rightMargin: 14 }
        clip: true
        model: panel.results
        keyNavigationWraps: true
        highlightMoveDuration: 0
        boundsBehavior: Flickable.StopAtBounds
        section.property: "category"
        section.delegate: Item {
            required property string section
            width: list.width; height: 32
            Text { x: 10; y: 11; text: parent.section; color: panel.faint; font.pixelSize: 13; font.weight: Font.DemiBold }
        }
        delegate: Rectangle {
            id: row
            required property var model
            required property int index
            readonly property bool current: ListView.isCurrentItem
            width: list.width; height: 48; radius: 14
            color: current ? Kirigami.Theme.highlightColor : "transparent"
            Kirigami.Icon { x: 10; width: 32; height: 32; anchors.verticalCenter: parent.verticalCenter; source: row.model.decoration }
            Text {
                id: title
                x: 54; anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, row.width - 70)
                text: row.model.display || ""
                textFormat: Text.PlainText
                color: row.current ? "white" : panel.ink; font.pixelSize: 15
                elide: Text.ElideRight
            }
            Text {
                anchors { left: title.right; leftMargin: 10; right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                text: row.model.subtext || ""
                textFormat: Text.PlainText
                color: row.current ? Qt.rgba(1, 1, 1, 0.75) : panel.faint; font.pixelSize: 12
                elide: Text.ElideRight
            }
            MouseArea { anchors.fill: parent; hoverEnabled: true; onPositionChanged: list.currentIndex = row.index; onClicked: panel.run(row.index) }
        }
    }
}
