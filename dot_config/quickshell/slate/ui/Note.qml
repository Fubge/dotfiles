// A quiet sentence instead of (or between) rows
import QtQuick

Label {
    x: 14
    width: parent.width - 28
    topPadding: 6
    bottomPadding: 6
    size: 13
    color: Theme.comment
    wrapMode: Text.WordWrap
}
