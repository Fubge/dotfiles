// A key: "SUPER", "↵"
import QtQuick

Rectangle {
    property alias text: label.text
    width: label.implicitWidth + 12
    height: 18
    radius: 5
    color: Theme.alpha(Theme.steel, 0.55)
    Label {
        id: label
        anchors.centerIn: parent
        size: 11
        font.bold: true
    }
}
