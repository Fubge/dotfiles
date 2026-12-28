// Power menu (profile or battery icon in the bar, SUPER+P): battery, power
// profile, "keep running with the lid closed", and the way to the session menu.
//
// Battery and profile come live from UPower and power-profiles-daemon. The
// charger udev rule switches the profile again on the next plug / unplug
// (power-profile-auto). The lid row sets charger and battery at once; the
// system menu sets them apart (~/.local/bin/idle-config).
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import "../ui"

Popup {
    id: menu
    title: Theme.tr("power.title")

    readonly property string bin: Quickshell.env("HOME") + "/.local/bin/"

    // ------------------------------------------------------------- battery
    readonly property UPowerDevice battery: UPower.displayDevice
    readonly property bool hasBattery: battery?.ready && battery.isPresent && battery.type === UPowerDeviceType.Battery
    readonly property int percent: Math.round((battery?.percentage ?? 0) * 100)
    readonly property bool charging: battery?.state === UPowerDeviceState.Charging
    readonly property bool draining: battery?.state === UPowerDeviceState.Discharging
    readonly property real watts: Math.abs(battery?.changeRate ?? 0)



    readonly property var levels: [0xF007A, 0xF007B, 0xF007C, 0xF007D, 0xF007E, 0xF007F, 0xF0080, 0xF0081, 0xF0082, 0xF0079]
    readonly property var chargingLevels: [0xF089C, 0xF0086, 0xF0087, 0xF0088, 0xF089D, 0xF0089, 0xF089E, 0xF008A, 0xF008B, 0xF0085]
    readonly property color tint: charging ? Theme.green
        : draining && percent <= 10 ? Theme.red
        : draining && percent <= 25 ? Theme.yellow : Theme.accent

    function duration(seconds: real): string {
        const minutes = Math.round(seconds / 60), h = Math.floor(minutes / 60);
        return h ? `${h} h ${minutes % 60} min` : `${minutes} min`;
    }
    readonly property string stateText: {
        if (charging)
            return Theme.tr("power.charging") + (battery.timeToFull > 0 ? Theme.tr("power.full_in", { time: duration(battery.timeToFull) }) : "");
        if (draining)
            return Theme.tr("power.on_battery") + (battery.timeToEmpty > 0 ? Theme.tr("power.left", { time: duration(battery.timeToEmpty) }) : "");
        return Theme.tr(limit < 100 && percent >= limit - 5 && battery?.state !== UPowerDeviceState.FullyCharged ? "power.held" : "power.full");
    }

    // health and charge limit straight from sysfs: UPower's display device has neither
    readonly property string sysfs: {
        const laptop = UPower.devices.values.find(d => d.isLaptopBattery);
        return laptop ? "/sys/class/power_supply/" + laptop.nativePath + "/" : "";
    }
    property int health: 0
    property int limit: 100
    function readBattery(): void {
        for (const file of [full, design, end])
            file.reload();
        const now = parseInt(full.text()), then = parseInt(design.text());
        health = now && then ? Math.min(100, Math.round(now * 100 / then)) : 0;
        limit = parseInt(end.text()) || 100;
    }
    component SysFile: FileView {
        blockAllReads: true
        printErrors: false
    }
    SysFile { id: full; path: menu.sysfs ? menu.sysfs + "energy_full" : "" }
    SysFile { id: design; path: menu.sysfs ? menu.sysfs + "energy_full_design" : "" }
    SysFile { id: end; path: menu.sysfs ? menu.sysfs + "charge_control_end_threshold" : "" }

    // ----------------------------------------------------------------- lid
    // on when the power source in use keeps running (the system menu may set them apart)
    property bool lidOn: false
    FileView {
        id: settings
        path: Quickshell.env("HOME") + "/.local/state/slate/settings.json"
        blockAllReads: true
        printErrors: false
    }
    function readLid(): void {
        settings.reload();
        let idle = {};
        try { idle = JSON.parse(settings.text()).idle ?? {}; } catch (e) {}
        lidOn = idle[UPower.onBattery ? "battery" : "ac"]?.lid === "on";
    }

    onOpened: {
        readBattery();
        readLid();
    }

    // ---------------------------------------------------------------- view
    Item {
        visible: menu.hasBattery
        width: parent.width
        height: 72

        Icon {
            id: level
            code: menu.charging ? menu.chargingLevels[Math.min(9, Math.floor(menu.percent / 10))]
                : menu.draining ? menu.levels[Math.min(9, Math.floor(menu.percent / 10))] : 0xF06A5
            x: 14; y: 4
            width: 22
            size: 21
            color: menu.tint
        }
        Label {
            id: percent
            anchors { left: level.right; leftMargin: 12; baseline: level.baseline }
            text: menu.percent + "%"
            size: 21
            font.bold: true
            color: menu.draining && menu.percent <= 10 ? Theme.red : Theme.fg
        }
        Label {
            anchors { left: percent.right; leftMargin: 12; right: parent.right; rightMargin: 14; baseline: percent.baseline }
            text: menu.stateText
            size: 12
            color: Theme.comment
            elide: Text.ElideRight
        }
        Rectangle {
            id: bar
            x: 14; y: 40
            width: parent.width - 28
            height: 4
            radius: 2
            color: Theme.alpha(Theme.steel, 0.45)
            Rectangle {
                height: parent.height
                radius: 2
                color: menu.tint
                // fills up every time the menu opens
                width: menu.visible ? parent.width * menu.percent / 100 : 0
                Behavior on width { NumberAnimation { duration: 450; easing.type: Easing.OutCubic } }
            }
        }
        Label {
            anchors { left: bar.left; top: bar.bottom; topMargin: 7 }
            size: 12
            color: Theme.comment
            text: [menu.watts >= 0.5 ? menu.watts.toFixed(1) + " W" : "",
                   menu.health ? Theme.tr("power.health", { pct: menu.health }) : "",
                   menu.limit < 100 ? Theme.tr("power.limit", { pct: menu.limit }) : ""].filter(s => s).join("  ·  ")
        }
    }

    Label {
        x: 14
        height: 26
        text: Theme.tr("power.profile")
        size: 13
        color: Theme.comment
    }
    Row {
        id: profiles
        width: parent.width
        height: 62
        spacing: 6
        // left to right: most saving to fastest
        readonly property var all: [
            { profile: PowerProfile.PowerSaver, icon: 0xF032A, text: Theme.tr("power.saver") },
            { profile: PowerProfile.Balanced, icon: 0xF05D1, text: Theme.tr("power.balanced") },
            { profile: PowerProfile.Performance, icon: 0xF04C5, text: Theme.tr("power.performance") },
        ]
        readonly property var offered: all.filter(p => p.profile !== PowerProfile.Performance || PowerProfiles.hasPerformanceProfile)
        Repeater {
            model: profiles.offered
            Segment {
                required property var modelData
                width: (profiles.width - profiles.spacing * (profiles.offered.length - 1)) / profiles.offered.length
                icon: modelData.icon
                text: modelData.text
                active: PowerProfiles.profile === modelData.profile
                onClicked: PowerProfiles.profile = modelData.profile
            }
        }
    }

    Line {}
    MenuRow {
        icon: 0xF0502
        text: Theme.tr("power.lid_on")
        Switch { on: menu.lidOn }
        onClicked: {
            menu.lidOn = !menu.lidOn;
            Quickshell.execDetached([menu.bin + "idle-config", "lid", menu.lidOn ? "on" : "suspend"]);
        }
    }
    MenuRow {
        icon: 0xF0425
        text: Theme.tr("power.session")
        onClicked: {
            menu.close();
            Quickshell.execDetached([menu.bin + "popup-cmd", "session-popup", "show", "--center"]);
        }
    }
}
