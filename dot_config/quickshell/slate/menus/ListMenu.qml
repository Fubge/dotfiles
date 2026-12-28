// The small right click menus (Claude, music): a list to pick one line from.
// Scripts use it through ~/.local/bin/list-menu, which sends "request PID":
//
//   $XDG_RUNTIME_DIR/list-menu.PID.req     title (TAB info line), search hint,
//                                          key=value options, then the rows
//   $XDG_RUNTIME_DIR/list-menu.PID.reply   FIFO for the answer: the index of the
//                                          chosen row, or an empty line (cancelled)
//
// A new request while a menu is open cancels that one; with the same title it only
// closes it (a second click on the same bar icon). Typing filters.
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import "../ui"

Popup {
    id: menu
    title: ""
    readonly property string run: Quickshell.env("XDG_RUNTIME_DIR") ?? "/tmp"
    property string client: ""              // who waits for an answer
    property string info: ""
    property string hint: ""
    property var rows: []
    property var marked: []                 // rows in orange (the current one)
    property bool searchable: false
    property string query: ""
    property int chosen: 0                  // index in `rows`
    property real lastX: -1
    readonly property var shown: {
        const words = query.toLowerCase().split(/\s+/);
        return rows.map((text, i) => i).filter(i => words.every(w => rows[i].toLowerCase().includes(w)));
    }
    onShownChanged: if (shown.length && !shown.includes(chosen)) chosen = shown[0]

    FileView { id: file; blockAllReads: true; printErrors: false }

    function request(pid: string): void {
        file.path = `${run}/list-menu.${pid}.req`;
        const [head, placeholder, opts, ...lines] = file.text().split("\n");
        if (opts === undefined)
            return reply(pid, "");
        const [name, extra] = head.split("\t");
        const again = name === title && visible;
        close();                                        // cancels the open one
        if (again)
            return reply(pid, "");

        const o = {};
        for (const option of opts.split(" "))
            o[option.split("=")[0]] = option.split("=")[1];
        while (lines.length && !lines[lines.length - 1])
            lines.pop();
        query = "";
        search.text = "";
        rows = lines;
        title = name;
        info = extra ?? "";
        hint = placeholder;
        marked = (o.active ?? "").split(",").filter(n => n).map(Number);
        chosen = Math.min(Number(o.selected || 0), rows.length - 1);
        searchable = o.compact !== "1" && rows.length >= 8;
        cardWidth = Number(o.width) || Math.min(420, Math.max(260, Math.max(...rows.map(r => r.length)) * 10 + 90));
        firstFocus = searchable ? search.input : null;
        list.contentY = 0;
        client = pid;
        if (o.bar !== "1")
            open(true, false);
        else if (o.same === "1" && lastX >= 0)
            openAt(lastX);
        else if (o.at)
            openAt((Hyprland.focusedMonitor?.width ?? 0) / (Hyprland.focusedMonitor?.scale ?? 1) / 2 + Number(o.at));
        else
            open(false, false);
    }
    onOpened: if (!centered) lastX = cursorX

    // only into the client's FIFO: without one it is gone, and > would leave a file
    function reply(pid: string, text: string): void {
        Quickshell.execDetached(["sh", "-c", '[ -p "$1" ] && echo "$2" >"$1"', "-", `${run}/list-menu.${pid}.reply`, text]);
    }
    function answer(index: int): void {
        if (!client)
            return;
        reply(client, String(index));
        client = "";
        close();
    }
    onVisibleChanged: if (!visible && client) {         // Escape, a click elsewhere, replaced
        reply(client, "");
        client = "";
    }

    function move(step: int): void {
        if (!shown.length)
            return;
        chosen = shown[(shown.indexOf(chosen) + step + shown.length) % shown.length];
        const y = shown.indexOf(chosen) * 38;
        list.contentY = Math.max(Math.min(list.contentY, y), y + 36 - list.height);
    }
    onKeyPressed: event => {
        const ctrl = event.modifiers & Qt.ControlModifier;
        event.accepted = true;
        if (event.key === Qt.Key_Down || event.key === Qt.Key_Tab || (ctrl && event.key === Qt.Key_J))
            move(1);
        else if (event.key === Qt.Key_Up || event.key === Qt.Key_Backtab || (ctrl && event.key === Qt.Key_K))
            move(-1);
        else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            if (shown.includes(chosen))
                answer(chosen);
        } else if (!searchable && event.key === Qt.Key_Backspace)       // no field, typing still filters
            query = query.slice(0, -1);
        else if (!searchable && !ctrl && event.text >= " ")
            query += event.text;
        else
            event.accepted = false;
    }

    Label {
        visible: menu.info
        width: parent.width
        leftPadding: 14
        rightPadding: 14
        bottomPadding: 6
        horizontalAlignment: Text.AlignHCenter
        text: menu.info
        size: 13
        color: Theme.comment
        elide: Text.ElideRight
    }
    Field {
        id: search
        visible: menu.searchable
        width: parent.width
        centered: true
        placeholder: menu.hint
        onTextChanged: menu.query = text
    }
    ScrollList {
        id: list
        maxHeight: 10 * 38 - 2
        Repeater {
            model: menu.shown
            Rectangle {
                id: row
                required property int modelData
                // "ICON  text": a Nerd Font glyph gets its own column
                readonly property string line: menu.rows[modelData] ?? ""
                readonly property int glyphCode: line.codePointAt(0) ?? 0
                readonly property bool hasIcon: glyphCode >= 0xE000 && /^..?  /.test(line)
                readonly property bool hot: menu.chosen === modelData
                width: parent.width
                height: 36
                radius: 8
                color: hot ? Theme.steel : Theme.alpha(Theme.steel, 0)
                Behavior on color { ColorAnimation { duration: 150 } }
                onHotChanged: if (hot) glyph.wiggle()
                Icon {
                    id: glyph
                    visible: row.hasIcon
                    code: row.hasIcon ? row.glyphCode : 32
                    x: 14
                    width: 20
                    anchors.verticalCenter: parent.verticalCenter
                    color: Theme.accent
                }
                Label {
                    anchors { left: parent.left; leftMargin: row.hasIcon ? 46 : 14; right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                    text: row.hasIcon ? row.line.replace(/^..?  /, "") : row.line
                    color: menu.marked.includes(row.modelData) ? Theme.accent : Theme.fg
                    elide: Text.ElideRight
                }
                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onPositionChanged: event => { if (menu.pointed(this, event)) menu.chosen = row.modelData; }
                    onClicked: menu.answer(row.modelData)
                }
            }
        }
    }
}
