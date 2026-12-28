// One of a few choices side by side: icon over a label (power profiles), or only
// the label (keyboard backlight)
import QtQuick

Pressable {
    id: segment
    property int icon: 0
    required property string text
    property bool active: false

    height: icon ? 58 : 28
    radius: 10
    color: active ? Theme.alpha(Theme.accent, 0.15) : Theme.alpha(Theme.steel, hot ? 0.6 : 0.25)
    border { width: 1; color: active ? Theme.alpha(Theme.accent, 0.8) : hot && activeFocus ? Theme.slate : "transparent" }
    onHeated: glyph.wiggle()
    onActiveChanged: if (active) glyph.wiggle()

    readonly property color ink: active ? Theme.accent : hot ? Theme.fg : Theme.fgMuted
    Icon {
        id: glyph
        visible: segment.icon
        code: segment.icon
        size: 20
        color: segment.ink
        anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 8 }
    }
    Label {
        width: parent.width - 8
        horizontalAlignment: Text.AlignHCenter
        text: segment.text
        size: segment.icon ? 12 : 13
        fontSizeMode: Text.HorizontalFit
        minimumPixelSize: 9
        color: segment.ink
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: segment.icon ? 7 : 5 }
    }
}
