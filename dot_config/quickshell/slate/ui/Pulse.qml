// Red ring that runs outwards again and again: "really?"
import QtQuick

Item {
    id: pulse
    property bool active: false
    property real radius: 0
    property int reach: 14          // px it grows
    property real step: 0
    visible: active
    Rectangle {
        anchors { fill: parent; margins: -pulse.step * pulse.reach }
        radius: pulse.radius - anchors.margins
        color: "transparent"
        border { width: 3; color: Theme.alpha(Theme.red, 0.6 * (1 - pulse.step)) }
    }
    NumberAnimation on step { running: pulse.active; from: 0; to: 1; duration: 900; easing.type: Easing.OutCubic; loops: Animation.Infinite }
}
