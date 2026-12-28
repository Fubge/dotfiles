// Makes `target` fade in and out while `active` (something is running)
import QtQuick

SequentialAnimation {
    id: root
    required property Item target
    property bool active: false
    running: active
    loops: Animation.Infinite
    onStopped: target.opacity = 1
    NumberAnimation { target: root.target; property: "opacity"; to: 0.35; duration: 700; easing.type: Easing.InOutSine }
    NumberAnimation { target: root.target; property: "opacity"; to: 1; duration: 700; easing.type: Easing.InOutSine }
}
