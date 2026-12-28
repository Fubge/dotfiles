// On / off switch; only shows a state, the row around it takes the click
import QtQuick

Rectangle {
    property bool on: false
    width: 46
    height: 26
    radius: 13
    color: on ? Theme.accent : Theme.alpha(Theme.steel, 0.6)
    Behavior on color { ColorAnimation { duration: 150 } }
    Rectangle {
        x: parent.on ? 23 : 3
        y: 3
        width: 20
        height: 20
        radius: 10
        color: Theme.fg
        Behavior on x { NumberAnimation { duration: 180; easing.type: Easing.OutBack } }
    }
}
