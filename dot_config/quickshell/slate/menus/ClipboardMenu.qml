// Clipboard history (SUPER+V), newest first, from cliphist (filled by
// `wl-paste --watch cliphist store`, hypr/vars.lua). The list is read again whenever
// cliphist's file changes, so it is ready before the menu opens (reading takes ~35 ms).
//
// Rows: an icon by kind (text, link, path, color, image), images as a thumbnail,
// colors as a swatch. Typing filters. Enter or a click copies the entry and pastes it
// into the window behind (Ctrl+V, in terminals Ctrl+Shift+V); Shift+Enter only
// copies; Delete or the x removes it; "Clear" asks once more.
import QtQuick
import Quickshell
import Quickshell.Io
import "../ui"

Popup {
    id: menu
    title: Theme.tr("clipboard.title")
    cardWidth: 520
    cardAlpha: 0.96
    firstFocus: search.input

    property var entries: []                // {id, icon, title, status, words, color}
    property bool sure: false
    readonly property var shown: {
        const words = search.text.toLowerCase().split(/\s+/);
        return entries.filter(e => words.every(w => e.words.includes(w)));
    }

    // ------------------------------------------------------------- data
    property var whenRead: null
    property bool stale: true
    function prepare(done: var): void {
        search.text = "";
        sure = false;
        list.currentIndex = 0;
        list.positionViewAtBeginning();
        if (!stale && !read.running)
            return done();
        whenRead = done;                    // copied a moment ago: wait for the new list
        read.running = true;
    }
    onOpened: thumbs.running = true
    FileView {
        path: (Quickshell.env("XDG_CACHE_HOME") || Quickshell.env("HOME") + "/.cache") + "/cliphist/db"
        preload: false                      // only watched, never read
        watchChanges: true
        printErrors: false
        onFileChanged: { menu.stale = true; settle.restart(); }
    }
    Timer { id: settle; interval: 250; onTriggered: if (!menu.visible) read.running = true; }
    Process {
        id: read
        running: true
        onStarted: menu.stale = false
        command: ["cliphist", "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                menu.entries = text.split("\n").filter(l => l.includes("\t")).map(menu.parse);
                list.currentIndex = 0;
                list.positionViewAtBeginning();
                if (menu.whenRead)
                    menu.whenRead();
                menu.whenRead = null;
            }
        }
    }
    function parse(line: string): var {
        const tab = line.indexOf("\t"), id = line.slice(0, tab), text = line.slice(tab + 1).trim();
        const entry = (icon, title, status, words) => ({ id: id, icon: icon, title: title, status: status, words: words.toLowerCase() });
        const image = /^\[\[ binary data (\S+ \S+) (\w+) (\d+)x(\d+) \]\]$/.exec(text);
        if (image)
            return entry(0xF02E9, Theme.tr("clipboard.image"), `${image[2].toUpperCase()} · ${image[3]}×${image[4]} · ${image[1]}`, "image " + image[2]);
        if (/^#([0-9a-f]{3}|[0-9a-f]{6}|[0-9a-f]{8})$/i.test(text))
            return entry(0xF0266, text, Theme.tr("clipboard.color"), text);
        if (/^((https?|ftp):\/\/|www\.)\S+$/.test(text))
            return entry(0xF0337, text, text.replace(/^\w+:\/\/(www\.)?|^www\./, "").split("/")[0], text);
        if (/^~?\/\S*$/.test(text))
            return entry(0xF024B, text, Theme.tr("clipboard.path"), text);
        return entry(0xF09A8, text.replace(/\s+/g, " "), "", text);
    }
    // CSS writes the alpha last (#rrggbbaa), Qt first
    function swatch(css: string): string {
        return css.length === 9 ? "#" + css.slice(7) + css.slice(1, 7) : css;
    }

    // Thumbnails: the first images, written next to the other runtime files (memory,
    // only readable by you) one by one, once the window is up. Old ones go away
    readonly property string dir: (Quickshell.env("XDG_RUNTIME_DIR") ?? "/tmp") + "/slate-clipboard/"
    property var ready: ({})
    Process {
        id: thumbs
        command: ["bash", "-c", `
            dir=$1; shift; mkdir -p -m 700 "$dir"
            for f in "$dir"*; do [[ " $* " == *" \${f##*/} "* ]] || rm -f "$f"; done
            for id; do
                [[ -s $dir$id ]] || printf '%s\\t' "$id" | cliphist decode >"$dir$id" && echo "$id"
            done`, "-", menu.dir,
            ...menu.entries.filter(e => e.icon === 0xF02E9).slice(0, 14).map(e => e.id)]
        stdout: SplitParser { onRead: id => { menu.ready = Object.assign({}, menu.ready, { [id]: true }); } }
    }

    // ---------------------------------------------------------- actions
    // Wayland only hands the clipboard to the focused window, so the paste waits until
    // the menu is gone and wl-copy (stays around to serve it) owns the selection
    function copy(entry: var, paste: bool): void {
        close();
        Quickshell.execDetached(["sh", "-c", `
            printf '%s\\t' "$1" | cliphist decode | wl-copy
            [ "$2" = 1 ] || exit 0
            sleep 0.15
            class=$(hyprctl activewindow -j | jq -r '.class // empty')
            [ -n "$class" ] || exit 0
            case "$class" in
                *kitty*|foot*|Alacritty|*wezterm*|*ghostty*|dropdown_terminal|claude_pad|popup-term) mods="CTRL SHIFT" ;;
                *) mods="CTRL" ;;
            esac
            hyprctl dispatch "hl.dsp.send_shortcut({mods = \\"$mods\\", key = \\"V\\"})" >/dev/null`,
            "-", entry.id, paste ? "1" : "0"]);
    }
    function remove(entry: var): void {
        const at = list.currentIndex;
        Quickshell.execDetached(["sh", "-c", "printf '%s\\t' \"$1\" | cliphist delete", "-", entry.id]);
        entries = entries.filter(e => e.id !== entry.id);
        list.currentIndex = Math.min(at, shown.length - 1);
    }
    function clear(): void {
        if (!sure) {
            sure = true;
            return;
        }
        Quickshell.execDetached(["cliphist", "wipe"]);
        entries = [];
        sure = false;
    }
    onKeyPressed: event => {
        const ctrl = event.modifiers & Qt.ControlModifier, n = shown.length;
        const step = by => { if (n) list.currentIndex = (list.currentIndex + by + n) % n; };
        event.accepted = true;
        if (event.key === Qt.Key_Down || event.key === Qt.Key_Tab || (ctrl && event.key === Qt.Key_J))
            step(1);
        else if (event.key === Qt.Key_Up || event.key === Qt.Key_Backtab || (ctrl && event.key === Qt.Key_K))
            step(-1);
        else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            if (n)
                copy(shown[list.currentIndex], !(event.modifiers & Qt.ShiftModifier));
        } else if (event.key === Qt.Key_Delete && n)
            remove(shown[list.currentIndex]);
        else
            event.accepted = false;
    }

    // ------------------------------------------------------------- view
    Field {
        id: search
        visible: menu.entries.length > 0
        width: parent.width
        centered: true
        placeholder: Theme.tr("clipboard.filter")
        onTextChanged: list.currentIndex = 0
        // the list's keys come first: the field would eat Tab, Enter and Delete
        input.Keys.onPressed: event => {
            const atEnd = input.cursorPosition === input.text.length && !input.selectedText;
            if ([Qt.Key_Tab, Qt.Key_Backtab, Qt.Key_Return, Qt.Key_Enter].includes(event.key) || (event.key === Qt.Key_Delete && atEnd))
                menu.keyPressed(event);
        }
    }
    Item { width: 1; height: 4 }
    ListView {
        id: list
        width: parent.width
        // exactly the first rows; without them the list would not have a height to build in
        height: menu.shown.slice(0, 7).reduce((sum, e) => sum + (e.status ? 48 : 38), 0)
        clip: true
        spacing: 0
        boundsBehavior: Flickable.StopAtBounds
        highlightMoveDuration: 0
        model: menu.shown
        delegate: Item {
            id: row
            required property var modelData
            required property int index
            readonly property bool hot: ListView.isCurrentItem
            width: list.width
            height: modelData.status ? 48 : 38
            Rectangle {
                anchors { fill: parent; bottomMargin: 2 }
                radius: 8
                color: row.hot ? Theme.steel : Theme.alpha(Theme.steel, 0)
                Behavior on color { ColorAnimation { duration: 150 } }
            }
            MouseArea {
                id: rowMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onPositionChanged: event => { if (menu.pointed(this, event)) list.currentIndex = row.index; }
                onClicked: event => menu.copy(row.modelData, !(event.modifiers & Qt.ShiftModifier))
            }
            Item {
                id: lead
                x: 6
                width: 40
                height: parent.height - 2
                Rectangle {
                    visible: row.modelData.icon === 0xF02E9
                    anchors.centerIn: parent
                    width: 40
                    height: 30
                    color: Theme.alpha(Theme.steel, 0.35)
                    Image {
                        anchors.fill: parent
                        source: menu.ready[row.modelData.id] ? `file://${menu.dir}${row.modelData.id}` : ""
                        sourceSize.width: 160
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        clip: true
                    }
                }
                Rectangle {
                    visible: row.modelData.icon === 0xF0266
                    anchors.centerIn: parent
                    width: 20
                    height: 20
                    radius: 10
                    color: visible ? menu.swatch(row.modelData.title) : "transparent"
                }
                Icon {
                    visible: ![0xF02E9, 0xF0266].includes(row.modelData.icon)
                    anchors.centerIn: parent
                    code: row.modelData.icon
                    color: Theme.accent
                }
            }
            Column {
                anchors { left: lead.right; leftMargin: 12; right: cross.left; rightMargin: 6; verticalCenter: lead.verticalCenter }
                Label {
                    width: parent.width
                    text: row.modelData.title.slice(0, 200)
                    elide: Text.ElideRight
                }
                Label {
                    visible: row.modelData.status
                    width: parent.width
                    text: row.modelData.status
                    size: 12
                    color: row.hot ? Theme.fgMuted : Theme.comment
                    elide: Text.ElideRight
                }
            }
            Rectangle {
                id: cross
                visible: row.hot
                anchors { right: parent.right; rightMargin: 8; verticalCenter: lead.verticalCenter }
                width: 26
                height: 24
                radius: 6
                color: crossMouse.containsMouse ? Theme.alpha(Theme.bg, 0.35) : "transparent"
                Icon {
                    anchors.centerIn: parent
                    code: 0xF0156
                    color: crossMouse.containsMouse ? Theme.red : Theme.fgMuted
                }
                MouseArea {
                    id: crossMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: menu.remove(row.modelData)
                }
            }
        }
    }
    Note {
        visible: !menu.shown.length
        topPadding: 18
        bottomPadding: 18
        text: Theme.tr(menu.entries.length ? "clipboard.no_match" : "clipboard.empty")
    }
    Item {
        width: parent.width
        height: 32
        Label {
            anchors { left: parent.left; leftMargin: 14; right: wipe.left; verticalCenter: parent.verticalCenter }
            text: Theme.tr("clipboard.footer")
            size: 12
            color: Theme.comment
            elide: Text.ElideRight
        }
        ActionButton {
            id: wipe
            visible: menu.entries.length > 0
            anchors { right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter }
            activeFocusOnTab: false
            text: Theme.glyph(0xF0A7A) + " " + Theme.tr(menu.sure ? "common.sure" : "common.clear")
            ink: Theme.comment
            danger: menu.sure
            onClicked: menu.clear()
        }
    }
}
