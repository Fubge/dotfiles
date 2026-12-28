// One line to type into, at the same height as the launcher. Two of them exist:
//   web-prompt      SUPER+Return: search the web (~/.local/bin/websearch)
//   claude-prompt   SUPER+SHIFT+C (claude-pad ask): the text goes into the running Claude
//                   session. Claude's last answer stands above it, so this is also the
//                   reply box. Ctrl+Enter asks in the background
import QtQuick
import Quickshell
import Quickshell.Io
import "../ui"

Popup {
    id: menu
    required property bool claude
    title: claude ? "Claude" : "Web"
    titled: false
    cardWidth: Theme.promptWidth
    topAt: Theme.launcherTop
    padding: 20
    spacing: 12
    firstFocus: field.input

    readonly property string bin: Quickshell.env("HOME") + "/.local/bin/"
    readonly property string run: (Quickshell.env("XDG_RUNTIME_DIR") ?? "/tmp") + "/claude-pad/"
    property string answer: ""
    FileView { id: last; path: menu.claude ? menu.run + "last" : ""; blockAllReads: true; printErrors: false }
    FileView { id: status; path: menu.claude ? menu.run + "state" : ""; blockAllReads: true; printErrors: false }

    function prepare(done: var): void {
        field.text = "";
        if (claude) {
            last.reload();
            status.reload();
            answer = ["done", "waiting", "idle"].includes(status.text().trim()) ? last.text().trim() : "";
        }
        done();
    }
    onKeyPressed: event => {
        if (event.key !== Qt.Key_Return && event.key !== Qt.Key_Enter)
            return;
        event.accepted = true;
        const text = field.text.trim(), hidden = event.modifiers & Qt.ControlModifier;
        if (!text) {
            no.restart();
            return;
        }
        close();
        Quickshell.execDetached(claude ? [bin + "claude-pad", hidden ? "send-hidden" : "send", text] : [bin + "websearch", text]);
    }

    Label {
        visible: menu.answer
        width: parent.width
        leftPadding: 6
        rightPadding: 6
        horizontalAlignment: Text.AlignHCenter
        text: menu.answer
        size: 14
        color: Theme.fgMuted
        wrapMode: Text.WordWrap
        maximumLineCount: 8
        elide: Text.ElideRight
    }
    Item {
        width: parent.width
        height: field.height
        SearchPill {
            id: field
            anchors.horizontalCenter: undefined
            menu: menu
            width: parent.width
            code: menu.claude ? 0xF06A9 : 0xF059F
            placeholder: Theme.tr(menu.claude ? "prompt.claude" : "prompt.web")
        }
        Shake { id: no; target: field }
    }
    Hint { text: Theme.tr(menu.claude ? "prompt.claude_hint" : "prompt.web_hint") }
}
