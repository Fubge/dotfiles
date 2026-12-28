// An event of the chosen day: time, title, place, a stripe in the calendar's color. A
// running one fills a bar, the next one counts down. The trash can asks first
import QtQuick
import "../ui"

Rectangle {
    id: card
    required property var event
    required property CalendarData calendar
    required property real now
    property bool armed: false              // the trash can asks "sure?"
    property bool hot: false
    property bool leaving: false
    signal trashed

    readonly property var owner: calendar.cals[event.cal] ?? ({})
    readonly property color ink: owner.color ?? Theme.slate
    readonly property bool running: !event.allday && event.start <= now && now < event.end
    readonly property bool over: !event.allday && event.end <= now

    width: parent?.width ?? 0
    height: rows.height + 18
    radius: 12
    topLeftRadius: 4
    bottomLeftRadius: 4
    color: running ? Theme.mix(Theme.bg, Theme.accent, 0.1) : hot ? Theme.mix(Theme.bgAlt, ink, 0.12) : Theme.alpha(Theme.bgAlt, 0.85)
    border { width: armed ? 1 : 0; color: Theme.alpha(Theme.red, 0.5) }
    opacity: leaving ? 0 : over ? 0.5 : 1
    transform: Translate { x: card.leaving ? 40 : 0; Behavior on x { NumberAnimation { duration: 240 } } }
    Behavior on opacity { NumberAnimation { duration: 200 } }
    Behavior on color { ColorAnimation { duration: 150 } }

    Rectangle { width: 4; height: parent.height; topLeftRadius: 4; bottomLeftRadius: 4; color: card.ink }
    Column {
        id: rows
        x: 16
        y: 9
        width: parent.width - 28
        spacing: 3
        Item {
            width: parent.width
            height: 22
            Row {
                id: facts
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8
                Label { text: Theme.glyph(card.event.allday ? 0xF05A8 : 0xF0150); size: 12; color: Theme.comment }
                Label { text: card.event.time; size: 12; color: Theme.fgMuted }
                Label { visible: card.event.series; text: Theme.glyph(0xF0456); size: 11; color: Theme.comment }
                Label { visible: card.event.bell; text: Theme.glyph(0xF009A); size: 11; color: Theme.comment }
            }
            Rectangle {
                readonly property bool soon: !card.event.allday && card.event.start > card.now && card.event.start - card.now < 86400000
                visible: (soon || card.running) && !card.armed
                anchors { right: trash.left; rightMargin: 6; verticalCenter: parent.verticalCenter }
                width: badge.implicitWidth + 16
                height: 17
                radius: 9
                color: card.running ? Theme.accent : Theme.alpha(Theme.fgMuted, 0.85)
                Label {
                    id: badge
                    anchors.centerIn: parent
                    text: card.running ? card.calendar.left(card.event.end, card.now) : card.calendar.until(card.event.start, card.now)
                    size: 11
                    font.weight: Font.Bold
                    color: Theme.bg
                }
            }
            Rectangle {
                id: trash
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                width: question.implicitWidth + 12
                height: 22
                radius: 8
                color: card.armed ? Theme.red : trashMouse.containsMouse ? Theme.alpha(Theme.red, 0.15) : "transparent"
                opacity: card.hot || card.armed || trashMouse.containsMouse ? 1 : 0
                Label {
                    id: question
                    anchors.centerIn: parent
                    text: !card.armed ? Theme.glyph(0xF0A7A) : Theme.tr(card.event.series ? "cal.delete_series" : "common.sure")
                    size: card.armed ? 12 : 13
                    font.weight: card.armed ? Font.Bold : Font.Normal
                    color: card.armed ? Theme.bg : trashMouse.containsMouse ? Theme.red : Theme.comment
                }
                Pulse { anchors.fill: parent; radius: parent.radius; active: card.armed; reach: 6 }
                MouseArea {
                    id: trashMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: card.trashed()
                }
            }
        }
        Item {
            width: parent.width
            height: Math.max(title.implicitHeight, 28)
            Label {
                id: title
                anchors { left: parent.left; right: heart.left; rightMargin: 8 }
                text: card.event.title
                size: 15
                font { weight: Font.Bold; strikeout: card.over }
                color: card.hot ? Theme.accent : Theme.fg
                wrapMode: Text.Wrap
                maximumLineCount: 3
                elide: Text.ElideRight
            }
            Rectangle {
                id: heart
                anchors.right: parent.right
                width: 28
                height: 28
                radius: 14
                color: Theme.alpha(card.ink, 0.2)
                Icon { anchors.centerIn: parent; code: card.owner.glyph ?? 0xF00ED; size: 15; font.family: Theme.fontIcon; color: card.ink }
            }
        }
        Row {
            visible: card.event.place
            spacing: 6
            Label { id: pin; text: Theme.glyph(0xF034E); size: 12; color: Theme.comment }
            Label { width: rows.width - pin.width - 6; text: card.event.place.replace(/\n/g, ", "); size: 12; color: Theme.comment; elide: Text.ElideRight }
        }
        Bar {
            visible: card.running
            width: parent.width
            ink: card.ink
            fraction: (card.now - card.event.start) / Math.max(1, card.event.end - card.event.start)
        }
    }
}
