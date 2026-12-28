// A setting that is on or off
import QtQuick
import "../../ui"

Setting {
    id: root
    property bool on: false
    signal changed(bool on)
    SwitchButton {
        // shows the click at once; what the helper says counts again after a moment
        property int put: -1
        on: put >= 0 ? put === 1 : root.on
        onClicked: { put = on ? 0 : 1; hold.restart(); root.changed(put === 1); }
        Timer { id: hold; interval: 1200; onTriggered: parent.put = -1 }
    }
}
