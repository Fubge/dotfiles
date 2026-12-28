// Kitchen timers (SUPER+SHIFT+T, click on the countdown below the bar).
//
// A big dial: the orange arc is the time (a full turn = one hour). Type "Pizza 12",
// "25 min Fokus", "1h 30", "2:30" or "halbe Stunde"; a bare number is minutes. Scroll
// on the dial or press Up / Down for +-1 min (Shift: 5). The six round presets start
// right away (Alt+1..6), hovering one shows its time. Running timers are cards below:
// pause / go on, +1 min, stop. With nothing typed the dial shows the next one.
//
// ~/.local/lib/popup/timer-backend.py keeps and rings the timers; TimerBadge.qml is
// the countdown below the bar.
//
// Keys: Enter starts, Escape closes.
import QtQuick
import Quickshell
import "../ui"

Popup {
    id: menu
    title: Theme.tr(started ? "timer.running_ok" : "timer.hello")
    titleSize: 21
    titleColor: started ? Theme.green : Theme.accent
    cardWidth: 500
    padding: 28
    firstFocus: entry.input

    readonly property var timers: backend.state.timers ?? []        // the next one first
    readonly property var ringing: backend.state.ringing ?? []
    readonly property var presets: backend.state.presets ?? []

    // seconds since 1970, moving only while somebody looks (here and in the badge)
    property real now: 0
    Timer {
        running: menu.timers.length > 0
        interval: 250
        repeat: true
        triggeredOnStart: true
        onTriggered: menu.now = Date.now() / 1000
    }
    onTimersChanged: now = Date.now() / 1000
    function left(t: var): real { return t.left ?? Math.max(0, t.end - now); }
    function clock(seconds: real): string {     // rounded up: 0:00 only when it rings
        const s = Math.ceil(seconds), h = Math.floor(s / 3600), m = Math.floor(s / 60) % 60;
        const two = n => String(n).padStart(2, "0");
        return h ? `${h}:${two(m)}:${two(s % 60)}` : `${m}:${two(s % 60)}`;
    }

    Backend {
        id: backend
        name: "timer"
        onMessage: data => {
            if (data.parsed && data.parsed.text === entry.text)
                menu.typed = data.parsed;
            else if (data.refused) {
                shaking.restart();
                menu.caption = Theme.tr("timer.how_long");
            } else if (data.started) {
                menu.started = true;
                entry.text = "";
                menu.caption = Theme.tr("timer.rings_at", { name: data.started.name, time: data.started.at });
                menu.retype();
                bye.start();
            }
        }
    }
    function change(id: string, how: string): void { backend.send({ do: "change", id: id, how: how }); }
    function silence(): void { backend.send({ do: "silence" }); }

    // ----------------------------------------------------------- setting
    readonly property var nothing: ({ name: "", seconds: 0, icon: "" })
    property var typed: nothing             // what the text means
    property int manual: -1                 // seconds set with the wheel / arrows, wins
    property int hovered: -1                // preset under the mouse
    property bool started: false
    property string caption: ""
    readonly property int wanted: manual >= 0 ? manual : typed.seconds

    onOpened: {
        started = false;
        caption = Theme.tr("timer.hint");
        entry.text = "";
        typed = nothing;
        manual = hovered = -1;
    }
    onVisibleChanged: if (!visible) bye.stop()
    Timer { id: bye; interval: 900; onTriggered: menu.close() }

    function nudge(minutes: int): void {
        manual = Math.max(0, Math.min(1440, Math.floor(wanted / 60) + minutes)) * 60;
    }
    function start(): void {
        if (!started)
            backend.send(manual >= 0 ? { do: "start", text: entry.text, seconds: manual } : { do: "start", text: entry.text });
    }
    function preset(index: int): void {
        if (!started && index < presets.length)
            backend.send({ do: "preset", index: index });
    }
    onKeyPressed: event => {
        if (event.key !== Qt.Key_Up && event.key !== Qt.Key_Down)
            return;
        nudge((event.key === Qt.Key_Up ? 1 : -1) * (event.modifiers & Qt.ShiftModifier ? 5 : 1));
        event.accepted = true;
    }

    // what the dial shows: a preset under the mouse, what is being set, the next timer
    readonly property bool setting: entry.text.trim() !== "" || manual >= 0
    readonly property var face: {
        const next = timers[0];
        if (hovered >= 0 && !setting && !started) {
            const p = presets[hovered];
            return { icon: p.icon, time: p.minutes * 60, text: p.name, fraction: p.minutes / 60, ink: Theme.accent, live: false };
        }
        if ((setting && !started) || !next)
            return { icon: typed.icon, time: wanted, text: typed.name, live: false, ink: Theme.accent,
                     fraction: wanted && wanted % 3600 === 0 ? 1 : wanted % 3600 / 3600 };
        const rest = left(next), paused = next.left !== undefined;
        return { icon: next.icon, time: rest, live: !paused, fraction: next.total ? rest / next.total : 0,
                 text: (next.label || Theme.tr("timer.name")) + (paused ? Theme.tr("timer.paused") : ""),
                 ink: paused ? Theme.comment : rest < 60 ? Theme.red : Theme.accent };
    }

    // ------------------------------------------------------------- view
    Label {
        width: parent.width
        horizontalAlignment: Text.AlignHCenter
        text: menu.timers.length ? Theme.tr(menu.timers.length === 1 ? "timer.running_one" : "timer.running_other", { n: menu.timers.length })
            : Theme.tr("timer.sub")
        size: 12
        color: Theme.comment
        bottomPadding: 6
    }
    Item {
        width: parent.width
        height: 222
        TimerDial {
            id: dial
            anchors.horizontalCenter: parent.horizontalCenter
            fraction: menu.face.fraction
            ink: menu.face.ink
        }
        Column {
            anchors.centerIn: dial
            Icon {
                id: glyph
                anchors.horizontalCenter: parent.horizontalCenter
                code: (menu.face.icon || "\u{F13AB}").codePointAt(0)
                size: 23
                font.family: "JetBrainsMono Nerd Font Propo"
                color: Theme.accent
                Timer { running: menu.visible && menu.face.live; interval: 1200; repeat: true; onTriggered: glyph.wiggle() }
            }
            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                text: menu.clock(menu.face.time)
                size: menu.face.time >= 3600 ? 32 : 40
                font.weight: Font.ExtraBold
            }
            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(implicitWidth, 130)
                elide: Text.ElideRight
                text: menu.face.text
                visible: text
                size: 13
                color: Theme.fgMuted
            }
        }
        MouseArea {
            anchors.fill: dial
            property real turned: 0         // touchpads scroll in many small bits
            onWheel: event => {
                turned += event.angleDelta.y || event.angleDelta.x;     // Shift turns it sideways
                const notches = Math.trunc(turned / 120);
                turned -= notches * 120;
                if (notches)
                    menu.nudge(notches * (event.modifiers & Qt.ShiftModifier ? 5 : 1));
            }
        }
    }
    Field {
        id: entry
        width: parent.width
        height: 44
        placeholder: Theme.tr("timer.example")
        border { width: 1; color: shaking.running ? Theme.red : input.activeFocus ? Theme.alpha(Theme.accent, 0.6) : "transparent" }
        onTextChanged: {
            menu.manual = -1;
            if (text.trim())
                backend.send({ do: "parse", text: text });
            else
                menu.typed = menu.nothing;
        }
        onAccepted: menu.start()
        onAltPressed: event => {
            const button = buttons.itemAt(event.key - Qt.Key_1);
            if (button) {
                button.pick();
                event.accepted = true;
            }
        }
        Shake { id: shaking; target: entry }
    }

    Row {
        readonly property bool ownEntrance: true
        anchors.horizontalCenter: parent.horizontalCenter
        topPadding: 16
        spacing: 12
        Repeater {
            id: buttons
            model: menu.presets
            Item {
                id: preset
                required property var modelData
                required property int index
                readonly property color ink: Theme[modelData.color]
                readonly property bool hot: mouse.containsMouse
                width: 52
                height: 84
                function pick(): void { hop.restart(); menu.preset(index); }
                Rectangle {
                    anchors.centerIn: circle
                    width: circle.width + 8
                    height: width
                    radius: width / 2
                    color: Theme.alpha(preset.ink, 0.16)
                    visible: preset.hot
                }
                Rectangle {
                    id: circle
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 26 - height / 2
                    width: preset.hot ? 55 : 50
                    height: width
                    radius: width / 2
                    color: preset.hot ? preset.ink : Theme.alpha(Theme.steel, 0.3)
                    Behavior on color { ColorAnimation { duration: 160 } }
                    Behavior on width { NumberAnimation { duration: 200; easing.type: Easing.OutBack } }
                    Icon {
                        id: picture
                        anchors.centerIn: parent
                        code: preset.modelData.icon.codePointAt(0)
                        size: 23
                        font.family: "JetBrainsMono Nerd Font Propo"
                        color: preset.hot ? Theme.bg : preset.ink
                    }
                }
                Label {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 54
                    text: preset.modelData.name
                    size: 12
                    color: preset.hot ? preset.ink : Theme.fgMuted
                }
                Label {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 70
                    text: Theme.tr("timer.min", { n: preset.modelData.minutes })
                    size: 10
                    color: Theme.comment
                }
                MouseArea {
                    id: mouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onContainsMouseChanged: {
                        if (containsMouse) {
                            menu.hovered = preset.index;
                            picture.wiggle();
                        } else if (menu.hovered === preset.index)
                            menu.hovered = -1;
                    }
                    onClicked: preset.pick()
                }
                PopIn { id: pop; target: preset; delay: preset.index * 45 }
                Connections { target: menu; function onOpened(): void { pop.begin(); } }
                SequentialAnimation {
                    id: hop
                    NumberAnimation { target: preset; property: "y"; to: 8; duration: 150; easing.type: Easing.OutQuad }
                    NumberAnimation { target: preset; property: "y"; to: 16; duration: 250; easing.type: Easing.OutBounce }
                }
            }
        }
    }

    // ---------------------------------------------------- running timers
    Item { width: 1; height: 8; visible: menu.timers.length > 0 || menu.ringing.length > 0 }
    Pressable {
        visible: menu.ringing.length > 0
        width: parent.width
        height: 38
        radius: 12
        color: Theme.alpha(Theme.accent, hot ? 0.3 : 0.18)
        border { width: 1; color: Theme.alpha(Theme.accent, 0.6) }
        onClicked: menu.silence()
        Label {
            anchors.centerIn: parent
            width: Math.min(implicitWidth, parent.width - 24)
            elide: Text.ElideRight
            text: Theme.tr("timer.ringing", { icon: Theme.glyph(0xF009E), names: menu.ringing.map(r => r.label || Theme.tr("timer.name")).join(", ") })
            size: 13
            font.bold: true
            color: Theme.accent
        }
    }
    component CardButton: Pressable {
        property int icon
        property color hotInk: Theme.accent
        width: 30
        height: 30
        radius: 15
        activeFocusOnTab: false
        color: Theme.alpha(Theme.steel, hot ? 0.35 : 0)
        Icon { anchors.centerIn: parent; code: parent.icon; font.family: "JetBrainsMono Nerd Font Propo"; color: parent.hot ? parent.hotInk : Theme.fgMuted }
    }
    Repeater {
        model: ScriptModel { values: menu.timers.map(t => t.id) }
        Item {
            id: card
            required property string modelData
            readonly property var t: menu.timers.find(t => t.id === modelData) ?? {}
            readonly property bool paused: t.left !== undefined
            readonly property real rest: t.id ? menu.left(t) : 0
            readonly property color ink: paused ? Theme.comment : Theme.accent
            width: parent?.width ?? 0
            height: 50
            Rectangle {
                y: 2
                width: parent.width
                height: 46
                radius: 12
                color: Theme.alpha(Theme.bgAlt, 0.9)
                Rectangle { width: 3; height: parent.height; radius: 1.5; color: card.ink }
                Icon {
                    x: 14
                    width: 20
                    anchors.verticalCenter: parent.verticalCenter
                    code: (card.t.icon || "\u{F13AB}").codePointAt(0)
                    size: 19
                    font.family: "JetBrainsMono Nerd Font Propo"
                    color: card.ink
                }
                Item {
                    anchors { left: parent.left; leftMargin: 42; right: buttons.left; rightMargin: 10; top: parent.top; bottom: parent.bottom }
                    Label {
                        y: 9
                        anchors { left: parent.left; right: time.left; rightMargin: 8 }
                        text: card.t.label || Theme.tr("timer.name")
                        size: 13
                        font.bold: true
                        elide: Text.ElideRight
                    }
                    Label { id: time; y: 9; anchors.right: parent.right; text: menu.clock(card.rest); size: 13; font.bold: true; color: card.ink }
                    Bar { y: 32; width: parent.width; fraction: card.t.total ? card.rest / card.t.total : 0; ink: card.ink }
                }
                Row {
                    id: buttons
                    anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                    spacing: 10
                    CardButton { icon: card.paused ? 0xF040A : 0xF03E4; onClicked: menu.change(card.modelData, "pause") }
                    CardButton { icon: 0xF0415; onClicked: menu.change(card.modelData, "plus") }
                    CardButton { icon: 0xF0156; hotInk: Theme.red; onClicked: menu.change(card.modelData, "stop") }
                }
            }
        }
    }
    Label {
        width: parent.width
        topPadding: 12
        horizontalAlignment: Text.AlignHCenter
        text: menu.caption
        size: 13
        color: Theme.comment
    }
}
