// Keyboard: layout, key repeat with a field to try it, swapped keys
import QtQuick
import "../../ui"

Column {
    id: page
    required property var menu
    property var keyboard: ({ options: [] })
    property alias test: test
    function set(values: var): void { menu.send({ do: "set", section: "keyboard", values: values }); }
    spacing: 10

    Card {
        code: 0xF030C
        title: Theme.tr("sys.typing")
        Setting { text: Theme.tr("sys.layout") }
        Choices {
            readonly property var known: [{ value: "de", text: Theme.tr("sys.lang_de") }, { value: "us", text: "US" }, { value: "gb", text: "UK" }, { value: "fr", text: "Français" }]
            readonly property string own: page.keyboard.layout ?? "de"
            options: known.some(k => k.value === own) ? known : [{ value: own, text: own.toUpperCase() }, ...known]
            value: own
            onPicked: v => page.set({ layout: v })
        }
        SliderSetting { text: Theme.tr("sys.repeat_delay"); from: 150; to: 1000; step: 25; mark: 600; value: page.keyboard.repeat_delay ?? 600; words: v => v + " ms"; onChanged: v => page.set({ repeat_delay: v }) }
        SliderSetting { text: Theme.tr("sys.repeat_rate"); from: 10; to: 60; mark: 25; value: page.keyboard.repeat_rate ?? 25; words: v => Theme.tr("sys.per_s", { v: v }); onChanged: v => page.set({ repeat_rate: v }) }
        Item { width: 1; height: 4 }
        Field { id: test; width: parent.width; size: 14; placeholder: Theme.tr("sys.try_here") }
    }
    Card {
        code: 0xF04E1
        title: Theme.tr("sys.swap_keys")
        Repeater {
            model: [["caps:swapescape", "swap_caps"], ["altwin:swap_lalt_lwin", "swap_alt"]]
            SwitchSetting {
                required property var modelData
                text: Theme.tr("sys." + modelData[1])
                sub: Theme.tr("sys." + modelData[1] + "_sub")
                on: page.keyboard.options.includes(modelData[0])
                onChanged: on => page.set({ options: [...page.keyboard.options.filter(o => o !== modelData[0]), ...(on ? [modelData[0]] : [])].join(",") })
            }
        }
    }
}
