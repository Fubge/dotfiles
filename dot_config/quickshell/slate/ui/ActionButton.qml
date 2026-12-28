// Small button inside a card ("Forget"). danger: asks "Sure?", red and pulsing
import QtQuick

Pressable {
    id: button
    required property string text
    property bool danger: false
    property color ink: Theme.fg

    implicitWidth: label.implicitWidth + 20
    height: 28
    radius: 8
    color: danger ? Theme.red : hot ? Theme.steel : Theme.alpha(Theme.steel, 0.5)
    Label {
        id: label
        anchors.centerIn: parent
        width: Math.min(implicitWidth, parent.width - 8)
        elide: Text.ElideRight
        text: button.text
        size: 13
        color: button.danger ? Theme.bg : button.hot ? Theme.accent : button.ink
    }
    Pulse { anchors.fill: parent; radius: parent.radius; active: button.danger; reach: 6 }
}
