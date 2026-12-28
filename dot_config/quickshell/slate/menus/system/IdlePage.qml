// Lock and idle: when to dim, lock, switch off, suspend, on the charger and on battery
import QtQuick
import "../../ui"

Column {
    id: page
    required property var menu
    property var idle: ({ values: [[0, ""]], ac: {}, battery: {} })
    property string source                  // "": where the power comes from now
    readonly property string shown: source || (idle.on_ac ? "ac" : "battery")
    readonly property var steps: idle[shown]
    function set(values: var): void { menu.send({ do: "idle", source: shown, values: values }); }
    spacing: 10

    Choices {
        options: [{ value: "ac", icon: 0xF06A5, text: Theme.tr("sys.on_ac") + (page.idle.on_ac ? Theme.tr("sys.now") : "") },
                  { value: "battery", icon: 0xF0080, text: Theme.tr("sys.on_battery") + (page.idle.on_ac ? "" : Theme.tr("sys.now")) }]
        value: page.shown
        onPicked: v => page.source = v
    }
    Card {
        code: 0xF0341
        title: Theme.tr(page.shown === "ac" ? "sys.on_ac" : "sys.on_battery")
        Repeater {
            model: [["dim", "dim"], ["lock", "lock"], ["off", "screen_off"], ["suspend", "suspend"]]
            Setting {
                id: row
                required property var modelData
                text: Theme.tr("sys." + modelData[1])
                Stepper {
                    values: page.idle.values
                    value: page.steps[row.modelData[0]] ?? 0
                    onChanged: v => page.set({ [row.modelData[0]]: v })
                    Connections { target: page; function onShownChanged(): void { put = -1; } }
                }
            }
        }
        Setting { text: Theme.tr("sys.lid"); sub: Theme.tr("sys.lid_sub") }
        Choices {
            options: [{ value: "suspend", text: Theme.tr("sys.lid_sleep") }, { value: "on", text: Theme.tr("sys.lid_on") }]
            value: page.steps.lid ?? "suspend"
            onPicked: v => page.set({ lid: v })
        }
    }
    Label { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: Theme.tr("sys.idle_tip"); size: 11; color: Theme.comment; wrapMode: Text.WordWrap }
}
