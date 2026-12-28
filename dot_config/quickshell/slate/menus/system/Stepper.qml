// - value + : steps through a list, stops at its ends. values: [[value, text]]
import QtQuick
import "../../ui"

Row {
    id: root
    required property var values
    property var value
    signal changed(var value)

    property int put: -1
    readonly property int at: put >= 0 ? put : nearest()
    function nearest(): int {
        const same = values.findIndex(v => String(v[0]) === String(value));
        if (same >= 0)
            return same;
        let best = 0;
        values.forEach((v, i) => { if (Math.abs(v[0] - value) < Math.abs(values[best][0] - value)) best = i; });
        return best;
    }
    function step(by: int): void {
        const to = at + by;
        if (to < 0 || to >= values.length) {
            shake.restart();
            return;
        }
        put = to;
        hold.restart();
        tick.restart();
        root.changed(values[to][0]);
    }
    Timer { id: hold; interval: 1200; onTriggered: root.put = -1 }
    Shake { id: shake; target: number }

    spacing: 4
    component Step: Pressable {
        id: button
        required property int code
        required property int by
        width: 28
        height: 28
        radius: 14
        opacity: root.at + by < 0 || root.at + by >= root.values.length ? 0.3 : 1
        color: hot ? Theme.accent : Theme.alpha(Theme.steel, 0.35)
        onClicked: root.step(by)
        Keys.onLeftPressed: root.step(-1)
        Keys.onRightPressed: root.step(1)
        Icon { anchors.centerIn: parent; code: button.code; size: 15; font.family: Theme.fontIcon; color: button.hot ? Theme.bg : Theme.fg }
    }
    Step { code: 0xF0374; by: -1 }
    Item {
        id: number
        width: 104
        height: 28
        Label { id: text; width: parent.width; height: parent.height; horizontalAlignment: Text.AlignHCenter; text: root.values[root.at]?.[1] ?? ""; size: 13 }
        ParallelAnimation {
            id: tick
            NumberAnimation { target: text; property: "opacity"; from: 0.2; to: 1; duration: 180 }
            NumberAnimation { target: text; property: "y"; from: -5; to: 0; duration: 180; easing.type: Easing.OutCubic }
        }
    }
    Step { code: 0xF0415; by: 1 }
}
