// Nerd Font icon that can wiggle (hover, keyboard focus)
import QtQuick

Label {
    id: icon
    required property int code
    text: Theme.glyph(code)
    horizontalAlignment: Text.AlignHCenter
    renderType: Text.QtRendering        // stays sharp while it turns

    function wiggle(): void { wiggling.restart(); }
    SequentialAnimation {
        id: wiggling
        ParallelAnimation {
            NumberAnimation { target: icon; property: "rotation"; to: -12; duration: 114 }
            NumberAnimation { target: icon; property: "scale"; to: 1.15; duration: 114 }
        }
        NumberAnimation { target: icon; property: "rotation"; to: 8; duration: 133 }
        ParallelAnimation {
            NumberAnimation { target: icon; property: "rotation"; to: 0; duration: 133 }
            NumberAnimation { target: icon; property: "scale"; to: 1; duration: 133 }
        }
    }
}
