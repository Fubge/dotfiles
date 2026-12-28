//@ pragma UseQApplication
//@ pragma Env QT_QUICK_BACKEND=software
//@ pragma IconTheme Papirus-Dark
// The slate shell: all menus in one process (Quickshell, QML).
//
//   qs -c slate                          start it (login: hypr/vars.lua M.background)
//   popup-cmd power-popup toggle         open a menu, from key binds and bar clicks
//
// ui/     shared parts: Theme (colors, texts), Popup (the frame), rows, buttons
// menus/  one file per menu, each a Popup with the name popup-cmd uses
//
// `chezmoi apply` restarts it when one of these files changed.
//
// Drawn by the CPU on purpose: a menu is up ~13 ms after the key press. Quickshell
// makes a new window for every opening, and on the GPU that means a new device each
// time (Vulkan ~45 ms, OpenGL ~60). Small menus animate just as smoothly this way,
// but shaders and effects (blur, shadows, masks) do not exist.
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import "menus"
import "menus/notifications"
import "ui"

ShellRoot {
    id: shell

    // One entry per menu. All windows exist from the start and are only shown
    // and hidden, so a menu opens without building anything
    readonly property var menus: ({
        "power-popup": power,
        "sound-popup": sound,
        "brightness-popup": brightness,
        "wifi-popup": wifi,
        "bluetooth-popup": bluetooth,
        "session-popup": session,
        "clipboard-popup": clipboard,
        "list-menu-popup": list,
        "pet-picker": pets,
        "control-center": control,
        "task-popup": task,
        "timer-popup": timer,
        "calendar-popup": calendar,
        "event-popup": event,
        "system-menu": system,
        "launcher": launcher,
        "web-prompt": web,
        "claude-prompt": claude,
        "wallpaper-menu": wallpaper,
        "keybinds": keybinds,
        "notification-center": center,
    })

    PowerMenu { id: power }
    SoundMenu { id: sound }
    BrightnessMenu { id: brightness }
    WifiMenu { id: wifi }
    BluetoothMenu { id: bluetooth }
    SessionMenu { id: session }
    ClipboardMenu { id: clipboard }
    ListMenu { id: list }
    PetPicker { id: pets }
    ControlCenter { id: control; sound: sound; light: brightness; wifi: wifi; bluetooth: bluetooth }
    TaskMenu { id: task }
    TimerMenu { id: timer }
    CalendarData { id: calendarData }
    // the two lead into each other: --back says where Escape and saving go
    CalendarMenu {
        id: calendar
        calendar: calendarData
        onCreate: day => shell.run(`event-popup show --center --back --date ${day}`)
        onEdit: what => shell.run(`event-popup show --center --back --edit ${what.uid} ${what.at}`)
    }
    EventMenu {
        id: event
        calendar: calendarData
        onFinished: day => shell.run(`calendar-popup show --center --date ${day}`)
    }
    SystemMenu { id: system; onLaunch: line => shell.run(line) }
    Launcher { id: launcher }
    PromptMenu { id: web; claude: false }
    PromptMenu { id: claude; claude: true }
    WallpaperMenu { id: wallpaper }
    KeybindsMenu { id: keybinds }
    // the notification daemon: cards top right, the list behind the bell in the bar
    Backend { id: daemon; name: "notifications"; environment: ({ SLATE_ACCENT: String(Theme.accent) }) }
    Toasts { daemon: daemon }
    NotificationCenter { id: center; daemon: daemon }
    // volume and brightness keys (~/.local/bin/osd)
    Osd { id: osd; sound: sound; light: brightness; onClicked: menu => shell.run(menu + " show --center") }
    TimerBadge { menu: timer; onClicked: shell.run("timer-popup toggle --center") }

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

    // One menu at a time, also next to the volume mixer and the terminals that pop up from
    // the bar (the other way round: layer.opened in hypr/rules.lua)
    Connections {
        target: Hyprland
        function onRawEvent(event: HyprlandEvent): void {
            if (event.name === "openwindow" && ["org.pulseaudio.pavucontrol", "popup-term"].includes(event.parse(4)[2]))
                shell.closeAll();
            // another window got the focus (a key bind), or the workspace changed
            else if (event.name === "activewindowv2" && event.data && event.data !== shell.lastWindow) {
                // the first event after the start only tells which window it is
                const known = shell.lastWindow !== "";
                shell.lastWindow = event.data;
                if (known)
                    shell.closeAll();
            } else if (event.name === "workspacev2")
                shell.closeAll();
        }
    }
    property string lastWindow: ""

    function closeAll(): void {
        for (const menu of Object.values(menus))
            menu.close();
    }

    function run(line: string): void {
        const [name, command, ...options] = line.trim().split(/\s+/);
        if (name === "shell" && command === "click") {  // hypr/rules.lua: a click somewhere
            for (const menu of Object.values(menus))
                // the click that opened a menu (a double click in the calendar) is
                // reported a moment after it
                if (Date.now() - menu.shownAt > 200 && !menu.contains(Number(options[0]), Number(options[1])))
                    menu.close();
            return;
        }
        if (name === "osd-pill")
            return osd.run(command, options[0]);
        const menu = menus[name];
        if (!menu)
            return;
        if (command === "hide" || (command === "toggle" && menu.visible)) {
            menu.close();
            return;
        }
        if (!["show", "toggle", "request"].includes(command))
            return;
        for (const other of Object.values(menus))     // one menu at a time
            if (other !== menu)
                other.close();
        menu.options = options;
        const at = options.indexOf("--x");
        if (command === "request")                      // ListMenu
            menu.request(options[0]);
        else if (at >= 0)
            menu.openAt(Number(options[at + 1]));
        else
            menu.open(options.includes("--center"), options.includes("--from-menu"));
    }
}
