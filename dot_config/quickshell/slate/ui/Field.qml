// Text field: a pill with a placeholder. password: hidden, with an eye to show it
import QtQuick

Rectangle {
    id: field
    property alias text: input.text
    property alias input: input
    property string placeholder
    property bool password: false
    property bool centered: false
    property int size: 16
    property bool peek: false
    signal accepted
    // Alt + key, before the text gets it. Not a Shortcut: those crash Qt 6.12 when
    // the shell ends
    signal altPressed(var event)

    height: size + 24
    radius: 8
    color: Theme.alpha(Theme.steel, 0.45)
    function focusInput(): void { input.forceActiveFocus(); }

    TextInput {
        id: input
        anchors { fill: parent; leftMargin: 14; rightMargin: field.password ? 36 : 14 }
        clip: true
        color: Theme.fg
        selectionColor: Theme.accent
        selectedTextColor: Theme.bg
        font { family: Theme.font; pixelSize: field.size }
        verticalAlignment: TextInput.AlignVCenter
        horizontalAlignment: field.centered ? TextInput.AlignHCenter : TextInput.AlignLeft
        echoMode: field.password && !field.peek ? TextInput.Password : TextInput.Normal
        inputMethodHints: field.password ? Qt.ImhSensitiveData | Qt.ImhNoPredictiveText : Qt.ImhNone
        activeFocusOnTab: true
        onAccepted: field.accepted()
        Keys.onPressed: event => {
            if (event.modifiers & Qt.AltModifier)
                field.altPressed(event);
        }
    }
    Label {
        anchors.fill: input
        visible: !input.text
        text: field.placeholder
        size: field.size
        color: Theme.comment
        elide: Text.ElideRight
        horizontalAlignment: input.horizontalAlignment
    }
    Icon {
        visible: field.password
        code: field.peek ? 0xF0209 : 0xF0208
        color: Theme.comment
        anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
        MouseArea {
            anchors { fill: parent; margins: -6 }
            cursorShape: Qt.PointingHandCursor
            onClicked: field.peek = !field.peek
        }
    }
}
