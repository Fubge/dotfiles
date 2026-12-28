// The countdown below the middle of the bar, while a timer runs. Most of the time it
// is only a burning fuse in the gap between bar and windows, so it covers nothing.
// The tab with hourglass, time left and name slides out from behind the bar for a
// moment when a timer starts, while the mouse is on it, during the last minute and,
// red with a wiggling bell, when one is up.
//
// Click: the timer menu. Right click: quiet (ringing) or pause / go on (the next one).
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import "../ui"

PanelWindow {
    id: win
    required property TimerMenu menu
    signal clicked

    readonly property var next: menu.timers[0] ?? null
    readonly property bool ringing: menu.ringing.length > 0
    readonly property bool active: ringing || next !== null
    readonly property bool paused: !ringing && next?.left !== undefined
    readonly property real rest: next ? menu.left(next) : 0
    readonly property bool soon: !ringing && !paused && rest <= 60
    readonly property real fraction: ringing ? 1 : next?.total ? rest / next.total : 0
    readonly property color ink: paused ? Theme.comment : soon ? Theme.red : Theme.accent
    readonly property int more: (ringing ? menu.ringing.length : menu.timers.length) - 1

    property bool peek: false               // shows itself: a timer started
    property bool hover: false
    readonly property bool tab: active && (ringing || soon || peek || hover)
    property int known: -1
    Connections {
        target: win.menu
        function onTimersChanged(): void {
            const count = win.menu.timers.length;
            if (win.known >= 0 && count > win.known) {
                win.peek = true;
                peekOver.restart();
            }
            win.known = count;
        }
    }
    Timer { id: peekOver; interval: 3500; onTriggered: win.peek = false }

    // stays a moment longer than the timer, to slide back behind the bar
    onActiveChanged: {
        if (active) {
            const monitor = Hyprland.focusedMonitor;
            screen = Quickshell.screens.find(s => s.name === monitor?.name) ?? screen;
            visible = true;
            gone.stop();
        } else {
            hover = peek = false;
            gone.start();
        }
    }
    Timer { id: gone; interval: 320; onTriggered: win.visible = false }

    visible: false
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore         // from the screen edge, not below the bar's zone
    WlrLayershell.namespace: "timer-badge"      // hypr/rules.lua
    WlrLayershell.layer: WlrLayer.Top
    anchors.top: true
    margins.top: 38                             // bar: 8 margin + 30
    implicitWidth: Math.max(150, box.width)
    implicitHeight: slide > 0 ? box.height : 14

    property real slide: tab ? 1 : 0            // 0 behind the bar, 1 out
    Behavior on slide { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }

    Rectangle {
        id: box
        anchors.horizontalCenter: parent.horizontalCenter
        // the part above the window is cut off, so only the lower corners are round
        y: -14 - (height - 14) * (1 - win.slide)
        visible: win.slide > 0
        width: row.width + 28
        height: 48
        radius: 14
        color: win.ringing ? Theme.red : mouse.containsMouse ? Qt.tint(Theme.bg, Theme.alpha(Theme.steel, 0.3)) : Theme.alpha(Theme.bg, 0.94)
        Behavior on color { ColorAnimation { duration: 200 } }
        Row {
            id: row
            x: 14
            y: 16
            height: 20
            spacing: 7
            Icon {
                id: glyph
                anchors.verticalCenter: parent.verticalCenter
                code: win.ringing ? 0xF009E : win.paused ? 0xF19A0 : [0xF078C, 0xF051F, 0xF06AD][Math.floor(win.menu.now) % 3]
                size: 16
                font.family: "JetBrainsMono Nerd Font Propo"
                color: win.ringing ? Theme.bg : win.paused ? Theme.comment : Theme.accent
                Timer { running: win.ringing || (win.soon && win.active); interval: win.ringing ? 500 : 1000; repeat: true; onTriggered: glyph.wiggle() }
            }
            Label {
                anchors.verticalCenter: parent.verticalCenter
                text: win.ringing ? Theme.tr("timer.done_short") : win.menu.clock(win.rest)
                size: 15
                font.weight: Font.ExtraBold
                color: win.ringing ? Theme.bg : win.ink
            }
            Label {
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, 100)
                elide: Text.ElideRight
                visible: text
                text: win.ringing ? win.menu.ringing[win.more]?.label || Theme.tr("timer.name") : win.next?.label ?? ""
                size: 12
                color: win.ringing ? Theme.alpha(Theme.bg, 0.75) : Theme.fgMuted
            }
            Label {
                anchors.verticalCenter: parent.verticalCenter
                visible: win.more > 0
                text: "+" + win.more
                size: 11
                color: win.ringing ? Theme.alpha(Theme.bg, 0.75) : Theme.comment
            }
        }
        Bar {
            visible: !win.ringing
            x: 14
            y: 40
            width: row.width
            height: 2
            fraction: win.fraction
            ink: win.ink
        }
    }

    Item {                                      // the fuse
        anchors.horizontalCenter: parent.horizontalCenter
        width: 150
        height: 14
        visible: win.active && win.slide === 0
        readonly property real end: (width - 14) * win.fraction
        Rectangle { x: 4; y: 4; width: 142; height: 6; radius: 3; color: Theme.alpha(Theme.bgDark, 0.35) }    // readable on a bright wallpaper
        Rectangle { x: 5.5; y: 5.5; width: 139; height: 3; radius: 1.5; color: Theme.alpha(Theme.bg, 0.85) }
        Rectangle { x: 5.5; y: 5.5; width: parent.end + 3; height: 3; radius: 1.5; color: win.ink }
        Rectangle {                             // the spark flickers
            readonly property bool big: Math.floor(win.menu.now * 2) % 2
            visible: !win.paused
            x: 7 + parent.end - width / 2
            y: 7 - height / 2
            width: big ? 11 : 8
            height: width
            radius: width / 2
            color: Theme.alpha(Theme.accent, 0.35)
        }
        Rectangle { visible: !win.paused; x: 4.5 + parent.end; y: 4.5; width: 5; height: 5; radius: 2.5; color: "#ffd9a8" }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        // not gone at once: growing and shrinking under the mouse sends a leave of its own
        onContainsMouseChanged: if (containsMouse) { left.stop(); win.hover = true; } else left.restart()
        onClicked: event => {
            if (event.button === Qt.LeftButton)
                win.clicked();
            else if (win.ringing)
                win.menu.silence();
            else if (win.next)
                win.menu.change(win.next.id, "pause");
        }
    }
    Timer { id: left; interval: 450; onTriggered: win.hover = false }
}
