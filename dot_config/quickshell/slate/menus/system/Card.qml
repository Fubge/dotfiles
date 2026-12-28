// A card of settings on a page of the system menu
import QtQuick
import "../../ui"

Rectangle {
    id: card
    required property int code
    required property string title
    property alias corner: corner.data
    default property alias content: rows.data

    width: parent.width
    height: rows.height + 24
    radius: 12
    color: Theme.alpha(Theme.bgAlt, 0.75)
    Column {
        id: rows
        x: 14
        y: 11
        width: parent.width - 28
        spacing: 2
        Item {
            width: parent.width
            height: 28
            Icon { id: icon; width: 20; height: parent.height; code: card.code; size: 17; color: Theme.accent; font.family: Theme.fontIcon }
            Label { x: 28; height: parent.height; text: card.title; size: 14; font.weight: Font.Bold }
            Item { id: corner; anchors { right: parent.right; verticalCenter: parent.verticalCenter } width: childrenRect.width; height: childrenRect.height }
        }
    }
}
