// Brightness (click on the icon in the bar or on the pill): the screen, and the
// keyboard backlight below it when the laptop has one.
//
// The percentage is perceived brightness (square-root curve, like the brightness
// keys: brightnessctl -e2) over the hardware range: 1% = darkest step (raw 1; 0 is
// panel off), 100% = full. ~/.local/bin/brightness shows the same numbers in the
// bar. The control center uses the same values from here.
import QtQuick
import Quickshell
import Quickshell.Io
import "../ui"

Popup {
    id: menu
    title: Theme.tr("brightness.title")
    cardWidth: 330
    firstFocus: screen.slider

    // first backlight and keyboard light the kernel offers
    property string panel: ""
    property string keyboard: ""
    Process {
        running: true
        command: ["sh", "-c", "for d in /sys/class/backlight/* /sys/class/leds/*kbd_backlight; do [ -e \"$d\" ] && echo \"$d\"; done"]
        stdout: SplitParser {
            onRead: path => {
                if (path.startsWith("/sys/class/backlight/"))
                    menu.panel = menu.panel || path;
                else
                    menu.keyboard = menu.keyboard || path;
            }
        }
    }
    component SysNumber: FileView {
        property string dir
        property string name
        property int number: 0
        path: dir ? dir + "/" + name : ""
        blockAllReads: true
        printErrors: false
        function read(): void { reload(); number = parseInt(text()) || 0; }
        onPathChanged: read()
    }
    SysNumber { id: now; dir: menu.panel; name: "brightness" }
    SysNumber { id: top; dir: menu.panel; name: "max_brightness" }
    SysNumber { id: keysNow; dir: menu.keyboard; name: "brightness" }
    SysNumber { id: keysTop; dir: menu.keyboard; name: "max_brightness" }

    function toPercent(raw: int): int {
        return Math.floor(Math.sqrt(Math.max(0, raw - 1) / Math.max(1, top.number - 1)) * 99 + 1.5);
    }
    function toRaw(percent: int): int {
        return 1 + Math.round((top.number - 1) * Math.pow((percent - 1) / 99, 2));
    }

    // also for the control center
    readonly property int percent: toPercent(now.number)
    function iconFor(percent: int): int {           // moon, cloud, sun
        return percent <= 33 ? 0xF0594 : percent <= 66 ? 0xF0595 : 0xF05A8;
    }
    function read(): void { now.read(); }
    function set(percent: int): void {
        now.number = toRaw(percent);
        Quickshell.execDetached(["brightnessctl", "-q", "set", String(now.number)]);
    }

    // the brightness keys may have changed it since the last time
    onOpened: {
        now.read();
        keysNow.read();
    }

    SliderRow {
        id: screen
        icon: menu.iconFor(slider.shown)
        from: 1
        value: menu.percent
        onMoved: percent => menu.set(percent)
    }

    function setKeyboard(level: int): void {
        keysNow.number = level;
        Quickshell.execDetached(["brightnessctl", "-q", "-d", keyboard.split("/").pop(), "set", String(level)]);
    }
    // a few steps (ThinkPad: off, low, high): one button each; more: a slider
    Item {
        visible: keysTop.number > 0 && keysTop.number <= 3
        width: parent.width
        height: 40
        Icon {
            code: 0xF030C
            x: 14
            width: 20
            anchors.verticalCenter: parent.verticalCenter
            color: Theme.accent
        }
        Row {
            id: steps
            anchors { left: parent.left; leftMargin: 46; right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
            spacing: 6
            Repeater {
                model: keysTop.number <= 3 ? keysTop.number + 1 : 0
                Segment {
                    required property int index
                    width: (steps.width - steps.spacing * keysTop.number) / (keysTop.number + 1)
                    text: index === 0 ? Theme.tr("common.off")
                        : keysTop.number !== 2 ? String(index)
                        : Theme.tr(index === 1 ? "brightness.low" : "brightness.high")
                    active: keysNow.number === index
                    onClicked: menu.setKeyboard(index)
                }
            }
        }
    }
    SliderRow {
        visible: keysTop.number > 3
        icon: 0xF030C
        value: keysTop.number ? keysNow.number * 100 / keysTop.number : 0
        onMoved: percent => menu.setKeyboard(Math.round(percent * keysTop.number / 100))
    }
}
