// Control center (sliders icon in the bar's dark pill, next to the bell): the quick
// switches in one place, laid out like a phone's.
//
// A round button switches (Wi-Fi radio, Bluetooth, do not disturb, night light), the
// rest of a row opens its menu (Wi-Fi, Bluetooth) or starts the action (TV: Network
// Displays through ~/.local/bin/cast, screenshots and the color picker through
// ~/.local/bin/shot). It closes first, so a screenshot never shows it.
//
// Sound, brightness, Wi-Fi and Bluetooth come from their menus, which are current
// all the time; only the TV is asked every 2 s while this is open.
import QtQuick
import Quickshell
import Quickshell.Io
import "../ui"

Popup {
    id: menu
    title: Theme.tr("cc.title")
    cardWidth: 396
    spacing: 10

    required property SoundMenu sound
    required property BrightnessMenu light
    required property WifiMenu wifi
    required property BluetoothMenu bluetooth
    readonly property string bin: Quickshell.env("HOME") + "/.local/bin/"

    // ------------------------------------------------------------- state
    property bool dnd: false
    FileView {      // what the bar's bell shows
        id: bell
        path: Quickshell.env("XDG_RUNTIME_DIR") + "/notifications.status"
        blockAllReads: true
        printErrors: false
        watchChanges: true
        onFileChanged: menu.readBell()
    }
    function readBell(): void {
        bell.reload();
        dnd = bell.text().includes('"dnd"');
    }
    property var night: ({ on: false, text: " ", missing: false })
    Process {
        id: nightlight
        stdout: StdioCollector { onStreamFinished: if (text) menu.night = JSON.parse(text); }
    }
    function askNight(command: string): void {
        nightlight.command = [bin + "nightlight", command];
        nightlight.running = true;
    }
    property string cast: "off"
    property bool hasPicker: true
    Process {
        id: outside
        command: ["sh", "-c", '"$1" status; command -v hyprpicker', "sh", menu.bin + "cast"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.trim().split("\n");
                menu.cast = lines[0] || "off";
                menu.hasPicker = lines.length > 1;
            }
        }
    }
    Timer {
        running: menu.visible
        interval: 2000
        repeat: true
        onTriggered: { outside.running = true; menu.light.read(); }
    }
    onOpened: {
        light.read();
        readBell();
        outside.running = true;
        askNight("status");
    }

    // ----------------------------------------------------------- actions
    // Close first, then act: the window has to be off the screen
    function later(command: var, wait: int): void {
        close();
        go.command = command;
        go.interval = wait;
        go.restart();
    }
    Timer { id: go; property var command; onTriggered: Quickshell.execDetached(command) }
    function switchTo(other: Popup): void {     // the other menu opens in the same place
        close();
        if (centered)
            other.open(true, false);
        else
            other.openAt(cursorX);
    }

    // ------------------------------------------------------------- parts
    component Card: Rectangle {
        radius: 18
        color: Theme.alpha(Theme.bgAlt, 0.8)
    }
    component Circle: Rectangle {
        id: circle
        property int code
        property bool on: false
        property bool hot: false
        function wiggle(): void { glyph.wiggle(); }
        width: 34
        height: 34
        radius: 17
        color: on ? Theme.accent : Theme.alpha(Theme.steel, hot ? 0.7 : 0.35)
        Behavior on color { ColorAnimation { duration: 180 } }
        onOnChanged: glyph.wiggle()
        Rectangle {                     // soft glow
            anchors { fill: parent; margins: -3 }
            z: -1
            radius: width / 2
            visible: circle.on
            color: Theme.alpha(Theme.accent, 0.13)
        }
        Icon {
            id: glyph
            anchors.centerIn: parent
            code: circle.code
            size: 19
            font.family: "JetBrainsMono Nerd Font Propo"    // as wide as its ink: centered
            color: circle.on ? Theme.bg : Theme.fgMuted
        }
    }
    component Status: Label {
        property bool on: false
        size: 11
        color: on ? Theme.fgMuted : Theme.comment
        elide: Text.ElideRight
    }
    // round switch, and a text that leads somewhere
    component Connection: Item {
        id: row
        property alias code: circle.code
        property alias on: circle.on
        property string name
        property string status
        signal switched
        signal opened
        width: parent.width
        height: 42
        Pressable {
            anchors.fill: parent
            radius: 14
            color: Theme.alpha(Theme.steel, hot ? 0.35 : 0)
            onClicked: row.opened()
        }
        Pressable {
            id: button
            x: 4
            anchors.verticalCenter: parent.verticalCenter
            width: 34
            height: 34
            color: "transparent"
            onClicked: row.switched()
            Circle { id: circle; hot: button.hot }
        }
        Column {
            anchors { left: button.right; leftMargin: 12; right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter }
            Label { text: row.name; size: 14 }
            Status { width: parent.width; text: row.status; on: row.on }
        }
    }
    component Tile: Pressable {
        id: tile
        property alias code: circle.code
        property alias on: circle.on
        property string name
        property string status
        property bool missing: false
        property bool wide: false
        radius: 18
        color: hot ? Theme.alpha(Theme.steel, 0.35) : Theme.alpha(Theme.bgAlt, 0.8)
        onHeated: circle.wiggle()
        Circle {
            id: circle
            x: tile.wide ? 12 : (tile.width - width) / 2
            y: 10
            opacity: tile.missing ? 0.4 : 1
        }
        Column {
            x: tile.wide ? 56 : 3
            y: tile.wide ? 11 : 48
            width: tile.width - x - 3
            Label {
                width: parent.width
                text: tile.name
                size: tile.wide ? 14 : 12
                elide: Text.ElideRight
                horizontalAlignment: tile.wide ? Text.AlignLeft : Text.AlignHCenter
            }
            Status {
                width: parent.width
                text: tile.status
                size: tile.wide ? 11 : 10       // "on until 07:12" just fits
                on: tile.on
                horizontalAlignment: tile.wide ? Text.AlignLeft : Text.AlignHCenter
                Binding on color { when: tile.missing; value: Theme.yellow }
            }
        }
    }
    component SliderCard: Card {
        property string name
        default property alias content: place.data
        width: parent.width
        height: 58
        Label { x: 14; y: 8; text: parent.name; size: 13 }
        Item { id: place; y: 24; width: parent.width; height: 34 }
    }

    // -------------------------------------------------------------- view
    Item {
        width: parent.width
        height: 156
        Card {
            id: left
            width: (parent.width - 10) / 2
            height: parent.height
            Column {
                anchors { fill: parent; margins: 8; topMargin: 11 }
                spacing: 4
                Connection {
                    code: on ? 0xF05A9 : 0xF05AA
                    on: menu.wifi.on
                    name: Theme.tr("wifi.title")
                    status: menu.wifi.net.current?.[0] ?? Theme.tr(on ? "cc.not_connected" : "common.off")
                    onSwitched: menu.wifi.power(!on)
                    onOpened: menu.switchTo(menu.wifi)
                }
                Connection {
                    code: on ? 0xF00AF : 0xF00B2
                    on: menu.bluetooth.on
                    name: "Bluetooth"
                    status: Theme.tr(on ? "common.on" : "common.off")
                    onSwitched: menu.bluetooth.power(!on)
                    onOpened: menu.switchTo(menu.bluetooth)
                }
                Connection {
                    code: on ? 0xF0119 : 0xF0118
                    on: menu.cast === "live"
                    name: Theme.tr("cc.tv")
                    status: Theme.tr("cc.tv_" + menu.cast)
                    onSwitched: menu.later([menu.bin + "cast", "open"], 90)
                    onOpened: menu.later([menu.bin + "cast", "open"], 90)
                }
            }
        }
        Item {
            anchors { left: left.right; leftMargin: 10; right: parent.right }
            height: parent.height
            Tile {
                width: parent.width
                height: 54
                wide: true
                code: 0xF00A0
                on: menu.dnd
                name: Theme.tr("cc.dnd")
                status: Theme.tr(on ? "common.on" : "common.off")
                onClicked: {
                    Quickshell.execDetached([menu.bin + "notifications", "dnd"]);
                    menu.dnd = !menu.dnd;       // the bell's file follows in a moment
                }
            }
            Tile {
                y: 64
                width: (parent.width - 10) / 2
                height: 92
                code: 0xF0594
                on: menu.night.on
                missing: menu.night.missing
                name: Theme.tr("cc.night")
                status: missing ? Theme.tr("cc.missing") : menu.night.text
                onClicked: if (!missing) menu.askNight("toggle")
            }
            Tile {
                x: width + 10
                y: 64
                width: (parent.width - 10) / 2
                height: 92
                code: 0xF020A
                missing: !menu.hasPicker
                name: Theme.tr("cc.picker")
                status: Theme.tr(missing ? "cc.missing" : "cc.picker_sub")
                onClicked: if (!missing) menu.later([menu.bin + "shot", "pick"], 250)
            }
        }
    }

    SliderCard {
        name: Theme.tr("cc.display")
        SliderRow {
            icon: menu.light.iconFor(slider.shown)
            from: 1
            value: menu.light.percent
            onMoved: value => menu.light.set(value)
        }
    }
    SliderCard {
        name: Theme.tr("cc.sound")
        SliderRow {
            icon: menu.sound.icon
            value: menu.sound.level
            muted: menu.sound.output?.mute ?? false
            clickable: true
            onIconClicked: menu.sound.toggleMute()
            onMoved: value => {
                if (muted)                      // moving it means: I want to hear something
                    menu.sound.toggleMute();
                menu.sound.setLevel(value);
            }
        }
    }

    Card {
        width: parent.width
        height: 112
        Icon { id: camera; x: 12; y: 10; code: 0xF0E51; size: 17; color: Theme.accent }
        Label { anchors { left: camera.right; leftMargin: 8; verticalCenter: camera.verticalCenter } text: Theme.tr("shot.title"); size: 13 }
        Label {
            anchors { right: parent.right; rightMargin: 13; verticalCenter: camera.verticalCenter }
            text: Theme.tr("cc.shot_hint")
            size: 11
            color: Theme.comment
        }
        Row {
            id: shots
            x: 12
            y: 41
            width: parent.width - 24
            spacing: 8
            Repeater {
                model: [["area", 0xF0A6D], ["window", 0xF05B2], ["screen", 0xF037A]]
                Pressable {
                    id: shot
                    required property var modelData
                    width: (shots.width - 16) / 3
                    height: 60
                    radius: 14
                    color: hot ? Theme.accent : Theme.alpha(Theme.steel, 0.25)
                    onHeated: picture.wiggle()
                    onClicked: menu.later([menu.bin + "shot", modelData[0]], 250)
                    Icon {
                        id: picture
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 8
                        code: shot.modelData[1]
                        size: 21
                        font.family: "JetBrainsMono Nerd Font Propo"
                        color: shot.hot ? Theme.bg : Theme.accent
                    }
                    Label {
                        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 6 }
                        text: Theme.tr("shot." + shot.modelData[0])
                        size: 12
                        color: shot.hot ? Theme.bg : Theme.fgMuted
                    }
                }
            }
        }
    }
}
