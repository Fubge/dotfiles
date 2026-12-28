// Session (power button at the right end of the bar, SUPER+Escape): lock, suspend,
// log out, reboot, shut down, always in the middle of the screen.
//
// A little playful: a typed greeting like the one on the lock screen, five round
// buttons that pop in one after the other and wiggle in focus, a line below says
// what the chosen one does. Log out, reboot and shut down ask first: the button
// turns red and pulses, a second click (or key) within 4 s does it.
//
// Keys: L lock, S suspend, E log out, R reboot, P shut down (twice for the last
// three), Left / Right / Tab move, Enter picks, Escape closes.
import QtQuick
import Quickshell
import Quickshell.Io
import "../ui"

Popup {
    id: menu
    cardWidth: 540
    padding: 28
    titleColor: Theme.fg
    titleSize: 21
    title: ""

    readonly property var actions: [
        { key: "lock", letter: "L", icon: 0xF033E, command: ["loginctl", "lock-session"], asks: false },
        { key: "suspend", letter: "S", icon: 0xF0904, command: ["systemctl", "suspend"], asks: false },
        { key: "logout", letter: "E", icon: 0xF0343, command: ["uwsm", "stop"], asks: true },
        { key: "reboot", letter: "R", icon: 0xF0709, command: ["systemctl", "reboot"], asks: true },
        { key: "shutdown", letter: "P", icon: 0xF0425, command: ["systemctl", "poweroff"], asks: true },
    ]
    property string sure: ""                // the action that was clicked once
    property int chosen: 0
    Timer { id: patience; interval: 4000; onTriggered: menu.sure = "" }

    function pick(index: int): void {
        const action = actions[index];
        if (action.asks && sure !== action.key) {       // first click only asks
            sure = action.key;
            patience.restart();
            return;
        }
        close();
        // let the window go first (suspend and lock would freeze it on screen)
        go.command = action.command;
        go.start();
    }
    Timer {
        id: go
        property var command
        interval: 120
        onTriggered: Quickshell.execDetached(command)
    }

    FileView { id: up; path: "/proc/uptime"; blockAllReads: true }
    property string uptime: ""
    onOpened: {
        sure = "";
        title = Theme.greeting();
        up.reload();
        const minutes = Math.floor(parseFloat(up.text()) / 60);
        const d = Math.floor(minutes / 1440), h = Math.floor(minutes / 60) % 24;
        uptime = Theme.tr("session.uptime", { time: (d ? d + " d " : "") + (h || d ? h + " h " : "") + minutes % 60 + " min" });
        chosen = 0;
        Qt.callLater(() => buttons.itemAt(0).forceActiveFocus());
    }
    onVisibleChanged: if (!visible) sure = ""
    function back(): bool {
        const asked = sure !== "";
        sure = "";
        return asked;
    }
    onKeyPressed: event => {
        const index = actions.findIndex(a => a.letter === event.text.toUpperCase());
        if (index < 0 || event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))
            return;
        buttons.itemAt(index).forceActiveFocus();
        pick(index);
        event.accepted = true;
    }

    Label {
        width: parent.width
        horizontalAlignment: Text.AlignHCenter
        text: menu.uptime
        size: 12
        color: Theme.comment
        bottomPadding: 18
    }
    Row {
        readonly property bool ownEntrance: true
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: 18
        Repeater {
            id: buttons
            model: menu.actions
            Item {
                id: button
                required property var modelData
                required property int index
                readonly property bool sure: menu.sure === modelData.key
                width: 82
                height: 134
                activeFocusOnTab: true
                onActiveFocusChanged: if (activeFocus) {
                    menu.chosen = index;
                    if (menu.sure !== modelData.key)
                        menu.sure = "";
                    glyph.wiggle();
                }
                Keys.onReturnPressed: menu.pick(index)
                Keys.onEnterPressed: menu.pick(index)
                Keys.onSpacePressed: menu.pick(index)
                Keys.onLeftPressed: buttons.itemAt((index + 4) % 5).forceActiveFocus()
                Keys.onRightPressed: buttons.itemAt((index + 1) % 5).forceActiveFocus()

                // soft glow (two faint circles: the shell draws without the GPU, no blur)
                Repeater {
                    model: [16, 8]
                    Rectangle {
                        required property int modelData
                        anchors.centerIn: circle
                        width: circle.width + modelData
                        height: width
                        radius: width / 2
                        color: Theme.alpha(Theme.accent, 0.13)
                        visible: button.activeFocus && !button.sure
                    }
                }
                Pulse { anchors.fill: circle; radius: circle.radius; active: button.sure }
                Rectangle {
                    id: circle
                    // grows by size, not by scale: drawn on the CPU, scaled circles get jagged
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 40 - height / 2
                    width: button.activeFocus || button.sure ? 80 : 72
                    height: width
                    radius: width / 2
                    color: button.sure ? Theme.red : button.activeFocus ? Theme.accent : Theme.alpha(Theme.steel, 0.3)
                    Behavior on color { ColorAnimation { duration: 160 } }
                    Behavior on width { NumberAnimation { duration: 200; easing.type: Easing.OutBack } }
                    Icon {
                        id: glyph
                        anchors.centerIn: parent
                        code: button.modelData.icon
                        size: 29
                        color: button.activeFocus || button.sure ? Theme.bg : Theme.accent
                    }
                }
                Label {
                    id: name
                    anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 87 }
                    text: Theme.tr(button.sure ? "common.sure" : "session." + button.modelData.key)
                    size: 13
                    color: button.sure ? Theme.red : button.activeFocus ? Theme.fg : Theme.fgMuted
                }
                Keycap {
                    anchors { horizontalCenter: parent.horizontalCenter; top: name.bottom; topMargin: 6 }
                    text: button.modelData.letter
                    opacity: 0.7
                }
                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onEntered: button.forceActiveFocus()
                    onClicked: menu.pick(button.index)
                }

                // pop in, one after the other
                transform: Translate { id: rise }
                Connections {
                    target: menu
                    function onOpened(): void { button.opacity = 0; popIn.restart(); }
                }
                SequentialAnimation {
                    id: popIn
                    PauseAnimation { duration: button.index * 50 }
                    ParallelAnimation {
                        NumberAnimation { target: button; property: "opacity"; to: 1; duration: 200 }
                        NumberAnimation { target: button; property: "scale"; from: 0.6; to: 1; duration: 340; easing.type: Easing.OutBack }
                        NumberAnimation { target: rise; property: "y"; from: 14; to: 0; duration: 340; easing.type: Easing.OutBack }
                    }
                }
            }
        }
    }
    Label {
        width: parent.width
        topPadding: 12
        horizontalAlignment: Text.AlignHCenter
        size: 13
        color: Theme.comment
        text: menu.sure ? Theme.tr("session.again", { action: Theme.tr("session." + menu.sure).toLowerCase() })
            : Theme.tr("session." + menu.actions[menu.chosen].key + "_c")
    }
}
