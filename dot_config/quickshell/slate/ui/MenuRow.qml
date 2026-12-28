// A row: icon, text, optional extra on the right (e.g. a Switch)
import QtQuick

Pressable {
    id: row
    required property int icon
    required property string text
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
    }
    Label {
        anchors { left: glyph.right; leftMargin: 12; right: extra.left; verticalCenter: parent.verticalCenter }
        text: row.text
        elide: Text.ElideRight
    }
    Item {
        id: extra
        anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
        width: childrenRect.width
        height: childrenRect.height
    }
}
