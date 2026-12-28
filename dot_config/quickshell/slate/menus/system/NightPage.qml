// Night light: when, and how warm. Dragging the warmth shows it at once
import QtQuick
import "../../ui"

Card {
    id: page
    required property var menu
    property var night: ({ range: [2500, 6000] })
    readonly property var times: Array.from({ length: 96 }, (_, i) => [i * 15, String(Math.floor(i / 4)).padStart(2, "0") + ":" + String(i % 4 * 15).padStart(2, "0")])
    function set(values: var): void { menu.send({ do: "night", values: values }); }
    function clock(minutes: int): string { return times[minutes / 15][1]; }

    code: 0xF0594
    title: Theme.tr("sys.nightlight")
    Item { width: 1; height: 4 }
    Choices {
        options: [{ value: "off", icon: 0xF0599, text: Theme.tr("common.off") }, { value: "sunset", icon: 0xF059A, text: Theme.tr("sys.sunset") },
                  { value: "schedule", icon: 0xF0150, text: Theme.tr("sys.schedule") }, { value: "always", icon: 0xF0594, text: Theme.tr("sys.always") }]
        value: page.night.mode
        onPicked: mode => page.set({ mode: mode })
    }
    Item { width: 1; height: 4 }
    SliderSetting {
        text: Theme.tr("sys.warmth")
        from: page.night.range[0]
        to: page.night.range[1]
        step: 100
        rest: 250
        value: page.night.temp ?? 4000
        words: v => v + " K"
        onMoved: v => page.menu.send({ do: "night_preview", temp: v })
        onChanged: v => page.set({ temp: v })
    }
    Item {
        width: parent.width
        height: 18
        Label { text: Theme.tr("sys.warmer"); size: 11; color: Theme.comment }
        Label { anchors.right: parent.right; text: Theme.tr("sys.neutral"); size: 11; color: Theme.comment }
    }
    Setting {
        visible: page.night.mode === "schedule"
        text: Theme.tr("sys.warm_from")
        Stepper { values: page.times; value: page.night.start; onChanged: v => page.set({ start: page.clock(v) }) }
    }
    Setting {
        visible: page.night.mode === "schedule"
        text: Theme.tr("sys.neutral_from")
        Stepper { values: page.times; value: page.night.end; onChanged: v => page.set({ end: page.clock(v) }) }
    }
    Label {
        visible: page.night.mode === "sunset" && text
        width: parent.width
        topPadding: 6
        horizontalAlignment: Text.AlignHCenter
        text: page.night.sun ?? ""
        size: 11
        color: Theme.comment
    }
    Note { visible: page.night.installed === false; text: Theme.tr("sys.no_hyprsunset") }
}
