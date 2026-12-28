// Notification cards in the top right corner, below the bar, newest on top. A card swings
// in from the screen edge, its summary types itself, a thin line along the bottom counts
// down (it pauses under the mouse); it slides out and the cards below glide up. Critical
// ones have a red frame and stay.
//
// Left click: the app's default action, or its window. Right click or the x: away with
// it. Middle click: away with all.
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import "../../ui"

PanelWindow {
    id: win
    required property Backend daemon
    readonly property int cardWidth: 372
    readonly property int most: 5           // more wait
    property var info: ({})                 // id -> what it shows
    property var queue: []
    property real now: Date.now()

    visible: false
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "notifications"        // blur: hypr/rules.lua
    WlrLayershell.layer: WlrLayer.Overlay
    anchors { top: true; right: true }
    margins.top: Theme.popupTop
    implicitWidth: cardWidth + Theme.edge + 14
    implicitHeight: Math.max(200, (screen?.height ?? 900) - Theme.popupTop - 20)
    mask: Region { item: stack }            // clicks next to the cards go through

    ListModel { id: cards }                 // {nid}
    Timer { running: win.visible; interval: 20000; repeat: true; onTriggered: win.now = Date.now() }

    Connections {
        target: win.daemon
        function onMessage(data: var): void {
            if (data.card)
                win.show(data.card);
            else if (data.gone !== undefined)
                win.gone(data.gone);
        }
    }
    function at(nid: int): int {
        for (let i = 0; i < cards.count; i++)
            if (cards.get(i).nid === nid)
                return i;
        return -1;
    }
    function show(card: var): void {
        const place = at(card.id), row = place >= 0 ? rows.itemAt(place) : null;
        if (row?.leaving)                   // comes back while it slides out
            cards.remove(place);
        now = Date.now();
        info = Object.assign({}, info, { [card.id]: card });
        if (row && !row.leaving)
            row.refresh();
        else if (cards.count >= most) {
            if (!queue.includes(card.id))
                queue = [...queue, card.id];
        } else
            add(card.id);
    }
    function add(nid: int): void {
        if (!visible) {
            const name = Hyprland.focusedMonitor?.name;
            screen = Quickshell.screens.find(s => s.name === name) ?? Quickshell.screens[0];
            visible = true;
        }
        cards.insert(0, { nid: nid });
    }
    function gone(nid: int): void {
        queue = queue.filter(q => q !== nid);
        const place = at(nid);
        if (place >= 0)
            rows.itemAt(place).leave();
    }
    function removed(nid: int): void {      // it slid out
        const place = at(nid);
        if (place >= 0)
            cards.remove(place);
        if (at(nid) < 0) {
            const rest = Object.assign({}, info);
            delete rest[nid];
            info = rest;
        }
        if (queue.length && cards.count < most) {
            const next = queue[0];
            queue = queue.slice(1);
            add(next);
        } else if (!cards.count)
            visible = false;
    }

    Column {
        id: stack
        anchors { top: parent.top; right: parent.right; rightMargin: Theme.edge }
        width: win.cardWidth
        Repeater {
            id: rows
            model: cards
            Item {
                id: slot
                required property int nid
                property var item: win.info[nid]
                readonly property bool critical: item.urgency === 2
                property bool leaving: false
                property real open: 0           // 0: takes no room, 1: all of it
                property real swing: 420        // px to the right of its place
                property real lasts: 1          // of its time
                width: win.cardWidth
                height: (card.height + 8) * open

                Component.onCompleted: { arrive.start(); if (item.timeout > 0) countdown.start(); }
                function refresh(): void {      // same card, new content: a little bump
                    const fresh = win.info[nid];
                    item = fresh;
                    countdown.stop();
                    lasts = 1;
                    if (fresh.timeout > 0)
                        countdown.start();
                    bump.restart();
                    text.wiggle();
                }
                function leave(): void {
                    if (leaving)
                        return;
                    leaving = true;
                    countdown.stop();
                    arrive.stop();
                    depart.start();
                }
                NumberAnimation {
                    id: countdown
                    target: slot
                    property: "lasts"
                    from: 1
                    to: 0
                    duration: slot.item.timeout
                    paused: running && mouse.containsMouse
                    onFinished: win.daemon.send({ do: "expired", id: slot.nid })
                }
                ParallelAnimation {
                    id: arrive
                    NumberAnimation { target: slot; property: "open"; to: 1; duration: 240; easing.type: Easing.OutCubic }
                    NumberAnimation { target: slot; property: "swing"; to: 0; duration: 460; easing.type: Easing.OutBack; easing.overshoot: 0.7 }
                    SequentialAnimation { PauseAnimation { duration: 140 } ScriptAction { script: text.begin() } }
                }
                SequentialAnimation {
                    id: depart
                    NumberAnimation { target: slot; property: "swing"; to: 420; duration: 240; easing.type: Easing.InBack; easing.overshoot: 0.8 }
                    NumberAnimation { target: slot; property: "open"; to: 0; duration: 200; easing.type: Easing.OutCubic }
                    ScriptAction { script: win.removed(slot.nid) }
                }
                SequentialAnimation {
                    id: bump
                    NumberAnimation { target: card; property: "scale"; to: 1.015; duration: 90 }
                    NumberAnimation { target: card; property: "scale"; to: 1; duration: 130 }
                }

                Rectangle {
                    id: card
                    x: slot.swing
                    width: slot.width
                    height: inside.height + 24
                    radius: Theme.rounding + 4
                    color: slot.critical ? Theme.mix(Theme.bg, Theme.red, 0.09) : mouse.containsMouse ? Theme.bgAlt : Theme.bg
                    border { width: 1; color: slot.critical ? Theme.alpha(Theme.red, 0.8) : mouse.containsMouse ? Theme.alpha(Theme.accent, 0.55) : Theme.alpha(Theme.fg, 0.07) }
                    Behavior on color { ColorAnimation { duration: 180 } }
                    MouseArea {
                        id: mouse
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                        cursorShape: Qt.PointingHandCursor
                        onClicked: event => win.daemon.send(event.button === Qt.MiddleButton ? { do: "discard_all" }
                            : { do: event.button === Qt.RightButton ? "discard" : "open", id: slot.nid })
                    }
                    Column {
                        id: inside
                        x: 13
                        y: 12
                        width: parent.width - 26
                        spacing: 10
                        NotifText { id: text; width: parent.width; item: slot.item; now: win.now; hot: mouse.containsMouse; onClosed: win.daemon.send({ do: "discard", id: slot.nid }) }
                        Item {
                            visible: slot.item.value !== null
                            width: parent.width
                            height: 16
                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width - 48
                                height: 6
                                radius: 3
                                color: Theme.alpha(Theme.steel, 0.35)
                                Rectangle {
                                    width: parent.width * (slot.item.value ?? 0) / 100
                                    height: 6
                                    radius: 3
                                    color: slot.critical ? Theme.red : Theme.accent
                                    Behavior on width { NumberAnimation { duration: 150 } }
                                }
                            }
                            Label { anchors.right: parent.right; height: 16; text: (slot.item.value ?? 0) + "%"; size: 12; font.weight: Font.DemiBold; color: Theme.fgMuted }
                        }
                        Row {
                            id: buttons
                            visible: slot.item.actions.length > 0
                            width: parent.width
                            spacing: 6
                            Repeater {
                                model: slot.item.actions
                                ActionButton {
                                    required property var modelData
                                    width: (buttons.width - 6 * (slot.item.actions.length - 1)) / slot.item.actions.length
                                    radius: 14
                                    text: modelData.label
                                    onClicked: win.daemon.send({ do: "action", id: slot.nid, key: modelData.key })
                                }
                            }
                        }
                    }
                    Rectangle {                 // time left; ends where the corners begin
                        visible: slot.item.timeout > 0
                        x: card.radius - 4
                        y: parent.height - 3
                        width: (parent.width - 2 * x) * slot.lasts
                        height: 2
                        radius: 1
                        color: mouse.containsMouse ? Theme.alpha(Theme.comment, 0.35) : slot.item.urgency === 0 ? Theme.alpha(Theme.slate, 0.35) : Theme.alpha(Theme.accent, 0.45)
                    }
                    Rectangle {                 // critical: the frame breathes
                        visible: slot.critical
                        anchors.fill: parent
                        radius: parent.radius
                        color: "transparent"
                        border { width: 2; color: Theme.red }
                        SequentialAnimation on opacity {
                            running: slot.critical && win.visible
                            loops: Animation.Infinite
                            NumberAnimation { from: 0; to: 0.8; duration: 800; easing.type: Easing.InOutSine }
                            NumberAnimation { from: 0.8; to: 0; duration: 800; easing.type: Easing.InOutSine }
                        }
                    }
                }
            }
        }
    }
}
