// A helper process without a window (~/.local/lib/popup/NAME-backend.py) that
// does the D-Bus work of a menu. It prints one JSON object per line: {"state": ...}
// is what the menu shows, everything else arrives as message(). send() goes to its
// standard input the same way. It ends with the shell and is started again if it dies.
import QtQuick
import Quickshell
import Quickshell.Io

Process {
    id: backend
    required property string name
    property var state: ({})
    signal message(var data)

    function send(data: var): void { write(JSON.stringify(data) + "\n"); }

    running: true
    stdinEnabled: true
    command: ["python3", Quickshell.env("HOME") + "/.local/lib/popup/" + name + "-backend.py"]
    stdout: SplitParser {
        onRead: line => {
            const data = JSON.parse(line);
            if (data.state)
                backend.state = data.state;
            else
                backend.message(data);
        }
    }
    onExited: again.start()
    readonly property Timer again: Timer { interval: 2000; onTriggered: backend.running = true }
}
