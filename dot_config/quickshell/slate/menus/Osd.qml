// The pill for volume, microphone, screen and keyboard brightness, near the bottom of
// the focused screen (above fullscreen games). ~/.local/bin/osd writes what the key
// wants; it is done here, because the menus know the levels: the pill shows the new one
// at once and wpctl / brightnessctl follow. The keyboard light is changed by the
// firmware, kbdlight-backend.py reports it.
//
// It slides up, the fill glides, the icon bumps when it changes and shakes when muted;
// it goes 1.5 s after the last change. The mouse keeps it, a click opens the full menu,
// the wheel changes the value.
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import "../ui"

PanelWindow {
    id: win
    required property SoundMenu sound
    required property BrightnessMenu light
    signal clicked(string menu)

    property string kind: ""
    property int code: 0
    property string name: ""
    property string value: ""
    property real fraction: 0
    property int steps: 0                   // > 0: that many segments instead of the bar
    property bool muted: false
    property bool up: false                 // on the screen or on its way

    // ------------------------------------------------------------- keys
    // Our own last values: pactl reports a change only a moment later, and a held key
    // must not count from the old one
    property var own: ({})                  // volume / mic -> {volume, mute, at}
    function level(what: string): var {
        const mine = own[what];
        return mine && Date.now() - mine.at < 1000 ? mine : what === "mic" ? sound.mic : sound.output;
    }
    function run(what: string, how: string): void {
        if (what === "brightness") {
            light.read();
            const now = light.percent;
            light.set(Math.max(1, Math.min(100, how === "up" ? Math.floor(now / 5) * 5 + 5 : Math.ceil(now / 5) * 5 - 5)));
            return show(what, light.iconFor(light.percent), Theme.tr("brightness.title"), light.percent + "%", light.percent / 100, false, 0);
        }
        if (what !== "volume" && what !== "mic")
            return;
        const before = level(what);
        if (!before)                        // no sound card (yet)
            return;
        let volume = before.volume, mute = before.mute;
        if (how === "mute")
            mute = !mute;
        else {
            if (how === "up" && volume >= 100)
                limit();
            volume = how === "up" ? Math.max(volume, Math.min(100, volume + 5)) : Math.max(0, volume - 5);
            mute = false;
        }
        own = Object.assign({}, own, { [what]: { volume: volume, mute: mute, at: Date.now() } });
        const node = what === "mic" ? "@DEFAULT_AUDIO_SOURCE@" : "@DEFAULT_AUDIO_SINK@";
        writer.next = [`${how === "mute" ? "" : `wpctl set-volume ${node} ${volume}%; `}wpctl set-mute ${node} ${mute ? 1 : 0}`];
        writer.go();
        if (what === "mic")
            return show(what, mute ? 0xF036D : 0xF036C, Theme.tr("osd.mic"), mute ? Theme.tr("osd.muted") : volume + "%", volume / 100, mute, 0);
        const output = sound.outputs.find(o => o.active);
        show(what, mute || volume === 0 ? 0xF075F : output?.icon === 0xF02CB ? 0xF02CB : volume < 34 ? 0xF057F : volume < 67 ? 0xF0580 : 0xF057E,
             output?.label ?? Theme.tr("sound.output"), mute ? Theme.tr("osd.muted") : volume + "%", volume / 100, mute, 0);
    }
    // one at a time, only the newest: a held key does not queue up wpctl calls
    Process {
        id: writer
        property var next: []
        function go(): void {
            if (running || !next.length)
                return;
            command = ["sh", "-c", next[0]];
            next = [];
            running = true;
        }
        onExited: Qt.callLater(go)
    }
    // Up at 100 %: a soft low note, it goes no further (a held key would rattle)
    property real limitAt: 0
    function limit(): void {
        if (Date.now() - limitAt < 250)
            return;
        limitAt = Date.now();
        Quickshell.execDetached(["pw-play", "--media-role", "event", "--latency", "15ms",
                                 Quickshell.env("HOME") + "/.local/share/sounds/slate/limit.oga"]);
    }
    Backend {
        name: "kbdlight"
        onMessage: data => win.keyboard(data.level, data.top)
    }
    function keyboard(level: int, top: int): void {
        const text = level === 0 ? Theme.tr("common.off") : top === 2 ? Theme.tr(level === 1 ? "brightness.low" : "brightness.high") : level + "/" + top;
        show("keyboard", level ? 0xF030C : 0xF030F, Theme.tr("osd.keyboard"), text, top ? level / top : 0, level === 0, top);
    }

    // ------------------------------------------------------------- the pill
    function show(kind: string, code: int, name: string, value: string, fraction: real, muted: bool, steps: int): void {
        const fresh = !up, other = kind !== win.kind;
        if (fresh) {
            const monitor = Hyprland.focusedMonitor?.name;
            screen = Quickshell.screens.find(s => s.name === monitor) ?? Quickshell.screens[0];
        } else if (other || code !== win.code || muted !== win.muted)
            (muted ? shake : bump).restart();
        glide.enabled = false;
        if (fresh)
            win.fraction = 0;               // the fill runs up to the value
        glide.enabled = true;
        win.kind = kind;
        win.code = code;
        win.name = name;
        win.value = value;
        win.muted = muted;
        win.steps = steps;
        win.fraction = Math.min(1, fraction);
        visible = true;
        up = true;
        hold.restart();
    }
    function hide(): void { up = false; }
    Timer { id: hold; interval: 1500; onTriggered: if (!mouse.containsMouse) win.hide() }

    Behavior on fraction { id: glide; NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
    property real slide: up ? 1 : 0
    Behavior on slide { NumberAnimation { duration: 220; easing.type: win.up ? Easing.OutBack : Easing.InCubic; easing.overshoot: 1 } }
    onSlideChanged: if (slide === 0 && !up) visible = false

    visible: false
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "osd"          // blur: hypr/rules.lua
    WlrLayershell.layer: WlrLayer.Overlay
    anchors.bottom: true
    margins.bottom: 72
    implicitWidth: 348
    implicitHeight: 72

    Rectangle {
        id: pill
        width: parent.width
        height: 62
        y: 5 + (1 - win.slide) * 70
        radius: height / 2
        color: mouse.containsMouse ? Theme.mix(Theme.bg, Theme.steel, 0.25) : Theme.alpha(Theme.bg, 0.92)
        border { width: 1; color: Theme.alpha(Theme.steel, 0.35) }
        Behavior on color { ColorAnimation { duration: 150 } }

        Rectangle {
            id: chip
            x: 11
            anchors.verticalCenter: parent.verticalCenter
            width: 40
            height: 40
            radius: 20
            color: win.muted ? Theme.red : Theme.accent
            Behavior on color { ColorAnimation { duration: 200 } }
            Icon { id: glyph; anchors.centerIn: parent; code: win.code; size: 20; font.family: Theme.fontIcon; color: Theme.bg }
            SequentialAnimation {
                id: bump
                ParallelAnimation {
                    NumberAnimation { target: chip; property: "scale"; to: 1.18; duration: 110 }
                    NumberAnimation { target: glyph; property: "rotation"; to: -8; duration: 110 }
                }
                ParallelAnimation {
                    NumberAnimation { target: chip; property: "scale"; to: 1; duration: 180; easing.type: Easing.OutBack }
                    NumberAnimation { target: glyph; property: "rotation"; to: 0; duration: 180 }
                }
            }
            SequentialAnimation {
                id: shake
                NumberAnimation { target: glyph; property: "rotation"; to: -14; duration: 80 }
                NumberAnimation { target: glyph; property: "rotation"; to: 10; duration: 80 }
                NumberAnimation { target: glyph; property: "rotation"; to: -5; duration: 80 }
                NumberAnimation { target: glyph; property: "rotation"; to: 0; duration: 80 }
            }
        }
        Label {
            x: 64
            y: 13
            width: 250 - number.width
            text: win.name
            size: 13
            color: Theme.fgMuted
            elide: Text.ElideRight
        }
        Label { id: number; anchors { right: parent.right; rightMargin: 22 } y: 12; text: win.value; size: 14; font.weight: Font.ExtraBold; color: win.muted ? Theme.comment : Theme.accent }
        Rectangle {
            visible: !win.steps
            x: 64
            y: 41
            width: parent.width - 86
            height: 6
            radius: 3
            color: Theme.alpha(Theme.steel, 0.35)
            Rectangle { width: win.fraction > 0 ? Math.max(6, parent.width * win.fraction) : 0; height: 6; radius: 3; color: win.muted ? Theme.comment : Theme.accent }
        }
        Row {
            id: segments
            visible: win.steps > 0
            x: 64
            y: 41
            width: parent.width - 86
            spacing: 5
            Repeater {
                model: win.steps
                Rectangle {
                    required property int index
                    width: (segments.width - 5 * (win.steps - 1)) / win.steps
                    height: 6
                    radius: 3
                    color: (index + 0.5) / win.steps < win.fraction ? Theme.accent : Theme.alpha(Theme.steel, 0.35)
                    Behavior on color { ColorAnimation { duration: 200 } }
                }
            }
        }
        MouseArea {
            id: mouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onContainsMouseChanged: if (!containsMouse) hold.restart()
            onClicked: { win.hide(); win.clicked(win.kind === "volume" || win.kind === "mic" ? "sound-popup" : "brightness-popup"); }
            onWheel: event => { if (event.angleDelta.y && (win.kind === "volume" || win.kind === "brightness")) win.run(win.kind, event.angleDelta.y > 0 ? "up" : "down"); }
        }
    }
}
