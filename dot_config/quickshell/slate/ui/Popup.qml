// The frame every menu shares: translucent card with an orange border, a title
// that types itself, rows that slide in one after the other.
//
// open(center, fromMenu): below the bar under the mouse, or in the middle of the
// screen; openAt(x): below the bar around x. Closes on Escape and on a click
// anywhere else (hypr/rules.lua reports clicks, shell.qml decides).
//
// A menu may replace prepare() (load something first, then call done), back()
// (Escape: true = handled, stay open), and listen to opened / keyPressed.
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland

PanelWindow {
    id: win

    required property string title
    property int cardWidth: 424
    property real cardAlpha: 0.9
    property int padding: 14
    property int radius: Theme.rounding
    property int topAt: 0                   // px from the top of the screen, centered: overlays
    property alias spacing: column.spacing
    default property alias content: column.data
    property alias corner: corner.data      // right end of the title line (a Switch)
    property color titleColor: Theme.accent
    property int titleSize: 16
    property bool titled: true              // false: the menu draws its own head
    property Item firstFocus: null          // has the keyboard when the menu opens

    // Escape leads back to the system menu when that opened this one
    property bool fromMenu: false
    property bool centered: false
    property int anchorHeight: 0            // centered as if it was this high: its top stays put
    property real cursorX: 0

    // the words after the command: popup-cmd calendar-popup show --date 2026-11-20
    property var options: []
    function option(name: string): string {
        const at = options.indexOf(name);
        return at >= 0 ? options[at + 1] ?? "" : "";
    }

    property real shownAt: 0

    signal opened
    signal keyPressed(var event)            // keys nothing in the menu wanted

    function prepare(done: var): void { done(); }
    function back(): bool { return false; }

    visible: false
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "slate-popup"      // blur: hypr/rules.lua
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    implicitWidth: cardWidth
    implicitHeight: card.implicitHeight
    anchors { top: true; left: true }
    margins {
        left: {
            const w = win.screen?.width ?? 0;
            const x = win.centered || win.topAt ? w / 2 : win.cursorX;
            return Math.max(Theme.edge, Math.min(x - win.cardWidth / 2, w - win.cardWidth - Theme.edge));
        }
        top: {
            const h = win.screen?.height ?? 0;
            if (win.topAt)
                return Math.max(Theme.edge, Math.min(win.topAt, h - win.implicitHeight - Theme.edge));
            if (!win.centered)
                return Theme.popupTop;
            return Math.max(Theme.edge, Math.min((h - (win.anchorHeight || win.implicitHeight)) / 2, h - win.implicitHeight - Theme.edge));
        }
    }

    function open(center: bool, menu: bool): void {
        centered = center;
        fromMenu = menu;
        prepare(() => {
            if (center || topAt)
                present();
            else
                cursor.connected = true;    // present() once Hyprland answered
        });
    }

    function openAt(x: real): void {
        centered = false;
        fromMenu = false;
        cursorX = x;
        prepare(present);
    }

    function retype(): void { title.restart(); }    // the title changed

    function present(): void {
        const monitor = Hyprland.focusedMonitor;
        const target = Quickshell.screens.find(s => s.name === monitor?.name);
        if (target)
            screen = target;
        opened();
        tag = "shell-" + title;
        visible = true;
        shownAt = Date.now();
        mouseAt = Qt.point(-1, -1);
        (firstFocus ?? card).forceActiveFocus();
        title.restart();
        enter();
        Qt.callLater(quiet);
    }

    // after the window is on its way: starting a process costs a few ms
    function quiet(): void {
        Quickshell.execDetached([Quickshell.env("HOME") + "/.local/bin/bar-tooltips", "off", tag]);
    }

    function close(): void {
        if (!visible)
            return;
        visible = false;
        Quickshell.execDetached([Quickshell.env("HOME") + "/.local/bin/bar-tooltips", "on", tag]);
    }

    function goBack(): void {
        if (back())
            return;
        const toMenu = fromMenu;
        close();
        if (toMenu)
            Quickshell.execDetached([Quickshell.env("HOME") + "/.local/bin/popup-cmd",
                                     "system-menu", "show", "--center"]);
    }

    // who turned the bar tooltips off (~/.local/bin/bar-tooltips)
    property string tag

    // Did the mouse really move? A row that appears or scrolls under a resting one gets
    // events too, and must not take the choice away from the keyboard
    property point mouseAt: Qt.point(-1, -1)
    function pointed(area: Item, event: var): bool {
        const p = area.mapToItem(null, event.x, event.y);
        const known = mouseAt.x >= 0, far = Math.abs(p.x - mouseAt.x) + Math.abs(p.y - mouseAt.y) > 2;
        if (!known || far)
            mouseAt = p;
        return known && far;
    }

    // Rows slide in, 28 ms apart
    function enter(): void {
        let step = 0;
        for (const row of column.children) {
            if (!row.visible || row.height === 0 || row.ownEntrance)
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

    function contains(x: real, y: real): bool {      // global coordinates
        const left = (screen?.x ?? 0) + margins.left, top = (screen?.y ?? 0) + margins.top;
        return x >= left && x < left + width && y >= top && y < top + height;
    }

    Rectangle {
        id: card
        width: win.cardWidth
        implicitHeight: column.implicitHeight + win.padding * 2
        height: implicitHeight
        radius: win.radius
        color: Theme.alpha(Theme.bg, win.cardAlpha)
        border { width: Theme.border; color: Theme.accent }
        focus: true
        Keys.onEscapePressed: win.goBack()
        Keys.onPressed: event => {
            win.keyPressed(event);
            if (!event.accepted && activeFocus && event.key === Qt.Key_Down) {
                nextItemInFocusChain(true).forceActiveFocus();
                event.accepted = true;
            }
        }

        Column {
            id: column
            x: win.padding
            y: win.padding
            width: parent.width - win.padding * 2
            spacing: 2

            Item {
                visible: win.titled
                width: parent.width
                height: title.height + 4
                Typed {
                    id: title
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: win.title
                    color: win.titleColor
                    size: win.titleSize
                }
                Item {
                    id: corner
                    anchors { right: parent.right; rightMargin: 4 }
                    width: childrenRect.width
                    height: title.height
                }
            }
        }
    }
}
