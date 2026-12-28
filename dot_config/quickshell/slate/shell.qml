//@ pragma UseQApplication
//@ pragma Env QSG_RHI_BACKEND=vulkan
// The slate shell: all menus in one process (Quickshell, QML).
//
//   qs -c slate                          start it (login: hypr/vars.lua M.background)
//   popup-cmd power-popup toggle         open a menu, same commands as the GTK popups
//
// ui/     shared parts: Theme (colors, texts), Popup (the frame), rows, buttons
// menus/  one file per menu, each a Popup with the name popup-cmd uses
//
// Quickshell reloads by itself when one of these files changes. Vulkan: a menu is
// up ~40 ms after the key press, with OpenGL it took ~60.
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import "menus"

ShellRoot {
    id: shell

    // One entry per menu. All windows exist from the start and are only shown
    // and hidden, so a menu opens without building anything
    readonly property var menus: ({ "power-popup": power })

    PowerMenu { id: power }

    // ~/.local/bin/popup-cmd writes "power-popup toggle --center" into this FIFO
    // (~5 ms; starting `qs ipc call` takes longer). Opened read-write: a writer
    // always exists, so the reader never sees the end of the file.
    Process {
        running: true
        command: ["bash", "-c", `
            dir=\${XDG_RUNTIME_DIR:-/tmp}/popup-cmd; mkdir -p "$dir"
            rm -f "$dir/shell.fifo"; mkfifo -m 600 "$dir/shell.fifo"
            echo "$1" >"$dir/shell.pid"
            exec cat <>"$dir/shell.fifo"`,
            "shell-commands", String(Quickshell.processId)]
        stdout: SplitParser {
            onRead: line => shell.run(line)
        }
    }

    // For testing: qs -c slate ipc call shell run "power-popup show --center"
    IpcHandler {
        target: "shell"
        function run(line: string): void { shell.run(line); }
    }

    // One menu at a time, also next to the GTK popups that have not moved here yet
    // (the other way round: layer.opened in hypr/rules.lua)
    Connections {
        target: Hyprland
        function onRawEvent(event: HyprlandEvent): void {
            if (event.name === "openwindow" && event.parse(4)[2].startsWith("popup."))
                for (const menu of Object.values(shell.menus))
                    menu.close();
        }
    }

    function run(line: string): void {
        const [name, command, ...options] = line.trim().split(/\s+/);
        const menu = menus[name];
        if (!menu)
            return;
        if (command === "hide" || (command === "toggle" && menu.visible)) {
            menu.close();
            return;
        }
        if (command !== "show" && command !== "toggle")
            return;
        for (const other of Object.values(menus))     // one menu at a time
            if (other !== menu)
                other.close();
        menu.open(options.includes("--center"), options.includes("--from-menu"));
    }
}
