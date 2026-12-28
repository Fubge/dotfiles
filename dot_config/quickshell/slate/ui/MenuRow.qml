// A row: icon, text, optional extra on the right (e.g. a Switch)
import QtQuick

Pressable {
    id: row
    required property int icon
    required property string text
    property bool active: false             // the chosen one: orange text
    property bool spinning: false           // something runs: the icon turns
    default property alias trailing: extra.data

    width: parent.width
    height: 36
    radius: 8
    color: hot ? Theme.steel : Theme.alpha(Theme.steel, 0)
    onHeated: glyph.wiggle()

    Icon {
        id: glyph
        code: row.icon
        x: 14
        width: 20
        anchors.verticalCenter: parent.verticalCenter
        color: Theme.accent
        RotationAnimation on rotation {
            running: row.spinning
            from: 0; to: 360
            duration: 1000
            loops: Animation.Infinite
            onStopped: glyph.rotation = 0
        }
    }
    Label {
        anchors { left: glyph.right; leftMargin: 12; right: extra.left; verticalCenter: parent.verticalCenter }
        text: row.text
        color: row.active ? Theme.accent : Theme.fg
        elide: Text.ElideRight
    }
    Item {
        id: extra
        anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
        width: childrenRect.width
        height: childrenRect.height
    }
}
