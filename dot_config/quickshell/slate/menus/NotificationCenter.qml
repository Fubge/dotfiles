// Notification center (bell in the bar, SUPER+I): everything that came in, newest
// first, grouped by Today / Yesterday / Earlier. What is new since the last look has an
// orange dot; opening marks everything read (the bell's dot goes away).
//
// A click runs the app's default action and jumps to its window, the x removes an
// entry. The bell on top: do not disturb. ~/.local/lib/popup/notifications-backend.py
// keeps the list.
import QtQuick
import Quickshell
import "../ui"
import "notifications"

Popup {
    id: menu
    title: Theme.tr("notif.title")
    cardWidth: 400
    cardAlpha: 0.97

    required property Backend daemon
    readonly property var items: daemon.state.items ?? []
    readonly property bool dnd: daemon.state.dnd ?? false
    property real now: Date.now()
    property real seenAt: 0                 // newer ones get the dot
    // [{title} or {item}]
    readonly property var rows: {
        const midnight = new Date(now).setHours(0, 0, 0, 0) / 1000;
        const rows = [];
        let last = "";
        for (const item of items) {
            const day = Theme.tr(item.time >= midnight ? "notif.today" : item.time >= midnight - 86400 ? "notif.yesterday" : "notif.earlier");
            if (day !== last)
                rows.push({ title: day, item: null });
            last = day;
            rows.push({ title: "", item: item });
        }
        return rows;
    }
    function prepare(done: var): void {
        now = Date.now();
        seenAt = daemon.state.read_at ?? 0;
        list.contentY = 0;
        done();
    }
    onOpened: daemon.send({ do: "read" })
    Timer { running: menu.visible; interval: 20000; repeat: true; onTriggered: menu.now = Date.now() }

    corner: Pressable {
        width: 34
        height: 28
        y: -3
        radius: 8
        color: menu.dnd ? Theme.alpha(Theme.accent, 0.14) : Theme.alpha(Theme.steel, hot ? 0.6 : 0)
        onClicked: { menu.daemon.send({ do: "dnd" }); bell.wiggle(); }
        onHeated: bell.wiggle()
        Icon { id: bell; anchors.centerIn: parent; code: menu.dnd ? 0xF00A0 : 0xF009C; size: 17; color: menu.dnd ? Theme.accent : parent.hot ? Theme.fg : Theme.fgMuted }
    }
    Label {
        visible: menu.dnd
        width: parent.width
        height: 22
        horizontalAlignment: Text.AlignHCenter
        text: Theme.tr("notif.dnd_note")
        size: 12
        color: Theme.accent
    }
    ScrollList {
        id: list
        visible: menu.items.length > 0
        maxHeight: Math.min(600, (menu.screen?.height ?? 900) - 200)
        Repeater {
            model: menu.rows
            Item {
                id: row
                required property var modelData
                property bool leaving: false
                width: list.width
                height: modelData.item ? card.height + 6 : 28
                Section { visible: !row.modelData.item; text: row.modelData.title }
                Rectangle {
                    id: card
                    visible: row.modelData.item !== null
                    readonly property var item: row.modelData.item
                    readonly property bool critical: item?.urgency === 2
                    x: row.leaving ? 420 : 4
                    opacity: row.leaving ? 0 : 1
                    Behavior on x { NumberAnimation { duration: 200; easing.type: Easing.InCubic } }
                    Behavior on opacity { NumberAnimation { duration: 200 } }
                    width: parent.width - 8
                    height: (inside.item?.height ?? 0) + 21
                    radius: Theme.rounding + 2
                    color: critical ? Theme.alpha(Theme.red, mouse.containsMouse ? 0.16 : 0.08) : Theme.alpha(Theme.steel, mouse.containsMouse ? 0.32 : 0.16)
                    border { width: 1; color: critical ? Theme.alpha(Theme.red, 0.6) : mouse.containsMouse ? Theme.alpha(Theme.accent, 0.45) : "transparent" }
                    Behavior on color { ColorAnimation { duration: 150 } }
                    MouseArea {
                        id: mouse
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        cursorShape: Qt.PointingHandCursor
                        onClicked: event => {
                            if (event.button === Qt.RightButton)
                                return row.remove();
                            menu.close();
                            menu.daemon.send({ do: "open", id: card.item.id });
                        }
                    }
                    Loader {
                        id: inside
                        active: card.item !== null
                        x: 12
                        y: 10
                        width: parent.width - 24
                        sourceComponent: NotifText {
                            item: card.item
                            now: menu.now
                            hot: mouse.containsMouse
                            fresh: card.item.time > menu.seenAt
                            bodyLines: 3
                            onClosed: row.remove()
                        }
                    }
                }
                function remove(): void { leaving = true; gone.start(); }
                Timer { id: gone; interval: 210; onTriggered: menu.daemon.send({ do: "discard", id: card.item.id }) }
            }
        }
    }
    Item {
        visible: !menu.items.length
        width: parent.width
        height: 118
        Icon {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 22
            code: 0xF0A93
            size: 40
            color: Theme.slate
            SequentialAnimation on y {
                running: menu.visible && !menu.items.length
                loops: Animation.Infinite
                NumberAnimation { from: 22; to: 16; duration: 900; easing.type: Easing.InOutSine }
                NumberAnimation { from: 16; to: 22; duration: 900; easing.type: Easing.InOutSine }
            }
        }
        Label { y: 80; width: parent.width; horizontalAlignment: Text.AlignHCenter; text: Theme.tr("notif.caught_up"); size: 13; color: Theme.comment }
    }
    Item { visible: menu.items.length > 0; width: 1; height: 4 }
    ActionButton {
        visible: menu.items.length > 0
        x: 4
        width: parent.width - 8
        height: 32
        text: Theme.tr("notif.clear_all")
        onClicked: { menu.close(); menu.daemon.send({ do: "clear" }); }
    }
}
