// The quiet line at the bottom of an overlay: which key does what
import QtQuick

Label {
    width: parent.width
    horizontalAlignment: Text.AlignHCenter
    font.family: Theme.fontUi
    size: 12
    color: Theme.comment
    elide: Text.ElideRight
}
