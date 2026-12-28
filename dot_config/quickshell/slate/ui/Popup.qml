// The frame every menu shares: translucent card with an orange border, a title
// that types itself, rows that slide in one after the other.
//
// open(center, fromMenu): below the bar under the mouse, or in the middle of the
// screen. Closes on Escape and on a click anywhere else.
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland

PanelWindow {
    id: win

    required property string title
    property int cardWidth: 424
    default property alias content: column.data

    // Escape leads back to the system menu when that opened this one
    property bool fromMenu: false
    property bool centered: false
    property real cursorX: 0

    signal opened

    visible: false
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "slate-popup"      // blur: hypr/rules.lua
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
    implicitWidth: cardWidth
    implicitHeight: card.implicitHeight
    anchors { top: true; left: true }
    margins {
        left: {
            const w = win.screen?.width ?? 0;
            const x = win.centered ? w / 2 : win.cursorX;
            return Math.max(Theme.edge, Math.min(x - win.cardWidth / 2, w - win.cardWidth - Theme.edge));
        }
        top: win.centered ? ((win.screen?.height ?? 0) - win.implicitHeight) / 2 : Theme.popupTop
    }

    function open(center: bool, menu: bool): void {
        centered = center;
        fromMenu = menu;
        if (center)
            present();
        else
            cursor.connected = true;        // present() once Hyprland answered
    }

    function present(): void {
        const monitor = Hyprland.focusedMonitor;
        const target = Quickshell.screens.find(s => s.name === monitor?.name);
        if (target)
            screen = target;
        opened();
        visible = true;
        card.forceActiveFocus();
        typed.restart();
        enter();
        Qt.callLater(quiet);
    }

    // after the window is on its way: starting a process costs a few ms
    function quiet(): void {
        Quickshell.execDetached(["bash", "-c",
            '"$HOME/.local/bin/bar-tooltips" off "$1"; "$HOME/.local/bin/list-menu" --close', "-", tag]);
    }

    function close(): void {
        if (!visible)
            return;
        visible = false;
        Quickshell.execDetached([Quickshell.env("HOME") + "/.local/bin/bar-tooltips", "on", tag]);
    }

    function goBack(): void {
        const back = fromMenu;
        close();
        if (back)
            Quickshell.execDetached([Quickshell.env("HOME") + "/.local/bin/popup-cmd",
                                     "system-menu", "show", "--center"]);
    }

    // who turned the bar tooltips off (~/.local/bin/bar-tooltips)
    readonly property string tag: "shell-" + title

    // Rows slide in, 28 ms apart
    function enter(): void {
        let step = 0;
        for (const row of column.children) {
            if (!row.visible || row.height === 0)
                continue;
            slideIn.createObject(row, { row: row, wait: Math.min(step++, 11) * 28 }).start();
        }
    }
    Component {
        id: slideIn
        SequentialAnimation {
            id: slide
            required property Item row
            required property int wait
            readonly property Translate shift: Translate {}
            Component.onCompleted: { row.opacity = 0; shift.y = 8; row.transform = [shift]; }
            onFinished: destroy()
            PauseAnimation { duration: slide.wait }
            ParallelAnimation {
                NumberAnimation { target: slide.row; property: "opacity"; to: 1; duration: 200; easing.type: Easing.OutCubic }
                NumberAnimation { target: slide.shift; property: "y"; to: 0; duration: 260; easing.type: Easing.OutBack; easing.overshoot: 1.2 }
            }
        }
    }

    // Mouse position, asked over Hyprland's own socket (hyprctl would start a process)
    Socket {
        id: cursor
        path: Hyprland.requestSocketPath
        onConnectedChanged: if (connected) { write("j/cursorpos"); flush(); }
        parser: SplitParser {
            splitMarker: ""
            onRead: data => {
                const pos = JSON.parse(data);
                win.cursorX = pos.x - (Hyprland.focusedMonitor?.x ?? 0);
                cursor.connected = false;
                win.present();
            }
        }
    }

    HyprlandFocusGrab {
        active: win.visible
        windows: [win]
        onCleared: win.close()
    }

    Rectangle {
        id: card
        width: win.cardWidth
        implicitHeight: column.implicitHeight + 28
        height: implicitHeight
        radius: Theme.rounding
        color: Theme.alpha(Theme.bg, 0.9)
        border { width: Theme.border; color: Theme.accent }
        focus: true
        Keys.onEscapePressed: win.goBack()

        Column {
            id: column
            x: 14
            y: 14
            width: parent.width - 28
            spacing: 2

            // Title with a caret, like the lock screen greeting. The untyped
            // rest is there but invisible, so the centered text stands still
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                bottomPadding: 4
                Label { text: win.title.slice(0, typed.count); color: Theme.accent }
                Label { width: 0; text: "▍"; color: Theme.accent; opacity: typed.lit ? 1 : 0 }
                Label { text: win.title.slice(typed.count); opacity: 0 }
            }
        }
    }

    Timer {
        id: typed
        property int count: 0
        property int ticks: 0
        property bool lit: false
        interval: 45
        repeat: true
        function restartTyping(): void { count = 0; ticks = 0; lit = true; }
        onRunningChanged: if (running) restartTyping()
        onTriggered: {
            if (count < win.title.length) {
                count++;
                return;
            }
            ticks++;                            // then three blinks, then it goes away
            lit = Math.floor(ticks / 12) % 2 === 0;
            if (ticks >= 72 || !win.visible) { lit = false; stop(); }
        }
    }
}
