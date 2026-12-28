// Sound (click on the speaker in the bar, SUPER+A): volume, microphone, output,
// input, and one slider per app that plays something.
//
// Everything comes from pactl; `pactl subscribe` runs in the background, so the menu
// is current before it opens. Click an icon to mute that slider (M: the output),
// click an output to switch to it (a headset brings its own microphone along).
import QtQuick
import Quickshell
import Quickshell.Io
import "../ui"

Popup {
    id: menu
    title: Theme.tr("sound.title")
    cardWidth: 380
    firstFocus: master.slider

    // ------------------------------------------------------------- data
    property var output: null               // {name, volume, mute} of the default sink
    property var mic: null
    property var outputs: []
    property var inputs: []
    property var apps: ({})                 // sink input index -> app

    Process {
        id: follow
        running: true
        command: ["pactl", "subscribe"]
        stdout: SplitParser { onRead: line => { if (/on (sink|source|sink-input|server) #/.test(line)) soon.start(); } }
        onRunningChanged: if (!running) retry.start()       // PipeWire restarted
    }
    Timer { id: retry; interval: 2000; onTriggered: { follow.running = true; soon.start(); } }
    Timer { id: soon; interval: 80; onTriggered: if (fetch.running) start(); else fetch.running = true; }
    Process {
        id: fetch
        running: true
        command: ["sh", "-c", "for what in info 'list sinks' 'list sources' 'list sink-inputs'; do pactl -f json $what; printf '\\036'; done"]
        stdout: StdioCollector {
            onStreamFinished: {
                const read = (text, none) => { try { return JSON.parse(text); } catch (e) { return none; } };
                const parts = text.split("\x1e");
                menu.show(read(parts[0], {}), read(parts[1], []), read(parts[2], []), read(parts[3], []));
            }
        }
    }

    function percent(node: var): int {
        const all = Object.values(node.volume ?? {}).map(c => parseInt(c.value_percent));
        return all.length ? Math.round(all.reduce((a, b) => a + b) / all.length) : 0;
    }
    function show(server: var, sinks: var, allSources: var, playing: var): void {
        const sources = allSources.filter(s => s.properties["device.class"] !== "monitor");
        const level = node => node ? { name: node.name, volume: percent(node), mute: node.mute } : null;
        const ports = node => (node.ports ?? []).map(p => p.availability);
        // USB headsets and DACs: the profile only says "Analog Stereo"
        const isUsb = node => node.properties["device.bus"] === "usb";
        const label = node => (isUsb(node) ? node.properties["device.product.name"] : "")
            || node.properties["device.profile.description"] || node.description;

        output = level(sinks.find(s => s.name === server.default_sink_name));
        mic = level(sources.find(s => s.name === server.default_source_name));

        outputs = sinks.filter(s => s.name === server.default_sink_name || !ports(s).includes("not available")).map(s => {
            const name = label(s), card = s.properties["device.name"];
            return {
                name: s.name, label: name, active: s.name === server.default_sink_name,
                icon: isUsb(s) || s.name.startsWith("bluez") || name.includes("Headphone") ? 0xF02CB
                    : name.includes("HDMI") || name.includes("DisplayPort") ? 0xF0379 : 0xF04C3,
                mic: card ? sources.find(m => m.properties["device.name"] === card)?.name ?? "" : "",
            };
        });
        const sinkCards = sinks.map(s => s.properties["device.name"]).filter(c => c);
        inputs = sources.filter(m => m.name === server.default_source_name || !ports(m).length
                                || ports(m).some(p => p !== "not available")).map(m => {
            // a microphone whose device also plays sound is a headset; webcams say so
            const bt = m.name.startsWith("bluez"), usb = isUsb(m);
            const name = usb || bt ? label(m) : Theme.tr("sound.builtin_mic");
            return {
                name: m.name, label: name, active: m.name === server.default_source_name,
                icon: bt || (usb && sinkCards.includes(m.properties["device.name"])) ? 0xF02CE
                    : m.properties["device.form_factor"] === "webcam" || name.toLowerCase().includes("webcam") ? 0xF05A0 : 0xF036C,
            };
        });
        const found = {};
        for (const input of playing) {
            const p = input.properties;
            if (p["media.role"] === "event")            // notification sounds
                continue;
            const program = p["application.process.binary"] ?? "";
            // Discord's voice module calls itself after its audio library
            const name = p["application.name"] === "WEBRTC VoiceEngine" ? program : p["application.name"];
            const icons = [p["application.icon_name"], program, program.toLowerCase(), (name ?? "").toLowerCase()];
            found[input.index] = {
                index: input.index, label: name || p["media.name"] || "App",
                image: icons.filter(i => i).map(i => Quickshell.iconPath(i, true)).find(path => path) ?? "",
                volume: percent(input), mute: input.mute,
            };
        }
        apps = found;
    }

    // also for the control center
    readonly property int level: output?.volume ?? 0
    readonly property int icon: output?.mute ? 0xF075F : level <= 33 ? 0xF057F : level <= 66 ? 0xF0580 : 0xF057E
    function toggleMute(): void { pactl("set-sink-mute", "@DEFAULT_SINK@", "toggle"); }
    function setLevel(value: int): void {
        pactl("set-sink-volume", "@DEFAULT_SINK@", value + "%");
        tick();
    }

    // ---------------------------------------------------------- actions
    function pactl(...args) { Quickshell.execDetached(["pactl", ...args.map(String)]); }

    // Hear how loud it is: one soft tick once the slider rests, none while dragging.
    // The speakers need ~300 ms to wake up, so that starts with the first change
    function tick(): void {
        if (!rest.running)
            Quickshell.execDetached([Quickshell.env("HOME") + "/.local/bin/osd", "wake"]);
        rest.restart();
    }
    Timer {
        id: rest
        interval: 80
        onTriggered: Quickshell.execDetached(["pw-play", "--media-role", "event", "--latency", "15ms",
                                              Quickshell.env("HOME") + "/.local/share/sounds/slate/tick.oga"])
    }
    onKeyPressed: event => {
        if (event.key !== Qt.Key_M)
            return;
        toggleMute();
        event.accepted = true;
    }

    // ------------------------------------------------------------- view
    SliderRow {
        id: master
        icon: menu.icon
        value: menu.level
        muted: menu.output?.mute ?? false
        clickable: true
        onIconClicked: menu.toggleMute()
        onMoved: value => menu.setLevel(value)
    }
    SliderRow {
        visible: menu.mic
        icon: muted ? 0xF036D : 0xF036C
        value: menu.mic?.volume ?? 0
        muted: menu.mic?.mute ?? false
        clickable: true
        onIconClicked: menu.pactl("set-source-mute", "@DEFAULT_SOURCE@", "toggle")
        onMoved: value => menu.pactl("set-source-volume", "@DEFAULT_SOURCE@", value + "%")
    }

    Section { visible: menu.outputs.length > 1; text: Theme.tr("sound.output") }
    Repeater {
        model: menu.outputs.length > 1 ? menu.outputs : []
        MenuRow {
            required property var modelData
            icon: modelData.icon
            text: modelData.label
            active: modelData.active
            onClicked: {
                menu.pactl("set-default-sink", modelData.name);
                if (modelData.mic)
                    menu.pactl("set-default-source", modelData.mic);
            }
        }
    }
    Section { visible: menu.inputs.length > 1; text: Theme.tr("sound.input") }
    Repeater {
        model: menu.inputs.length > 1 ? menu.inputs : []
        MenuRow {
            required property var modelData
            icon: modelData.icon
            text: modelData.label
            active: modelData.active
            onClicked: menu.pactl("set-default-source", modelData.name)
        }
    }

    Section { visible: Object.keys(menu.apps).length > 0; text: Theme.tr("sound.apps") }
    Repeater {
        // by index, so a slider survives every update while it is dragged
        model: ScriptModel { values: Object.keys(menu.apps) }
        Column {
            id: app
            required property string modelData
            readonly property var info: menu.apps[modelData] ?? {}
            width: parent.width
            Label {
                x: 14
                width: parent.width - 28
                height: 20
                text: app.info.label ?? ""
                size: 13
                color: Theme.fgMuted
                elide: Text.ElideRight
            }
            SliderRow {
                height: 28
                icon: muted ? 0xF075F : 0xF075A
                image: app.info.image ?? ""
                value: app.info.volume ?? 0
                muted: app.info.mute ?? false
                clickable: true
                onIconClicked: menu.pactl("set-sink-input-mute", app.modelData, "toggle")
                onMoved: value => menu.pactl("set-sink-input-volume", app.modelData, value + "%")
            }
        }
    }

    Line {}
    MenuRow {
        icon: 0xF062E
        text: Theme.tr("sound.open_mixer")
        onClicked: {
            menu.close();
            Quickshell.execDetached([Quickshell.env("HOME") + "/.local/bin/popup", "org.pulseaudio.pavucontrol", "pavucontrol"]);
        }
    }
}
