// A page of a tear-off calendar; flips when the day changes
import QtQuick
import "../ui"

Rectangle {
    id: tile
    required property string month
    required property int day
    property bool isToday: false
    function flip(): void { flipping.restart(); }

    width: 60
    height: 70
    radius: 14
    color: Theme.bgAlt
    border { width: 1; color: isToday ? Theme.accent : Theme.alpha(Theme.steel, 0.6) }
    Rectangle {
        width: parent.width
        height: 23
        topLeftRadius: 13
        topRightRadius: 13
        color: tile.isToday ? Theme.accent : Theme.mix(Theme.bg, Theme.steel, 0.7)
        Label {
            anchors { fill: parent; leftMargin: 2 }
            horizontalAlignment: Text.AlignHCenter
            text: tile.month.toUpperCase()
            size: 11
            font { weight: Font.ExtraBold; letterSpacing: 2 }
            color: tile.isToday ? Theme.bg : Theme.fg
        }
    }
    Label {
        y: 24
        width: parent.width
        height: 42
        horizontalAlignment: Text.AlignHCenter
        text: tile.day
        size: 28
        font.weight: Font.ExtraBold
        color: tile.isToday ? Theme.accent : Theme.fg
    }
    SequentialAnimation {
        id: flipping
        ParallelAnimation {
            NumberAnimation { target: tile; property: "rotation"; from: -8; to: 4; duration: 200; easing.type: Easing.OutQuad }
            NumberAnimation { target: tile; property: "scale"; from: 0.8; to: 1.06; duration: 200; easing.type: Easing.OutQuad }
        }
        ParallelAnimation {
            NumberAnimation { target: tile; property: "rotation"; to: 0; duration: 140 }
            NumberAnimation { target: tile; property: "scale"; to: 1; duration: 140 }
        }
    }
}
