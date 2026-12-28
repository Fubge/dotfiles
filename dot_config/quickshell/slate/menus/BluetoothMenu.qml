// Bluetooth (click on the icon in the bar, SUPER+SHIFT+B): on/off, paired devices,
// search for new ones and pair them.
//
// ~/.local/lib/popup/bluetooth-backend.py talks to BlueZ and is the pairing agent
// (a code to type on a keyboard shows up in the device's row); this is only the view.
// A click connects or disconnects; the arrow opens the card: Connect, "Pair again"
// (forgets the device and pairs it as soon as the search sees it) and "Forget" (asks
// once). The search stops when the menu closes, pairing goes on.
import QtQuick
import Quickshell
import "../ui"

Popup {
    id: menu
    title: Theme.tr("bluetooth.title")
    cardWidth: 380

    readonly property alias bt: backend.state
    readonly property bool on: bt.powered ?? false
    readonly property bool searching: bt.searching ?? false
    property string openCard: ""            // device (D-Bus path) whose card is open
    property bool sure: false               // "Forget" was clicked once

    Backend { id: backend; name: "bluetooth" }

    onVisibleChanged: {
        backend.send({ do: visible ? "shown" : "hidden" });
        openCard = "";
        sure = false;
    }
    function power(on: bool): void { backend.send({ do: "power", on: on }); }   // also the control center
    function back(): bool {
        const open = openCard;
        openCard = "";
        return !!open;
    }

    corner: SwitchButton {
        on: menu.on
        enabled: menu.bt.adapter ?? false
        onClicked: menu.power(!menu.on)
    }

    component Device: DeviceRow {
        id: row
        required property string modelData
        readonly property var d: menu.bt.devices?.[modelData] ?? {}
        icon: ({ "audio-headset": 0xF02CB, "audio-headphones": 0xF02CB, "audio-card": 0xF04C3, "input-keyboard": 0xF030C,
                 "input-mouse": 0xF037D, "input-tablet": 0xF037D, "input-gaming": 0xF0297, "phone": 0xF011C,
                 "computer": 0xF0322 })[d.icon] ?? 0xF00AF
        text: d.name ?? ""
        status: d.status ? d.status
            : !d.paired ? Theme.tr("bluetooth.click_to_pair")
            : d.connected ? Theme.tr("common.connected") + (d.battery >= 0 ? `  ·  ${d.battery}%` : "") : ""
        active: (d.paired && d.connected) ?? false
        busy: !!d.status
        hasMore: d.paired ?? false
        expanded: menu.openCard === modelData
        onClicked: backend.send({ do: d.paired ? "toggle" : "pair", path: modelData })
        onMoreClicked: {
            menu.sure = false;
            menu.openCard = expanded ? "" : modelData;
        }

        Label {
            x: 36
            text: (row.d.address ?? "") + (row.d.trusted ? Theme.tr("bluetooth.trusted") : "")
            size: 12
            color: Theme.comment
        }
        Row {
            id: actions
            width: parent.width
            spacing: 6
            readonly property real part: (width - spacing * 2) / 3
            ActionButton {
                width: actions.part
                text: Theme.tr(row.d.connected ? "common.disconnect" : "common.connect")
                onClicked: backend.send({ do: "toggle", path: row.modelData })
            }
            ActionButton {
                width: actions.part
                text: Theme.tr("bluetooth.pair_again")
                onClicked: {
                    menu.openCard = "";
                    backend.send({ do: "repair", path: row.modelData });
                }
            }
            ActionButton {
                width: actions.part
                danger: menu.sure
                text: Theme.tr(menu.sure ? "common.sure" : "common.forget")
                onClicked: {
                    if (menu.sure) {
                        menu.openCard = "";
                        backend.send({ do: "forget", path: row.modelData });
                    }
                    menu.sure = !menu.sure;
                }
            }
        }
    }

    Note {
        visible: !menu.on
        text: Theme.tr(menu.bt.adapter ? "bluetooth.is_off" : "bluetooth.no_adapter")
    }
    Section { visible: (menu.bt.paired ?? []).length > 0; text: Theme.tr("bluetooth.my_devices") }
    Repeater { model: ScriptModel { values: menu.bt.paired ?? [] } delegate: Device {} }
    Section {
        visible: menu.searching || (menu.bt.found ?? []).length > 0
        busy: menu.searching
        // still pairing after the search stopped
        text: Theme.tr(menu.searching ? "bluetooth.searching" : "bluetooth.pairing_section")
    }
    Note {
        visible: menu.searching && (!!menu.bt.repair || !(menu.bt.found ?? []).length)
        text: menu.bt.repair ? Theme.tr("bluetooth.repair_hint", { name: menu.bt.repair }) : Theme.tr("bluetooth.pair_hint")
    }
    ScrollList {
        visible: (menu.bt.found ?? []).length > 0
        maxHeight: 5 * 52 - 2
        Repeater { model: ScriptModel { values: menu.bt.found ?? [] } delegate: Device {} }
    }
    Line { visible: menu.on }
    MenuRow {
        visible: menu.on
        icon: menu.searching ? 0xF0349 : 0xF0415
        spinning: menu.searching
        text: Theme.tr(menu.searching ? "bluetooth.stop_search" : "bluetooth.add_device")
        onClicked: backend.send({ do: "search", on: !menu.searching })
    }
}
