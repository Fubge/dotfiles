// Thin line between groups of rows
import QtQuick

Item {
    width: parent.width
    height: 11
    Rectangle {
        x: 14
        y: 6
        width: parent.width - 28
        height: 1
        color: Theme.alpha(Theme.steel, 0.6)
    }
}
