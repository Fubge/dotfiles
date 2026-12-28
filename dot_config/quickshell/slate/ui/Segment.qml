// One of a few choices side by side (power profiles): icon over a label
import QtQuick

Pressable {
    id: segment
    required property int icon
    required property string text
    property bool active: false

    height: 58
    radius: 10
    color: active ? Theme.alpha(Theme.accent, 0.15) : Theme.alpha(Theme.steel, hot ? 0.6 : 0.25)
    border { width: 1; color: active ? Theme.alpha(Theme.accent, 0.8) : hot && activeFocus ? Theme.slate : "transparent" }
    onHeated: glyph.wiggle()
    onActiveChanged: if (active) glyph.wiggle()

    readonly property color ink: active ? Theme.accent : hot ? Theme.fg : Theme.fgMuted
    Icon {
        id: glyph
        code: segment.icon
        size: 20
        color: segment.ink
        anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 8 }
    }
    Label {
        text: segment.text
        size: 12
        color: segment.ink
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 7 }
    }
}
