// The search field on top of the overlays: a pill with a lens, the text centered.
// Keys go to `menu` first (its keyPressed), what it does not take is typed
import QtQuick

Rectangle {
    id: pill
    required property var menu
    property alias text: input.text
    property alias input: input
    property string placeholder
    property int code: 0xF0349
    property int size: 17

    anchors.horizontalCenter: parent.horizontalCenter
    height: size + 32
    radius: height / 2
    color: Theme.bgAlt
    border { width: 1; color: Theme.alpha(input.text ? Theme.accent : Theme.steel, 0.6) }
    Behavior on border.color { ColorAnimation { duration: 200 } }

    Icon {
        id: lens
        x: 18
        anchors.verticalCenter: parent.verticalCenter
        code: pill.code
        size: 19
        color: input.text ? Theme.accent : Theme.comment
    }
    TextInput {
        id: input
        anchors { fill: parent; leftMargin: 46; rightMargin: 46 }
        clip: true
        color: Theme.fg
        selectionColor: Theme.accent
        selectedTextColor: Theme.bg
        font { family: Theme.fontUi; pixelSize: pill.size }
        horizontalAlignment: TextInput.AlignHCenter
        verticalAlignment: TextInput.AlignVCenter
        onTextEdited: if (text.length === 1) lens.wiggle()
        Keys.onPressed: event => pill.menu.keyPressed(event)
    }
    Label {
        anchors.fill: input
        visible: !input.text
        horizontalAlignment: Text.AlignHCenter
        text: pill.placeholder
        font.family: Theme.fontUi
        size: pill.size
        color: Theme.comment
        elide: Text.ElideRight
    }
}
