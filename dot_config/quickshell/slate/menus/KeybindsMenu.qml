// Shortcut overview (SUPER+H): every bind with a description in hypr/binds.lua, grouped
// by the "Group: text" prefix, so this never goes stale. A second page (Tab) has the
// Neovim keys; it opens on that page when the focused window is Neovim.
//
// ~/.local/lib/popup/keys-list.py collects both. It runs again on every opening, the
// last result is shown until it is through.
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import "../ui"

Popup {
    id: menu
    title: Theme.tr("keys.title")
    titled: false
    cardWidth: Math.min(Theme.overlayWidth, (screen?.width ?? 2000) - 2 * Theme.edge)
    cardAlpha: 0.95
    radius: Theme.rounding * 2
    topAt: Theme.overlayTop
    padding: 24
    spacing: 14
    firstFocus: search.input

    property string page: "system"
    property string raw: "{}"
    readonly property var lists: JSON.parse(raw)
    // groups with the rows that match, each group below the shortest column
    readonly property var columns: {
        const words = search.text.toLowerCase().split(/\s+/);
        const columns = [[], [], []], filled = [0, 0, 0];
        for (const group of lists[page] ?? []) {
            const rows = group.rows.filter(r => words.every(w => r.words.includes(w)));
            if (!rows.length)
                continue;
            const at = filled.indexOf(Math.min(...filled));
            columns[at].push({ title: group.title, rows: rows });
            filled[at] += rows.length + 2;
        }
        return columns;
    }
    Process {
        id: read
        running: true
        command: ["python3", Quickshell.env("HOME") + "/.local/lib/popup/keys-list.py"]
        stdout: StdioCollector { onStreamFinished: if (text.trim()) menu.raw = text }
    }
    function prepare(done: var): void {
        search.text = "";
        page = /\bn?vim\b/i.test(Hyprland.activeToplevel?.title ?? "") ? "nvim" : "system";
        list.contentY = 0;
        done();
    }
    onOpened: read.running = true
    function turn(to: string): void { page = to; list.contentY = 0; appear.restart(); }
    onKeyPressed: event => {
        event.accepted = true;
        const scroll = by => list.contentY = Math.max(0, Math.min(list.contentHeight - list.height, list.contentY + by));
        if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab)
            turn(page === "system" ? "nvim" : "system");
        else if (event.key === Qt.Key_Down || event.key === Qt.Key_Up)
            scroll(event.key === Qt.Key_Down ? 60 : -60);
        else if (event.key === Qt.Key_PageDown || event.key === Qt.Key_PageUp)
            scroll(event.key === Qt.Key_PageDown ? 400 : -400);
        else
            event.accepted = false;
    }

    SearchPill {
        id: search
        menu: menu
        width: 460
        placeholder: Theme.tr("keys.filter")
        onTextChanged: list.contentY = 0
    }
    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: 6
        Repeater {
            model: ["system", "nvim"]
            Segment {
                required property string modelData
                activeFocusOnTab: false
                width: 106
                radius: 14
                text: Theme.tr("keys.page_" + modelData)
                active: menu.page === modelData
                onClicked: { menu.turn(modelData); search.input.forceActiveFocus(); }
            }
        }
    }
    Flickable {
        id: list
        width: parent.width
        height: Theme.overlayHeight - 190
        contentHeight: cards.height
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        NumberAnimation { id: appear; target: cards; property: "opacity"; from: 0; to: 1; duration: 200 }
        Row {
            id: cards
            width: parent.width - 8
            spacing: 14
            Repeater {
                model: menu.columns
                Column {
                    id: column
                    required property var modelData
                    width: (cards.width - 28) / 3
                    spacing: 14
                    Repeater {
                        model: column.modelData
                        Rectangle {
                            id: card
                            required property var modelData
                            width: column.width
                            height: rows.height + 26
                            radius: 12
                            color: Theme.alpha(Theme.bgAlt, 0.75)
                            Column {
                                id: rows
                                x: 16
                                y: 13
                                width: parent.width - 32
                                Label { height: 24; text: card.modelData.title.toUpperCase(); size: 12; font { weight: Font.Bold; letterSpacing: 1 } color: Theme.accent; verticalAlignment: Text.AlignTop }
                                Repeater {
                                    model: card.modelData.rows
                                    Item {
                                        id: row
                                        required property var modelData
                                        width: rows.width
                                        height: 28
                                        Rectangle { anchors { fill: parent; leftMargin: -8; rightMargin: -8 } visible: mouse.containsMouse; radius: 8; color: Theme.alpha(Theme.steel, 0.35) }
                                        MouseArea { id: mouse; anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.NoButton }
                                        Label {
                                            anchors { left: parent.left; right: keys.left; rightMargin: 14; verticalCenter: parent.verticalCenter }
                                            text: row.modelData.text
                                            size: 13
                                            color: mouse.containsMouse ? Theme.fg : Theme.fgMuted
                                            elide: Text.ElideRight
                                        }
                                        Row {       // held together: "+" between; "or": a gap
                                            id: keys
                                            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                            spacing: 4
                                            Repeater {
                                                model: row.modelData.keys
                                                Item {
                                                    id: part
                                                    required property string modelData
                                                    readonly property bool mod: ["SUPER", "CTRL", "ALT", "SHIFT"].includes(modelData)
                                                    readonly property bool cap: modelData !== "+ " && modelData !== ""
                                                    width: cap ? keycap.width : modelData ? plus.implicitWidth : 6
                                                    height: 21
                                                    Rectangle {
                                                        id: keycap
                                                        visible: part.cap
                                                        width: name.implicitWidth + 16
                                                        height: 21
                                                        radius: 6
                                                        color: part.mod ? Theme.alpha(Theme.accent, 0.18) : Theme.alpha(Theme.steel, 0.55)
                                                        Label { id: name; anchors.centerIn: parent; text: part.modelData; size: 12; font.weight: Font.Bold; color: part.mod ? Theme.accent : Theme.fg }
                                                    }
                                                    Label { id: plus; visible: !part.cap && text; height: 21; text: part.modelData.trim(); size: 12; color: Theme.comment }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        Rectangle {                         // how far down
            parent: list
            visible: list.contentHeight > list.height
            anchors.right: parent.right
            width: 3
            radius: 1.5
            color: Theme.alpha(Theme.comment, 0.6)
            height: list.height * list.height / Math.max(1, list.contentHeight)
            y: list.contentY / Math.max(1, list.contentHeight) * list.height
        }
    }
    Hint { text: Theme.tr("keys.footer") }
}
