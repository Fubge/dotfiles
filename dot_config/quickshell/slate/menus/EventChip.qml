// One event line in a day cell, like Google's month view: all-day and multi-day events
// are filled bars that run on into the next cell, timed ones a tinted pill
import QtQuick
import "../ui"

Rectangle {
    id: chip
    required property var event
    required property string day
    required property int column            // 0 = Monday
    property color ink
    property bool small: false              // the week strip of the event menu
    property bool fresh: false              // the event being typed: it glows
    property bool over: false               // it is past
    property bool hot: false
    property int overlap: 5                 // how far a bar reaches into the next cell

    readonly property bool before: event.long && event.first < day && column !== 0
    readonly property bool after: event.long && event.last > day && column !== 6

    x: before ? -overlap : 0
    width: (parent?.width ?? 0) + (before ? overlap : 0) + (after ? overlap : 0)
    height: small ? 14 : 16
    radius: 6
    topLeftRadius: before ? 0 : 6
    bottomLeftRadius: before ? 0 : 6
    topRightRadius: after ? 0 : 6
    bottomRightRadius: after ? 0 : 6
    color: event.long ? (hot ? Qt.lighter(ink, 1.12) : ink) : Theme.alpha(ink, fresh ? 0.3 : hot ? 0.28 : 0.14)
    opacity: over && !event.long ? 0.55 : 1

    Rectangle {                             // glow
        anchors { fill: parent; margins: -2 }
        visible: chip.fresh
        z: -1
        radius: 8
        color: Theme.alpha(chip.ink, 0.12)
        border { width: 1; color: chip.ink }
    }
    Label {
        anchors { fill: parent; leftMargin: chip.small ? 4 : 6; rightMargin: chip.small ? 3 : 5 }
        // a bar that goes on shows its title again only on Mondays
        text: chip.event.long ? (chip.event.first < chip.day && chip.column !== 0 ? "" : chip.event.title)
            : chip.event.clock + " " + chip.event.title
        size: chip.small ? 9 : 11
        font.weight: chip.event.long ? Font.Bold : Font.DemiBold
        color: chip.event.long ? Theme.bg : chip.fresh ? Theme.fg : chip.ink
        elide: Text.ElideRight
    }
}
