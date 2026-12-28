// Text that types itself, with an orange caret, like the lock screen greeting. The
// untyped rest is there but invisible, so centered text stands still
import QtQuick

Row {
    id: root
    required property string text
    property color color: Theme.fg
    property int size: 16
    property int weight: Font.Normal
    property int pace: 45                   // ms per letter
    property int count: 0
    property int ticks: 0
    property bool lit: false

    function restart(): void { count = ticks = 0; lit = true; clock.restart(); }
    function finish(): void { clock.stop(); count = text.length; lit = false; }

    component Part: Label { size: root.size; font.weight: root.weight }
    Part { text: root.text.slice(0, root.count); color: root.color }
    Part { width: 0; text: "▍"; color: Theme.accent; opacity: root.lit ? 1 : 0 }
    Part { text: root.text.slice(root.count); opacity: 0 }

    Timer {
        id: clock
        interval: root.pace
        repeat: true
        onTriggered: {
            if (root.count < root.text.length) {
                root.count++;
                return;
            }
            root.ticks++;                       // then three blinks, then it goes away
            root.lit = Math.floor(root.ticks * root.pace / 540) % 2 === 0;
            if (root.ticks * root.pace >= 3240 || !root.visible)
                root.finish();
        }
    }
}
