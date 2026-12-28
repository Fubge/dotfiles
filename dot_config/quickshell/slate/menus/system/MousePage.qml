// Mouse and touchpad, side by side
import QtQuick
import "../../ui"

Row {
    id: page
    required property var menu
    property var mouse: ({})
    property var pad: ({})
    function set(section: string, values: var): void { menu.send({ do: "set", section: section, values: values }); }
    function signed(v: int): string { return (v < 0 ? "−" : "+") + number(Math.abs(v), 2); }
    function number(v: int, digits: int): string { return (v / 100).toFixed(digits).replace(".", Theme.comma); }
    spacing: 10

    Card {
        width: (page.width - 10) / 2
        code: 0xF037D
        title: Theme.tr("sys.mouse_card")
        SliderSetting { text: Theme.tr("sys.speed"); from: -100; to: 100; step: 5; mark: 0; value: Math.round((page.mouse.sensitivity ?? 0) * 100); words: page.signed; onChanged: v => page.set("mouse", { sensitivity: v / 100 }) }
        SliderSetting { text: Theme.tr("sys.scrolling"); from: 20; to: 300; step: 10; mark: 100; value: Math.round((page.mouse.scroll ?? 1) * 100); words: v => page.number(v, 1) + "×"; onChanged: v => page.set("mouse", { scroll: v / 100 }) }
        SwitchSetting { text: Theme.tr("sys.accel"); sub: Theme.tr("sys.accel_sub"); on: page.mouse.accel ?? false; onChanged: on => page.set("mouse", { accel: on ? "adaptive" : "flat" }) }
        SwitchSetting { text: Theme.tr("sys.natural"); sub: Theme.tr("sys.natural_sub"); on: page.mouse.natural ?? false; onChanged: on => page.set("mouse", { natural: on }) }
        SwitchSetting { text: Theme.tr("sys.left_handed"); sub: Theme.tr("sys.left_handed_sub"); on: page.mouse.left_handed ?? false; onChanged: on => page.set("mouse", { left_handed: on }) }
    }
    Card {
        width: (page.width - 10) / 2
        code: 0xF0741
        title: Theme.tr("sys.touchpad")
        SliderSetting { text: Theme.tr("sys.speed"); from: -100; to: 100; step: 5; mark: 0; value: Math.round((page.pad.sensitivity ?? 0) * 100); words: page.signed; onChanged: v => page.set("touchpad", { sensitivity: v / 100 }) }
        SliderSetting { text: Theme.tr("sys.scrolling"); from: 10; to: 150; step: 5; value: Math.round((page.pad.scroll ?? 0.5) * 100); words: v => page.number(v, 2) + "×"; onChanged: v => page.set("touchpad", { scroll: v / 100 }) }
        SwitchSetting { text: Theme.tr("sys.tap"); on: page.pad.tap ?? true; onChanged: on => page.set("touchpad", { tap: on }) }
        SwitchSetting { text: Theme.tr("sys.natural"); on: page.pad.natural ?? true; onChanged: on => page.set("touchpad", { natural: on }) }
        SwitchSetting { text: Theme.tr("sys.dwt"); on: page.pad.dwt ?? true; onChanged: on => page.set("touchpad", { dwt: on }) }
        Setting { text: Theme.tr("sys.right_click") }
        Choices {
            options: [{ value: true, text: Theme.tr("sys.two_fingers") }, { value: false, text: Theme.tr("sys.corner") }]
            value: page.pad.clickfinger ?? true
            onPicked: v => page.set("touchpad", { clickfinger: v })
        }
    }
}
