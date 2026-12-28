// Small heading over a group of rows; breathes while something runs
import QtQuick

Label {
    id: section
    property bool busy: false
    x: 14
    width: parent.width - 28
    height: 28
    verticalAlignment: Text.AlignBottom
    bottomPadding: 3
    size: 13
    color: Theme.comment
    elide: Text.ElideRight
    Breathing { target: section; active: section.busy }
}
