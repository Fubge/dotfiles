// Slim progress bar, fraction 0..1
import QtQuick

Rectangle {
    property real fraction: 0
    property color ink: Theme.accent
    height: 4
    radius: height / 2
    color: Theme.alpha(Theme.steel, 0.4)
    Rectangle {
        width: Math.max(parent.height, parent.width * Math.max(0, Math.min(1, parent.fraction)))
        height: parent.height
        radius: parent.radius
        color: parent.ink
    }
}
