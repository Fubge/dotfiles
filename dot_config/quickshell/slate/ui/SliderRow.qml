// Icon, slider, percent. The icon is a button when `clickable` (mute)
import QtQuick
import Quickshell

Item {
    id: row
    property int icon: 0
    property string image: ""               // an app icon instead (file or image:// url)
    property alias value: slider.value
    property alias from: slider.from
    property alias to: slider.to
    property alias slider: slider
    property bool muted: false
    property bool clickable: false
    signal moved(int value)
    signal iconClicked

    width: parent.width
    height: 34
    onMutedChanged: if (muted) glyph.wiggle()

    Icon {
        id: glyph
        visible: !row.image
        x: 14
        width: 20
        anchors.verticalCenter: parent.verticalCenter
        code: row.icon
        color: row.muted ? Theme.comment : iconMouse.containsMouse ? Theme.fg : Theme.accent
    }
    Image {
        visible: row.image
        source: row.image
        x: 15
        width: 18
        height: 18
        sourceSize: Qt.size(36, 36)
        anchors.verticalCenter: parent.verticalCenter
        opacity: row.muted ? 0.4 : 1
    }
    MouseArea {
        id: iconMouse
        enabled: row.clickable
        width: 44
        height: parent.height
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: row.iconClicked()
    }
    Slider {
        id: slider
        anchors { left: parent.left; leftMargin: 46; right: number.left; rightMargin: 4; verticalCenter: parent.verticalCenter }
        muted: row.muted
        onMoved: value => row.moved(value)
    }
    Label {
        id: number
        anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
        width: 44
        horizontalAlignment: Text.AlignRight
        // above 100 % (set elsewhere) the number tells, the slider is at its end
        text: Math.round(slider.put >= 0 ? slider.put : slider.value) + "%"
        color: row.muted ? Theme.comment : Theme.fg
    }
}
