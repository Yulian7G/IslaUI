import QtQuick
import org.kde.kirigami as Kirigami

// Calendario del reloj: cristal líquido, entra en cascada como los demás paneles
Item {
    id: cal
    property bool appear: false
    property real ox: width / 2          // x del reloj dentro del panel
    property bool frosted: false
    property bool justo: false           // en la rejilla de widgets: ocupa exactamente su casilla
    readonly property color fg: Kirigami.Theme.textColor
    readonly property color accent: Kirigami.Theme.highlightColor
    readonly property var loc: Qt.locale("es_MX")
    property var today: new Date()
    property int year: today.getFullYear()
    property int month: today.getMonth()
    // 0 = domingo, 1 = lunes... según la región
    readonly property int firstDay: loc.firstDayOfWeek % 7
    readonly property int offset: (new Date(year, month, 1).getDay() - firstDay + 7) % 7

    implicitWidth: 312
    implicitHeight: 372

    function cap(t) { return t.charAt(0).toUpperCase() + t.slice(1) }
    function goToday() { today = new Date(); year = today.getFullYear(); month = today.getMonth() }
    function step(n) {
        var d = new Date(year, month + n, 1)
        year = d.getFullYear(); month = d.getMonth()
        slide.from = n * 18; slide.restart()
    }
    onAppearChanged: if (appear) goToday()

    Cascade { id: c; on: cal.appear }
    opacity: c.alpha
    transform: Scale { origin.x: cal.ox; origin.y: 0; xScale: c.size; yScale: xScale }
    Timer { interval: 30000; repeat: true; running: cal.appear; onTriggered: cal.today = new Date() }
    NumberAnimation { id: slide; target: days; property: "dx"; to: 0; duration: 310; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.04, 0, 0.08, 0.137, 0.12, 0.274, 0.173, 0.456, 0.227, 0.639, 0.28, 0.759, 0.347, 0.909, 0.413, 0.974, 0.48, 1.002, 0.56, 1.037, 0.64, 1.026, 0.72, 1.019, 0.813, 1.012, 0.907, 1, 1, 1] }

    component Chip: Rectangle {
        id: chip
        property bool isGlass: false
        property string text: ""
        signal clicked()
        width: 30; height: 30; radius: 15
        color: Qt.alpha(cal.fg, chm.containsMouse ? 0.20 : 0.10)
        scale: chm.pressed ? 0.9 : 1
        Behavior on scale { NumberAnimation { duration: 110 } }
        LiquidRim { radius: chip.radius }
        Text { anchors.centerIn: parent; anchors.verticalCenterOffset: -2; text: chip.text; color: cal.fg; font.pixelSize: 20 }
        MouseArea { id: chm; anchors.fill: parent; hoverEnabled: true; onClicked: chip.clicked() }
    }

    Rectangle {
        id: card
        property bool isGlass: true
        anchors.fill: parent
        anchors.margins: cal.justo ? 0 : 6
        radius: 28
        color: Qt.alpha(Kirigami.Theme.backgroundColor, cal.frosted ? 0.42 : 0.94)
        border.width: 1
        border.color: Qt.alpha(cal.fg, 0.14)
        LiquidRim { radius: card.radius }
    }
    WheelHandler {
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        property real acc: 0
        onWheel: (e) => {
            acc += e.angleDelta.y
            if (Math.abs(acc) >= 120) { cal.step(acc > 0 ? -1 : 1); acc = 0 }
        }
    }

    // ---- hoy (al tocarlo se vuelve al mes actual)
    Column {
        x: cal.justo ? 22 : 26; y: cal.justo ? 12 : 22
        opacity: c.fade(c.reveal(60))
        transform: Translate { y: -(1 - c.fade(c.reveal(60))) * 12 }
        Text { text: cal.cap(cal.loc.toString(cal.today, "dddd")); color: cal.accent; font.pixelSize: 14; font.weight: Font.Bold }
        Text { text: cal.loc.toString(cal.today, "d 'de' MMMM"); color: cal.fg; font.pixelSize: 24; font.weight: Font.Bold }
        TapHandler { onTapped: cal.goToday() }
    }

    Rectangle { x: 24; y: cal.justo ? 66 : 82; width: parent.width - 48; height: 1; color: Qt.alpha(cal.fg, 0.14); opacity: c.fade(c.reveal(90)) }

    // ---- mes
    Item {
        x: 20; y: cal.justo ? 72 : 92; width: parent.width - 40; height: 32
        opacity: c.fade(c.reveal(120))
        Text {
            x: 6; anchors.verticalCenter: parent.verticalCenter
            text: cal.cap(cal.loc.standaloneMonthName(cal.month)) + " " + cal.year
            color: cal.fg; font.pixelSize: 15; font.weight: Font.DemiBold
        }
        Chip { anchors.right: next.left; anchors.rightMargin: 6; text: "\u2039"; onClicked: cal.step(-1) }
        Chip { id: next; anchors.right: parent.right; text: "\u203a"; onClicked: cal.step(1) }
    }

    readonly property real cw: (width - 36) / 7
    Row {
        x: 18; y: cal.justo ? 110 : 134
        opacity: c.fade(c.reveal(160))
        Repeater {
            model: 7
            delegate: Text {
                required property int index
                width: cal.cw; horizontalAlignment: Text.AlignHCenter
                text: cal.loc.standaloneDayName((cal.firstDay + index) % 7, Locale.NarrowFormat).toUpperCase()
                color: cal.fg; opacity: 0.55; font.pixelSize: 11; font.weight: Font.Bold
            }
        }
    }

    // ---- días: cada semana entra un poco después que la anterior
    Item {
        id: days
        property real dx: 0
        x: 18 + dx; y: cal.justo ? 130 : 156; width: parent.width - 36
        opacity: 1 - Math.abs(dx) / 24
        Repeater {
            model: 42
            delegate: Item {
                id: cell
                required property int index
                readonly property var date: new Date(cal.year, cal.month, 1 - cal.offset + index)
                readonly property bool inMonth: date.getMonth() === cal.month
                readonly property bool isToday: date.toDateString() === cal.today.toDateString()
                readonly property real a: c.reveal(200 + Math.floor(index / 7) * 45)
                x: (index % 7) * cal.cw; y: Math.floor(index / 7) * (cal.justo ? 31 : 33) - (1 - c.fade(a)) * 10
                width: cal.cw; height: cal.justo ? 31 : 33
                opacity: c.fade(a)
                Rectangle {
                    anchors.centerIn: parent; width: 30; height: 30; radius: 15
                    visible: cell.isToday
                    color: cal.accent
                    LiquidRim { radius: 15; k: 1.3 }
                }
                Text {
                    anchors.centerIn: parent
                    text: cell.date.getDate()
                    color: cell.isToday ? "white" : cal.fg
                    opacity: cell.inMonth || cell.isToday ? 1 : 0.3
                    font.pixelSize: 13
                    font.weight: cell.isToday ? Font.Bold : Font.Medium
                }
            }
        }
    }
}
