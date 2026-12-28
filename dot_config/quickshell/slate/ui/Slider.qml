// Slider. `value` comes from outside; moved(value) says where the user put it (at
// most every 30 ms). For a moment after that the knob stays where it was put: the
// echo of the change must not push it around. Drag, click, scroll, Left / Right.
import QtQuick

Item {
    id: slider
    property real value: 0
    property int from: 0
    property int to: 100
    property int step: 1
    property int wheelStep: 5
    property bool muted: false
    signal moved(int value)

    property real put: -1                   // where the user put it, -1: follows value
    readonly property real shown: Math.max(from, Math.min(to, put >= 0 ? put : value))

    function set(v: real): void {
        put = Math.max(from, Math.min(to, Math.round(v / step) * step));
        hold.restart();
        if (!throttle.running)
            throttle.start();
    }
    Timer { id: throttle; interval: 30; onTriggered: slider.moved(slider.put) }
    Timer { id: hold; interval: 600; onTriggered: if (mouse.pressed) restart(); else slider.put = -1; }

    implicitHeight: 20
    activeFocusOnTab: true
    Keys.onLeftPressed: set(shown - step)
    Keys.onRightPressed: set(shown + step)
    Keys.onDownPressed: nextItemInFocusChain(true).forceActiveFocus()
    Keys.onUpPressed: nextItemInFocusChain(false).forceActiveFocus()

    readonly property real knobX: (width - 14) * (shown - from) / Math.max(1, to - from)
    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width
        height: 4
        radius: 2
        color: Theme.alpha(Theme.steel, 0.45)
        Rectangle {
            width: slider.knobX + 7
            height: parent.height
            radius: 2
            color: slider.muted ? Theme.comment : Theme.accent
        }
    }
    Rectangle {
        id: knob
        // grows by size, not by scale: drawn on the CPU, scaled circles get jagged
        x: slider.knobX + 7 - width / 2
        anchors.verticalCenter: parent.verticalCenter
        width: mouse.containsMouse || mouse.pressed || slider.activeFocus ? 18 : 14
        height: width
        radius: width / 2
        color: Theme.fg
        Behavior on width { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
    }
    MouseArea {
        id: mouse
        anchors { fill: parent; topMargin: -6; bottomMargin: -6 }
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        function follow(x: real): void {
            slider.set(slider.from + (x - 7) / (width - 14) * (slider.to - slider.from));
        }
        onPressed: event => { slider.forceActiveFocus(); follow(event.x); }
        onPositionChanged: event => { if (pressed) follow(event.x); }
        readonly property real each: 120 * slider.step / slider.wheelStep
        property real turned: 0             // touchpads scroll in many small bits
        onWheel: event => {
            turned += event.angleDelta.y - event.angleDelta.x;
            const notches = Math.trunc(turned / each);
            if (notches) {
                turned -= notches * each;
                slider.set(slider.shown + notches * slider.step);
            }
        }
    }
}
