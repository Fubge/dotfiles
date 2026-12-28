// Base of everything clickable: mouse, Tab + Enter / Space, press feedback
import QtQuick

Rectangle {
    id: root
    signal clicked
    readonly property bool hot: mouse.containsMouse || activeFocus
    signal heated               // mouse or keyboard arrived: icons wiggle

    onHotChanged: if (hot) heated()
    activeFocusOnTab: true
    scale: mouse.pressed ? 0.97 : 1
    Behavior on scale { NumberAnimation { duration: 90 } }
    Behavior on color { ColorAnimation { duration: 150 } }
    Behavior on border.color { ColorAnimation { duration: 150 } }

    Keys.onReturnPressed: clicked()
    Keys.onEnterPressed: clicked()
    Keys.onSpacePressed: clicked()
    Keys.onDownPressed: nextItemInFocusChain(true).forceActiveFocus()
    Keys.onUpPressed: nextItemInFocusChain(false).forceActiveFocus()

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
