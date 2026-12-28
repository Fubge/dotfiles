// A name with a small explanation; what it sets sits right of it (put it inside)
import QtQuick
import "../../ui"

Item {
    id: setting
    required property string text
    property string sub
    default property alias control: control.data

    width: parent.width
    height: Math.max(words.height, control.height) + 10
    Column {
        id: words
        anchors { left: parent.left; right: control.left; rightMargin: control.width ? 12 : 0; verticalCenter: parent.verticalCenter }
        Label { width: parent.width; text: setting.text; size: 14; elide: Text.ElideRight }
        Label { visible: text; width: parent.width; text: setting.sub; size: 11; color: Theme.comment; wrapMode: Text.WordWrap }
    }
    Item { id: control; anchors { right: parent.right; verticalCenter: parent.verticalCenter } width: childrenRect.width; height: childrenRect.height }
}
