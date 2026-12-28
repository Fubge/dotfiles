// Wi-Fi (click on the network icon in the bar, SUPER+N): on/off, the network in
// use, saved and new networks; join, type a password, forget.
//
// ~/.local/lib/popup/wifi-backend.py talks to NetworkManager; this is only the view.
// Opening starts a scan (again every 20 s while open). A click joins; a secured new
// network opens a password field in its row, a wrong password brings it back. The
// arrow (or a click on the network in use) opens its card: signal, band, Disconnect,
// Auto-join (orange: joins by itself), Forget (asks once). Enterprise and hidden
// networks go through "Network settings". Escape closes an open card first.
import QtQuick
import Quickshell
import "../ui"

Popup {
    id: menu
    title: Theme.tr("wifi.title")
    cardWidth: 380

    readonly property alias net: backend.state
    readonly property bool on: net.enabled ?? false
    property string openCard: ""            // network whose card is open
    property string asking: ""              // network whose password field is open
    property string problem: ""             // why it asks (again)
    property bool sure: false               // "Forget" was clicked once

    Backend {
        id: backend
        name: "wifi"
        onMessage: data => {
            if (data.ask) {                 // most likely a wrong password
                menu.openCard = "";
                menu.problem = Theme.tr("wifi.wrong_password");
                menu.asking = data.ask;
                menu.shake(data.ask);
            }
        }
    }
    signal shake(string ssid)

    onVisibleChanged: {
        backend.send({ do: visible ? "shown" : "hidden" });
        if (!visible)
            openCard = asking = problem = "";
        sure = false;
    }
    function power(on: bool): void { backend.send({ do: "power", on: on }); }   // also the control center
    function back(): bool {
        const open = openCard || asking;
        openCard = asking = "";
        return !!open;
    }
    function toggleCard(ssid: string): void {
        sure = false;
        asking = "";
        openCard = openCard === ssid ? "" : ssid;
    }
    function click(n: var): void {
        if (n.status)
            return;
        if (n.active)
            toggleCard(n.ssid);
        else if (n.enterprise && !n.known)
            settings();
        else if (n.secured && !n.known) {
            openCard = problem = "";
            asking = n.ssid;
        } else {
            openCard = asking = "";
            backend.send({ do: "join", ssid: n.ssid });
        }
    }
    function submit(ssid: string, password: string): void {
        if (password.length < 8) {
            problem = Theme.tr("wifi.min_8");
            shake(ssid);
            return;
        }
        asking = problem = "";
        backend.send({ do: "join", ssid: ssid, password: password });
    }
    function settings(): void {
        close();
        Quickshell.execDetached(["uwsm", "app", "--", "nm-connection-editor"]);
    }

    corner: SwitchButton {
        on: menu.on
        enabled: (menu.net.adapter ?? false) && menu.net.hw
        onClicked: menu.power(!menu.on)
    }

    component Network: DeviceRow {
        id: row
        required property string modelData
        readonly property var n: menu.net.nets?.[modelData] ?? {}
        readonly property bool asks: menu.asking === modelData
        icon: (n.secured ? [0xF0921, 0xF0924, 0xF0927, 0xF092A] : [0xF091F, 0xF0922, 0xF0925, 0xF0928])[Math.min(3, Math.floor((n.strength ?? 0) / 26))]
        text: modelData
        status: n.status ? n.status
            : n.active ? Theme.tr("common.connected") + (menu.net.ip ? "  ·  " + menu.net.ip : "")
            : n.known ? Theme.tr(n.auto ? "wifi.saved" : "wifi.saved_manual")
            : n.enterprise ? Theme.tr("wifi.enterprise")
            : n.secured ? n.security ?? "" : Theme.tr("wifi.open_network")
        active: n.active ?? false
        busy: !!n.status
        hasMore: n.known ?? false
        expanded: asks || menu.openCard === modelData
        onClicked: menu.click(n)
        onMoreClicked: menu.toggleCard(modelData)
        onAsksChanged: if (asks) { password.text = ""; password.focusInput(); }
        Connections {
            target: menu
            function onShake(ssid: string): void { if (ssid === row.modelData) row.shake(); }
        }

        Label {
            x: 36
            width: parent.width - 36
            visible: !row.asks || menu.problem
            text: row.asks ? menu.problem
                : Theme.tr("wifi.signal", { strength: row.n.strength ?? 0, band: row.n.band ?? "", security: row.n.security ?? "" })
            size: 12
            color: row.asks ? Theme.red : Theme.comment
            elide: Text.ElideRight
        }
        Row {
            visible: row.asks
            width: parent.width
            spacing: 6
            Field {
                id: password
                width: parent.width - join.width - 6
                height: 30
                size: 13
                password: true
                placeholder: Theme.tr("wifi.password_for", { ssid: row.modelData })
                onAccepted: menu.submit(row.modelData, text)
            }
            ActionButton {
                id: join
                height: 30
                text: Theme.tr("wifi.join")
                onClicked: menu.submit(row.modelData, password.text)
            }
        }
        Row {
            id: actions
            visible: !row.asks
            width: parent.width
            spacing: 6
            readonly property real part: (width - spacing * 2) / 3
            ActionButton {
                width: actions.part
                text: Theme.tr(row.n.active ? "common.disconnect" : "common.connect")
                onClicked: {
                    menu.openCard = "";
                    backend.send({ do: row.n.active ? "leave" : "join", ssid: row.modelData });
                }
            }
            ActionButton {
                visible: row.n.known ?? false
                width: actions.part
                text: Theme.tr("wifi.auto_join")
                ink: row.n.auto ? Theme.accent : Theme.comment
                onClicked: backend.send({ do: "auto", ssid: row.modelData, on: !row.n.auto })
            }
            ActionButton {
                visible: row.n.known ?? false
                width: actions.part
                danger: menu.sure
                text: Theme.tr(menu.sure ? "common.sure" : "common.forget")
                onClicked: {
                    if (menu.sure) {
                        menu.openCard = "";
                        backend.send({ do: "forget", ssid: row.modelData });
                    }
                    menu.sure = !menu.sure;
                }
            }
        }
    }

    Section { visible: !!menu.net.wired; text: Theme.tr("wifi.wired") }
    Item {
        visible: !!menu.net.wired
        width: parent.width
        height: 50
        Icon { code: 0xF0200; x: 14; width: 20; anchors.verticalCenter: parent.verticalCenter; color: Theme.accent }
        Column {
            x: 46
            anchors.verticalCenter: parent.verticalCenter
            Label { text: Theme.tr("wifi.ethernet"); color: Theme.accent }
            Label { text: Theme.tr("common.connected") + "  ·  " + (menu.net.wired || ""); size: 12; color: Theme.fgMuted }
        }
    }
    Note {
        visible: !menu.on
        text: Theme.tr(menu.net.nm === false ? "wifi.nm_down" : menu.net.adapter === false ? "wifi.no_adapter"
                       : menu.net.hw === false ? "wifi.hw_blocked" : "wifi.is_off")
    }
    Section { visible: (menu.net.current ?? []).length > 0; text: Theme.tr("common.connected") }
    Repeater { model: ScriptModel { values: menu.net.current ?? [] } delegate: Network {} }
    Section { visible: (menu.net.saved ?? []).length > 0; text: Theme.tr("wifi.saved_networks") }
    Repeater { model: ScriptModel { values: menu.net.saved ?? [] } delegate: Network {} }
    Section {
        readonly property bool none: !(menu.net.other ?? []).length
        visible: menu.on
        busy: menu.net.scanning ?? false
        text: Theme.tr(busy && none ? "wifi.searching" : "wifi.other_networks")
    }
    ScrollList {
        visible: (menu.net.other ?? []).length > 0
        maxHeight: 6 * 52 - 2
        Repeater { model: ScriptModel { values: menu.net.other ?? [] } delegate: Network {} }
    }
    Note {
        visible: menu.on && !menu.net.scanning && !(menu.net.other ?? []).length
        text: Theme.tr("wifi.none_around")
    }
    Line {}
    MenuRow {
        visible: menu.on
        icon: 0xF0450
        text: Theme.tr(spinning ? "wifi.scanning" : "wifi.scan_again")
        spinning: menu.net.scanning ?? false
        onClicked: backend.send({ do: "scan" })
    }
    MenuRow {
        icon: 0xF0493
        text: Theme.tr("wifi.settings")
        onClicked: menu.settings()
    }
}
