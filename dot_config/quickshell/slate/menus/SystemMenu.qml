// System menu (SUPER+ALT+Space): one place for everything one usually adjusts.
//
// The hub is a grid of round tiles with a live status line each. Some open other menus
// or tools, the others are pages in this window (menus/system/): displays, mouse,
// keyboard, nightlight, idle. popup-cmd system-menu show --center PAGE opens one.
//
// Everything applies at once and is kept in ~/.local/state/slate/settings.json
// (system-backend.py, settings.py). Risky display changes ask "keep?" and undo
// themselves after 15 s.
//
// Keys: arrows / Tab move, Enter picks, Escape goes back (on the hub: closes).
import QtQuick
import Quickshell
import "../ui"
import "system"

Popup {
    id: menu
    title: page ? Theme.tr("sys." + page) : hello
    titled: false
    cardWidth: 600
    cardAlpha: page ? 0.97 : 0.92
    padding: 22
    anchorHeight: hubHeight                 // the title stays put whatever the page

    signal launch(string line)              // another menu (shell.qml)

    readonly property int hubHeight: 492
    readonly property var tiles: [
        { id: "wifi", icon: 0xF05A9, name: Theme.tr("wifi.title"), popup: "wifi-popup" },
        { id: "bluetooth", icon: 0xF00AF, name: "Bluetooth", popup: "bluetooth-popup" },
        { id: "sound", icon: 0xF057E, name: "Sound", popup: "sound-popup" },
        { id: "power", icon: 0xF12A3, name: Theme.tr("power.title"), popup: "power-popup" },
        { id: "displays", icon: 0xF037A }, { id: "mouse", icon: 0xF037D }, { id: "keyboard", icon: 0xF030C },
        { id: "nightlight", icon: 0xF0594 }, { id: "idle", icon: 0xF04B2 },
        { id: "wallpaper", icon: 0xF02E9, run: ["wallpaper", "pick"] },
        { id: "keybinds", icon: 0xF097B, popup: "keybinds" },
        { id: "updates", icon: 0xF06B0, name: "Updates",
          run: ["uwsm", "app", "--", "kitty", "--class", "system_update", "-e", "sh", "-c",
                "sudo pacman -Syu; echo; read -n1 -rsp 'Done, press any key '"] },
    ]
    readonly property var pages: ({ displays: displaysPage, mouse: mousePage, keyboard: keyboardPage, nightlight: nightPage, idle: idlePage })
    property string page: ""                // "": the hub
    property int chosen: 0                  // tile
    property string hello
    property bool changing: false           // the screens are being rearranged

    // Parts of the state, new only when they really changed: every change would build
    // the page's rows again
    component Part: QtObject {
        required property string key
        readonly property string text: JSON.stringify(backend.state[key] ?? null)
        readonly property var value: JSON.parse(text)
    }
    Item {
        visible: false
        property Part displays: Part { id: displays; key: "displays" }
        property Part mouse: Part { id: mouseState; key: "mouse" }
        property Part pad: Part { id: padState; key: "touchpad" }
        property Part keyboard: Part { id: keyboard; key: "keyboard" }
        property Part night: Part { id: night; key: "nightlight" }
        property Part idle: Part { id: idle; key: "idle" }
    }
    Backend {
        id: backend
        name: "system"
        onMessage: data => {
            if (!data.settled)
                return;
            // moving workspaces to another screen closes the menus: come back
            if (menu.changing && !menu.visible)
                menu.launch("system-menu show --center displays");
            menu.changing = false;
        }
    }
    function send(data: var): void { backend.send(data); }
    function change(data: var): void { changing = true; backend.send(data); }

    // -------------------------------------------------------------- moving
    function prepare(done: var): void {
        const h = new Date().getHours();
        hello = Theme.tr("sys.greet_" + (h < 5 || h >= 22 ? "night" : h < 11 ? "morning" : h < 18 ? "day" : "evening"));
        page = options.find(o => pages[o]) ?? "";
        idlePage.source = "";
        done();
    }
    onOpened: {
        send({ do: "look" });
        head.restart();
        if (!page)
            for (const tile of hub.children)
                tile.pop?.begin();
    }
    onVisibleChanged: if (!visible && page === "nightlight") send({ do: "night_refresh" })     // ends a preview
    function go(to: string): void {
        if (page === "nightlight")
            send({ do: "night_refresh" });
        slide.from = to ? 40 : -40;
        page = to;
        if (!to)
            send({ do: "look" });
        firstItem.forceActiveFocus();
        head.restart();
        slide.restart();
    }
    function back(): bool {
        if ((backend.state.confirm ?? 0) > 0)
            send({ do: "revert" });
        else if (page)
            go("");
        else
            return false;
        return true;
    }
    function pick(index: int): void {
        const tile = tiles[index];
        chosen = index;
        if (pages[tile.id])
            go(tile.id);
        else if (tile.popup)
            launch(tile.popup + " show --center --from-menu");
        else {
            close();
            Quickshell.execDetached(tile.run[0] === "wallpaper" ? [Quickshell.env("HOME") + "/.local/bin/wallpaper", "pick"] : tile.run);
        }
    }
    firstFocus: firstItem
    onKeyPressed: event => {
        if (page) {
            if (event.key === Qt.Key_Left && event.modifiers & Qt.AltModifier) {
                back();
                event.accepted = true;
            }
            return;
        }
        const by = { [Qt.Key_Left]: -1, [Qt.Key_Right]: 1, [Qt.Key_Up]: -4, [Qt.Key_Down]: 4, [Qt.Key_Tab]: 1, [Qt.Key_Backtab]: -1 }[event.key];
        event.accepted = true;
        if (by)
            chosen = (chosen + by + tiles.length) % tiles.length;
        else if ([Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(event.key))
            pick(chosen);
        else
            event.accepted = false;
    }

    // ---------------------------------------------------------------- view
    Item {
        id: firstItem
        width: parent.width
        height: 62
        // Tab on the hub moves between the tiles, not out of here
        Keys.onTabPressed: event => { if (menu.page) event.accepted = false; else menu.keyPressed(event); }
        Keys.onBacktabPressed: event => { if (menu.page) event.accepted = false; else menu.keyPressed(event); }
        Pressable {
            visible: menu.page !== ""
            width: 34
            height: 34
            radius: 17
            color: hot ? Theme.accent : Theme.alpha(Theme.steel, 0.3)
            onClicked: menu.back()
            Icon { anchors.centerIn: parent; code: 0xF0141; size: 19; font.family: Theme.fontIcon; color: parent.hot ? Theme.bg : Theme.accent }
        }
        Typed { id: head; anchors.horizontalCenter: parent.horizontalCenter; y: 2; text: menu.title; size: 21; color: Theme.fg }
        Label { y: 34; width: parent.width; horizontalAlignment: Text.AlignHCenter; text: Theme.tr(menu.page ? "sys." + menu.page + "_sub" : "sys.what"); size: 12; color: Theme.comment }
    }
    Item {
        id: view
        width: parent.width
        height: menu.page ? menu.pages[menu.page].height : hub.height
        ParallelAnimation {
            id: slide
            property int from: 40
            NumberAnimation { target: view; property: "x"; from: slide.from; to: 0; duration: 200; easing.type: Easing.OutCubic }
            NumberAnimation { target: view; property: "opacity"; from: 0; to: 1; duration: 180 }
        }
        Grid {
            id: hub
            visible: !menu.page
            width: parent.width
            columns: 4
            rowSpacing: 10
            Repeater {
                model: menu.tiles
                Item {
                    id: tile
                    required property var modelData
                    required property int index
                    readonly property bool hot: menu.chosen === index
                    readonly property PopIn pop: PopIn { target: tile; delay: tile.index * 22 }
                    width: hub.width / 4
                    height: 114
                    onHotChanged: if (hot) glyph.wiggle()

                    Repeater {              // soft glow
                        model: [18, 9]
                        Rectangle {
                            required property int modelData
                            anchors.centerIn: circle
                            visible: tile.hot
                            width: circle.width + modelData
                            height: width
                            radius: width / 2
                            color: Theme.alpha(Theme.accent, 0.1)
                        }
                    }
                    Rectangle {
                        id: circle
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 36 - height / 2
                        width: tile.hot ? 62 : 58
                        height: width
                        radius: tile.hot ? width / 2 : 20
                        color: tile.hot ? Theme.accent : Theme.alpha(Theme.steel, 0.3)
                        Behavior on width { NumberAnimation { duration: 200; easing.type: Easing.OutBack } }
                        Behavior on radius { NumberAnimation { duration: 200 } }
                        Behavior on color { ColorAnimation { duration: 160 } }
                        Icon { id: glyph; anchors.centerIn: parent; code: tile.modelData.icon; size: 25; font.family: Theme.fontIcon; color: tile.hot ? Theme.bg : Theme.accent }
                    }
                    Label {
                        y: 71
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        text: tile.modelData.name ?? Theme.tr("sys." + tile.modelData.id)
                        size: 13
                        color: tile.hot ? Theme.fg : Theme.fgMuted
                    }
                    Label {
                        y: 91
                        x: 4
                        width: parent.width - 8
                        horizontalAlignment: Text.AlignHCenter
                        text: backend.state.hub?.[tile.modelData.id] ?? ""
                        size: 11
                        color: tile.modelData.id === "updates" && backend.state.updates ? Theme.accent : Theme.comment
                        elide: Text.ElideRight
                    }
                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        // not when the grid only appears under a resting mouse
                        onPositionChanged: menu.chosen = tile.index
                        onClicked: menu.pick(tile.index)
                    }
                }
            }
        }
        DisplaysPage { id: displaysPage; visible: menu.page === "displays"; width: parent.width; menu: menu; displays: displaysPart }
        MousePage { id: mousePage; visible: menu.page === "mouse"; width: parent.width; menu: menu; mouse: mouseState.value ?? {}; pad: padState.value ?? {} }
        KeyboardPage { id: keyboardPage; visible: menu.page === "keyboard"; width: parent.width; menu: menu; keyboard: keyboard.value ?? { options: [] } }
        NightPage { id: nightPage; visible: menu.page === "nightlight"; width: parent.width; menu: menu; night: night.value ?? { range: [2500, 6000] } }
        IdlePage { id: idlePage; visible: menu.page === "idle"; width: parent.width; menu: menu; idle: idle.value ?? { values: [[0, ""]], ac: {}, battery: {} } }
    }
    readonly property var displaysPart: displays.value ?? { screens: [] }

    // "All good? Otherwise it goes back in 12 s"
    Item { visible: confirm.visible; width: 1; height: 8 }
    Rectangle {
        id: confirm
        visible: (backend.state.confirm ?? 0) > 0
        width: parent.width
        height: 46
        radius: 12
        color: Theme.alpha(Theme.accent, 0.12)
        border { width: 1; color: Theme.alpha(Theme.accent, 0.5) }
        Label { x: 14; height: parent.height; text: Theme.glyph(0xF0DDC); size: 18; color: Theme.accent }
        Label { x: 44; height: parent.height; text: Theme.tr("sys.confirm", { n: backend.state.confirm ?? 0 }); size: 13 }
        Row {
            anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
            spacing: 8
            ActionButton { text: Theme.tr("sys.undo"); onClicked: menu.send({ do: "revert" }) }
            ActionButton { text: Theme.tr("sys.keep"); color: Theme.accent; ink: Theme.bg; onClicked: menu.send({ do: "keep" }) }
        }
    }
    Label { width: parent.width; height: 26; verticalAlignment: Text.AlignBottom; horizontalAlignment: Text.AlignHCenter; text: Theme.tr(menu.page ? "sys.page_hint" : "sys.home_hint"); size: 11; color: Theme.comment }
}
