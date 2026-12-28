// A round button in its own color with a name below: whose calendar. Filled and
// glowing when it is on, hollow when it is off
import QtQuick
import "../ui"

Item {
    id: root
    required property int code
    required property string name
    required property color ink
    property bool on: false
    property int size: 38
    property int nameSize: 11
    signal clicked

    implicitWidth: Math.max(size + 8, label.implicitWidth)
    implicitHeight: size + 8 + label.implicitHeight
    onOnChanged: if (on) glyph.wiggle()

    Repeater {                              // soft glow
        model: [12, 6]
        Rectangle {
            required property int modelData
            anchors.centerIn: circle
            width: circle.width + modelData
            height: width
            radius: width / 2
            visible: root.on
            color: Theme.alpha(root.ink, 0.12)
        }
    }
    Rectangle {
        id: circle
        anchors.horizontalCenter: parent.horizontalCenter
        y: 2
        width: root.size
        height: width
        radius: width / 2
        color: root.on ? root.ink : Theme.alpha(Theme.steel, 0.3)
        Behavior on color { ColorAnimation { duration: 160 } }
        Icon {
            id: glyph
            anchors.centerIn: parent
            // the heart carries its weight up top
            anchors.verticalCenterOffset: root.code === 0xF02D1 ? root.size / 20 : 0
            code: root.code
            size: root.size * 0.52
            font.family: Theme.fontIcon
            color: root.on ? Theme.bg : root.ink
            opacity: root.on || mouse.containsMouse ? 1 : 0.6
        }
    }
    Label {
        id: label
        anchors { horizontalCenter: parent.horizontalCenter; top: circle.bottom; topMargin: 4 }
        text: root.name
        size: root.nameSize
        color: root.on ? root.ink : Theme.comment
    }
    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onEntered: glyph.wiggle()
        onClicked: root.clicked()
    }
}
