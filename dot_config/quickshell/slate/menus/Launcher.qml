// App launcher (SUPER+Space): a small grid of icons, the most used apps first. Typing
// filters by name and by what an app is ("browser"); text that matches nothing is
// searched on the web.
//
// Keys: arrows / Tab move, Enter opens, Escape closes. How often each app was opened
// is kept in ~/.local/state/slate/launcher.json.
import QtQuick
import Quickshell
import Quickshell.Io
import "../ui"

Popup {
    id: menu
    title: "Apps"
    titled: false
    cardWidth: Theme.launcherWidth
    topAt: Theme.launcherTop
    padding: 18
    spacing: 16
    firstFocus: search.input

    // -------------------------------------------------------------- apps
    property var counts: ({})               // app id -> times opened
    readonly property string home: Quickshell.env("HOME")
    FileView {
        id: store
        path: (Quickshell.env("XDG_STATE_HOME") || menu.home + "/.local/state") + "/slate/launcher.json"
        printErrors: false
        onLoaded: menu.counts = JSON.parse(text() || "{}")
    }
    // sorted once whenever an app was installed or opened, not on every key
    readonly property var apps: DesktopEntries.applications.values.filter(a => !a.noDisplay)
        .map(a => ({ entry: a, name: a.name.toLowerCase(), more: (a.genericName + " " + a.keywords.join(" ")).toLowerCase(), count: counts[a.id] ?? 0 }))
        .sort((a, b) => b.count - a.count || a.name.localeCompare(b.name))
    readonly property var shown: {
        const words = search.text.toLowerCase().trim().split(/\s+/).filter(w => w);
        if (!words.length)
            return apps;
        // 0: the name starts with it, 1: one of its words does, 2: in the name, 3, 4: what it is
        const rank = app => {
            let worst = 0;
            for (const w of words) {
                const at = app.name.indexOf(w);
                const r = at === 0 ? 0 : at > 0 && /[\s\-(]/.test(app.name[at - 1]) ? 1 : at > 0 ? 2
                    : app.more.split(/[\s;]+/).some(m => m.startsWith(w)) ? 3 : w.length > 2 && app.more.includes(w) ? 4 : 9;
                worst = Math.max(worst, r);
            }
            return worst;
        };
        return apps.map(a => ({ a: a, r: rank(a) })).filter(x => x.r < 9).sort((x, y) => x.r - y.r).map(x => x.a);
    }

    function launch(app: var): void {
        close();
        // through uwsm: every app in a scope of its own, not a child of the shell
        Quickshell.execDetached(["uwsm-app", "--", app.entry.id + ".desktop"]);
        const next = Object.assign({}, counts);
        next[app.entry.id] = (next[app.entry.id] ?? 0) + 1;
        counts = next;
        store.setText(JSON.stringify(next));
    }
    function web(): void {
        close();
        Quickshell.execDetached([home + "/.local/bin/websearch", search.text.trim()]);
    }

    function prepare(done: var): void {
        search.text = "";
        grid.currentIndex = 0;
        grid.positionViewAtBeginning();
        done();
    }
    onKeyPressed: event => {
        const n = shown.length, at = grid.currentIndex;
        const go = to => { if (n) grid.currentIndex = Math.max(0, Math.min(n - 1, to)); };
        event.accepted = true;
        switch (event.key) {
        case Qt.Key_Right: go(at + 1); break;
        case Qt.Key_Left: go(at - 1); break;
        case Qt.Key_Down: go(at + 6); break;
        case Qt.Key_Up: go(at - 6); break;
        case Qt.Key_Tab: if (n) grid.currentIndex = (at + 1) % n; break;
        case Qt.Key_Backtab: if (n) grid.currentIndex = (at - 1 + n) % n; break;
        case Qt.Key_Return: case Qt.Key_Enter:
            if (n)
                launch(shown[at]);
            else if (search.text.trim())
                web();
            break;
        default: event.accepted = false;
        }
    }

    // -------------------------------------------------------------- view
    SearchPill {
        id: search
        menu: menu
        width: 380
        size: 16
        placeholder: Theme.tr("prompt.launcher")
        onTextChanged: { grid.currentIndex = 0; grid.positionViewAtBeginning(); }
    }
    GridView {
        id: grid
        width: parent.width
        height: 2 * cellHeight
        cellWidth: Math.floor(width / 6)
        cellHeight: 108
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        highlightMoveDuration: 0
        cacheBuffer: 2000
        model: menu.shown
        delegate: Item {
            id: tile
            required property var modelData
            required property int index
            readonly property bool hot: GridView.isCurrentItem
            width: grid.cellWidth
            height: grid.cellHeight
            onHotChanged: if (hot && menu.visible) hop.restart()
            Rectangle {
                anchors { fill: parent; margins: 2 }
                radius: 12
                color: Theme.alpha(Theme.steel, tile.hot ? 0.35 : 0)
                Behavior on color { ColorAnimation { duration: 120 } }
            }
            Image {
                id: icon
                anchors.horizontalCenter: parent.horizontalCenter
                y: 14
                width: 48
                height: 48
                sourceSize: Qt.size(96, 96)
                asynchronous: true
                source: Quickshell.iconPath(tile.modelData.entry.icon, "application-x-executable")
                SequentialAnimation {
                    id: hop
                    NumberAnimation { target: icon; property: "y"; to: 9; duration: 90; easing.type: Easing.OutQuad }
                    NumberAnimation { target: icon; property: "y"; to: 14; duration: 200; easing.type: Easing.OutBounce }
                }
            }
            Label {
                x: 6
                y: 72
                width: parent.width - 12
                horizontalAlignment: Text.AlignHCenter
                text: tile.modelData.entry.name
                font.family: Theme.fontUi
                size: 13
                color: tile.hot ? Theme.accent : Theme.fg
                elide: Text.ElideRight
            }
            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onPositionChanged: event => { if (menu.pointed(this, event)) grid.currentIndex = tile.index; }
                onClicked: menu.launch(tile.modelData)
            }
        }
        // no app: Enter searches the web
        Column {
            anchors.centerIn: parent
            visible: !menu.shown.length
            spacing: 10
            onVisibleChanged: if (visible) globe.wiggle()
            Icon { id: globe; anchors.horizontalCenter: parent.horizontalCenter; code: 0xF059F; size: 44; color: Theme.accent }
            Label { width: 520; horizontalAlignment: Text.AlignHCenter; text: "„" + search.text.trim() + "“"; font.family: Theme.fontUi; size: 17; font.weight: Font.Bold; elide: Text.ElideRight }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 6
                Keycap { text: "Enter" }
                Label { height: 18; text: Theme.tr("launcher.web"); font.family: Theme.fontUi; size: 13; color: Theme.fgMuted }
            }
        }
    }
    Hint { text: Theme.tr("prompt.launcher_hint") }
}
