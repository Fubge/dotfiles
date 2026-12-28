// Wallpaper picker (SUPER+W): previews of ~/Pictures/Wallpapers, typing filters.
// Enter = desktop, Shift+Enter = login screen, Ctrl+Enter = both. The first tile is
// shuffle: another one every 30 min. ~/.local/bin/wallpaper lists the images (and makes
// the previews) and does the work.
import QtQuick
import Quickshell
import Quickshell.Io
import "../ui"

Popup {
    id: menu
    title: Theme.tr("sys.wallpaper")
    titled: false
    cardWidth: Math.min(Theme.overlayWidth, (screen?.width ?? 2000) - 2 * Theme.edge)
    cardAlpha: 1                            // the round corners of the previews are painted in this color
    radius: Theme.rounding * 2
    topAt: Theme.overlayTop
    padding: 24
    spacing: 18
    firstFocus: search.input

    readonly property string script: Quickshell.env("HOME") + "/.local/bin/wallpaper"
    property var images: []                 // {file, thumb, name}
    property string mode: ""
    property string desktop: ""             // the images in use
    property string login: ""
    readonly property var shown: {
        const words = search.text.toLowerCase().split(/\s+/);
        return [{ shuffle: true, name: Theme.tr("wallpaper.shuffle"), file: "", thumb: "" }, ...images]
            .filter(i => words.every(w => i.name.toLowerCase().includes(w)));
    }

    // "image FILE THUMB" for each as soon as its preview exists, "mode shuffle", "desktop FILE", ...
    property var found: []
    Process {
        id: list
        running: true
        command: [menu.script, "list"]
        onStarted: menu.found = []
        stdout: SplitParser {
            onRead: line => {
                const [kind, file, thumb] = line.split("\t");
                if (kind !== "image") {
                    menu[kind] = file;
                    return;
                }
                menu.found.push({ file: file, thumb: thumb, name: file.replace(/^.*\/|\.\w+$/g, "") });
                // while the first previews are being made: show what is there
                if (menu.images.length < menu.found.length)
                    menu.images = [...menu.found];
            }
        }
        onExited: if (JSON.stringify(menu.images) !== JSON.stringify(menu.found)) menu.images = menu.found
    }
    function prepare(done: var): void {
        search.text = "";
        done();
        list.running = true;
    }
    onOpened: {
        // start on the one in use
        const at = mode === "shuffle" ? 0 : shown.findIndex(i => i.file && i.file === desktop);
        grid.currentIndex = Math.max(0, at);
        grid.positionViewAtIndex(grid.currentIndex, GridView.Contain);
    }

    function use(image: var, where: string): void {
        close();
        Quickshell.execDetached(image.shuffle ? [script, "shuffle"] : [script, where, image.file]);
    }
    onKeyPressed: event => {
        const n = shown.length, at = grid.currentIndex;
        const go = to => { if (n) grid.currentIndex = Math.max(0, Math.min(n - 1, to)); };
        event.accepted = true;
        switch (event.key) {
        case Qt.Key_Right: go(at + 1); break;
        case Qt.Key_Left: go(at - 1); break;
        case Qt.Key_Down: go(at + 4); break;
        case Qt.Key_Up: go(at - 4); break;
        case Qt.Key_Tab: if (n) grid.currentIndex = (at + 1) % n; break;
        case Qt.Key_Backtab: if (n) grid.currentIndex = (at - 1 + n) % n; break;
        case Qt.Key_Return: case Qt.Key_Enter:
            if (n)
                use(shown[at], event.modifiers & Qt.ShiftModifier ? "login" : event.modifiers & Qt.ControlModifier ? "both" : "set");
            break;
        default: event.accepted = false;
        }
    }

    SearchPill {
        id: search
        menu: menu
        width: 460
        placeholder: Theme.tr("prompt.wallpaper")
        onTextChanged: { grid.currentIndex = 0; grid.positionViewAtBeginning(); }
    }
    GridView {
        id: grid
        width: parent.width
        height: 580
        cellWidth: Math.floor(width / 4)
        cellHeight: 226
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        highlightMoveDuration: 160
        model: menu.shown
        delegate: Item {
            id: tile
            required property var modelData
            required property int index
            readonly property bool hot: GridView.isCurrentItem
            width: grid.cellWidth
            height: grid.cellHeight
            Item {
                id: frame
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 8 }
                height: Math.round(width * 0.625)
                Rectangle {
                    anchors.fill: parent
                    radius: 12
                    color: Theme.bgAlt
                    Icon {
                        id: dice
                        visible: !tile.modelData.thumb
                        anchors.centerIn: parent
                        code: 0xF049D
                        size: 56
                        color: Theme.accent
                    }
                }
                Image {
                    anchors.fill: parent
                    source: tile.modelData.thumb ? "file://" + tile.modelData.thumb : ""
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    clip: true
                }
                // No masks without the GPU: a thick frame in the card's color covers the
                // corners, a thin orange one marks the chosen image
                Rectangle { anchors { fill: parent; margins: -8 } radius: 20; color: "transparent"; border { width: 8; color: Theme.bg } }
                Rectangle {
                    anchors { fill: parent; margins: tile.hot ? -4 : 0 }
                    radius: 14
                    color: "transparent"
                    border { width: tile.hot ? 3 : 0; color: Theme.accent }
                    Behavior on anchors.margins { NumberAnimation { duration: 160; easing.type: Easing.OutBack } }
                }
                Row {                       // in use: on the desktop, on the login screen
                    anchors { right: parent.right; top: parent.top; margins: 8 }
                    spacing: 6
                    Repeater {
                        model: [tile.modelData.shuffle ? menu.mode === "shuffle" : tile.modelData.file === menu.desktop, !tile.modelData.shuffle && tile.modelData.file === menu.login]
                        Rectangle {
                            required property var modelData
                            required property int index
                            visible: modelData
                            width: 28
                            height: 28
                            radius: 14
                            color: Theme.accent
                            Icon { anchors.centerIn: parent; code: parent.index ? 0xF033E : tile.modelData.shuffle ? 0xF012C : 0xF0379; size: 15; font.family: Theme.fontIcon; color: Theme.bg }
                        }
                    }
                }
            }
            onHotChanged: if (hot) dice.wiggle()
            Label {
                anchors { left: frame.left; right: frame.right; top: frame.bottom; topMargin: 8 }
                horizontalAlignment: Text.AlignHCenter
                text: tile.modelData.name
                font.family: Theme.fontUi
                size: 14
                color: tile.hot ? Theme.accent : Theme.fgMuted
                elide: Text.ElideRight
            }
            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onPositionChanged: event => { if (menu.pointed(this, event)) grid.currentIndex = tile.index; }
                onClicked: event => menu.use(tile.modelData, event.modifiers & Qt.ShiftModifier ? "login" : event.modifiers & Qt.ControlModifier ? "both" : "set")
            }
        }
    }
    Hint { text: Theme.tr("prompt.wallpaper_hint") }
}
