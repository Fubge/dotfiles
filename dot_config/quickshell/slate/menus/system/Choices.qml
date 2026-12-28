// A few choices side by side, one of them is on. options: [{ value, text, icon }]
import QtQuick
import "../../ui"

Row {
    id: root
    required property var options
    property var value
    property int each: 0                    // width of one; 0: they share the row
    signal picked(var value)

    property var put                        // the click counts at once
    readonly property var shown: put ?? value
    Timer { id: hold; interval: 1200; onTriggered: root.put = undefined }

    width: each ? options.length * (each + spacing) - spacing : parent.width
    spacing: 6
    Repeater {
        model: root.options
        Segment {
            required property var modelData
            width: root.each || (root.width - root.spacing * (root.options.length - 1)) / root.options.length
            icon: modelData.icon ?? 0
            text: modelData.text
            active: root.shown === modelData.value
            onClicked: {
                if (active)
                    return;
                root.put = modelData.value;
                hold.restart();
                root.picked(modelData.value);
            }
            Keys.onLeftPressed: nextItemInFocusChain(false).forceActiveFocus()
            Keys.onRightPressed: nextItemInFocusChain(true).forceActiveFocus()
        }
    }
}
