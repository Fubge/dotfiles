// New task for Claude (SUPER+T), in the middle of the screen: it lands in the
// Obsidian task list, which `/todo` in Claude Code works through
// (~/.local/lib/popup/add-task.py writes it).
//
// Three round tag buttons (bug, verbesserung, idee) pop in, the chosen one wiggles
// in its own color. An empty task shakes its head; a saved one says so in green and
// the menu closes.
//
// Keys: Enter saves, Alt+B / Alt+V / Alt+I pick the tag, Tab moves between the
// fields, Escape closes (what you typed stays until it is saved).
import QtQuick
import Quickshell
import Quickshell.Io
import "../ui"

Popup {
    id: menu
    title: Theme.tr(saved ? "task.saved" : "task.hello")
    titleSize: 21
    titleColor: saved ? Theme.green : Theme.accent
    cardWidth: 520
    padding: 28
    firstFocus: what.input

    readonly property var tags: [
        { name: "bug", letter: "B", icon: 0xF00E4, color: Theme.red, text: "task.bug" },
        { name: "verbesserung", letter: "V", icon: 0xF0068, color: Theme.blue, text: "task.better" },
        { name: "idee", letter: "I", icon: 0xF0335, color: Theme.yellow, text: "task.idea" },
    ]
    readonly property int usual: 1          // chosen again after every saved task
    property int chosen: usual
    property bool saved: false
    property string problem: ""

    function tagKey(event: var): void {
        const index = tags.findIndex(t => t.letter.charCodeAt(0) === event.key);
        if (index >= 0) {
            chosen = index;
            event.accepted = true;
        }
    }

    onOpened: { saved = false; problem = ""; }
    onVisibleChanged: if (!visible) bye.stop()

    function save(): void {
        if (saved || writer.running)
            return;
        if (!what.text.trim()) {
            shaking.restart();
            what.focusInput();
            return;
        }
        problem = "";
        writer.command = ["python3", Quickshell.env("HOME") + "/.local/lib/popup/add-task.py",
                          tags[chosen].name, what.text, details.text];
        writer.running = true;
    }
    Process {
        id: writer
        stderr: StdioCollector { id: complaint }
        onExited: code => {
            if (code !== 0) {
                menu.problem = Theme.tr("task.save_failed", { err: complaint.text.trim().split("\n").pop() });
                return;
            }
            what.text = details.text = "";
            menu.saved = true;
            menu.retype();
            circles.itemAt(menu.chosen).hop();
            bye.start();
        }
    }
    Timer { id: bye; interval: 900; onTriggered: { menu.close(); menu.chosen = menu.usual; } }

    Label {
        width: parent.width
        horizontalAlignment: Text.AlignHCenter
        text: Theme.tr("task.lands_in")
        size: 12
        color: Theme.comment
        bottomPadding: 14
    }
    Field {
        id: what
        width: parent.width
        height: 44
        placeholder: Theme.tr("task.what")
        border { width: 1; color: shaking.running ? Theme.red : input.activeFocus ? Theme.alpha(Theme.accent, 0.6) : "transparent" }
        onAccepted: menu.save()
        onAltPressed: event => menu.tagKey(event)
        Shake { id: shaking; target: what }
    }
    Item { width: 1; height: 4 }
    Field {
        id: details
        width: parent.width
        height: 32
        size: 13
        placeholder: Theme.tr("task.details")
        border { width: 1; color: input.activeFocus ? Theme.alpha(Theme.accent, 0.6) : "transparent" }
        onAccepted: menu.save()
        onAltPressed: event => menu.tagKey(event)
    }

    Row {
        readonly property bool ownEntrance: true
        anchors.horizontalCenter: parent.horizontalCenter
        topPadding: 16
        spacing: 26
        Repeater {
            id: circles
            model: menu.tags
            Item {
                id: button
                required property var modelData
                required property int index
                readonly property bool chosen: menu.chosen === index
                function hop(): void { hopping.restart(); }
                width: Math.max(64, name.implicitWidth)
                height: 102
                onChosenChanged: if (chosen) glyph.wiggle()

                Repeater {                  // soft glow
                    model: [14, 7]
                    Rectangle {
                        required property int modelData
                        anchors.centerIn: circle
                        width: circle.width + modelData
                        height: width
                        radius: width / 2
                        color: Theme.alpha(button.modelData.color, 0.13)
                        visible: button.chosen
                    }
                }
                Rectangle {
                    id: circle
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 32 - height / 2
                    width: button.chosen ? 64 : 58
                    height: width
                    radius: width / 2
                    color: button.chosen ? button.modelData.color
                        : mouse.containsMouse ? Theme.alpha(button.modelData.color, 0.2) : Theme.alpha(Theme.steel, 0.3)
                    Behavior on color { ColorAnimation { duration: 160 } }
                    Behavior on width { NumberAnimation { duration: 200; easing.type: Easing.OutBack } }
                    Icon {
                        id: glyph
                        anchors.centerIn: parent
                        code: button.modelData.icon
                        size: 25
                        font.family: "JetBrainsMono Nerd Font Propo"
                        color: button.chosen ? Theme.bg : button.modelData.color
                    }
                }
                Label {
                    id: name
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 66
                    text: "#" + button.modelData.name
                    size: 13
                    color: button.chosen ? button.modelData.color : Theme.fgMuted
                }
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 87
                    spacing: 3
                    opacity: 0.7
                    Keycap { text: "alt"; height: 15 }
                    Keycap { text: button.modelData.letter; height: 15 }
                }
                MouseArea {
                    id: mouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { menu.chosen = button.index; what.focusInput(); }
                }

                PopIn {
                    id: pop
                    target: button
                    delay: button.index * 60
                    onFinished: if (button.chosen) glyph.wiggle()
                }
                Connections { target: menu; function onOpened(): void { pop.begin(); } }
                SequentialAnimation {               // saved
                    id: hopping
                    NumberAnimation { target: button; property: "y"; to: 8; duration: 160; easing.type: Easing.OutQuad }
                    NumberAnimation { target: button; property: "y"; to: 16; duration: 260; easing.type: Easing.OutBounce }
                }
            }
        }
    }
    Label {
        width: parent.width
        topPadding: 12
        horizontalAlignment: Text.AlignHCenter
        size: 13
        color: menu.problem ? Theme.red : Theme.comment
        elide: Text.ElideRight
        text: menu.problem || (menu.saved ? Theme.tr("task.next") : Theme.tr(menu.tags[menu.chosen].text) + Theme.tr("task.enter_saves"))
    }
}
