// Text in the shell's font; sizes in px (12pt = 16px)
import QtQuick

Text {
    property int size: 16
    color: Theme.fg
    font { family: Theme.font; pixelSize: size }
    textFormat: Text.PlainText
    renderType: Text.NativeRendering
    verticalAlignment: Text.AlignVCenter
}
