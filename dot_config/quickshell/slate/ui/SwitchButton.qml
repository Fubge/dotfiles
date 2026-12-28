// A Switch that takes the click itself (next to a menu's title)
import QtQuick

Pressable {
    property alias on: knob.on
    width: 46
    height: 26
    radius: 13
    color: "transparent"
    opacity: enabled ? 1 : 0.4
    Switch { id: knob }
    Rectangle {
        anchors { fill: parent; margins: -3 }
        visible: parent.activeFocus
        radius: 16
        color: "transparent"
        border { width: 1; color: Theme.slate }
    }
}
