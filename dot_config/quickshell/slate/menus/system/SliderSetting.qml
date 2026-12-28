// A setting with a slider below; whole numbers inside, shown(value) makes the text.
// moved: while dragging, changed: once it rests
import QtQuick
import "../../ui"

Item {
    id: root
    required property string text
    property alias from: slider.from
    property alias to: slider.to
    property alias step: slider.step
    property alias value: slider.value
    property int rest: 120                  // ms
    property int mark: from - 1             // the default, a small line
    property var words: v => String(v)
    signal moved(int value)
    signal changed(int value)

    width: parent.width
    height: 48
    Label { y: 3; height: 20; text: root.text; size: 14 }
    Label { y: 3; height: 20; anchors.right: parent.right; text: root.words(slider.put >= 0 ? slider.put : slider.value); size: 13; color: Theme.accent }
    Rectangle {
        visible: root.mark >= root.from
        x: 7 + (slider.width - 14) * (root.mark - root.from) / (root.to - root.from)
        y: 40
        width: 1
        height: 5
        color: Theme.alpha(Theme.comment, 0.7)
    }
    Slider {
        id: slider
        y: 24
        width: parent.width
        wheelStep: step
        onMoved: v => { root.moved(v); resting.value = v; resting.restart(); }
    }
    Timer { id: resting; property int value; interval: root.rest; onTriggered: root.changed(value) }
}
