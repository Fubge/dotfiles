// Pet picker (claude-pad menu -> "Choose pet"): one card per bar pet, each playing
// its idle animations live. A click or Left / Right + Enter picks one
// (`claude-pad pet NAME`).
//
// The pictures are the frames the bar uses (~/.config/waybar/pet, drawn by
// ~/.local/lib/pet/pet.py): 40 x 20 art pixels, shown here at 4 px each.
import QtQuick
import Quickshell
import Quickshell.Io
import "../ui"

Popup {
    id: menu
    title: Theme.tr("pets.header")
    cardWidth: 340
    readonly property string home: Quickshell.env("HOME")
    readonly property string pets: home + "/.config/waybar/pet/"

    property var anims: ({})
    property var names: ({})
    property string current: "mochi"
    property int chosen: 0
    FileView { id: animFile; path: menu.pets + "anims.json"; blockAllReads: true; printErrors: false }
    FileView { id: petFile; path: menu.home + "/.local/state/claude-pad/pet"; blockAllReads: true; printErrors: false }
    onOpened: {
        animFile.reload();
        petFile.reload();
        const data = JSON.parse(animFile.text() || "{}");
        anims = data.anims ?? {};
        names = data.names ?? {};
        const kinds = Object.keys(anims);
        current = kinds.includes(petFile.text().trim()) ? petFile.text().trim() : "mochi";
        chosen = Math.max(0, kinds.indexOf(current));
    }

    function choose(kind: string): void {
        Quickshell.execDetached([home + "/.local/bin/claude-pad", "pet", kind]);
        close();
    }
    onKeyPressed: event => {
        const kinds = Object.keys(anims), n = kinds.length;
        event.accepted = true;
        if (event.key === Qt.Key_Left || event.key === Qt.Key_H)
            chosen = (chosen + n - 1) % n;
        else if (event.key === Qt.Key_Right || event.key === Qt.Key_L || event.key === Qt.Key_Tab)
            chosen = (chosen + 1) % n;
        else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space)
            choose(kinds[chosen]);
        else
            event.accepted = false;
    }

    // calm fidgets plus each pet's own tricks, and how often
    readonly property var acts: ({ rest: 3, blink: 3, breathe: 2, look: 2, wave: 2, hop: 2, wiggle: 1, happy: 1, yawn: 1,
                                   twinkle: 3, swish: 3, twitch: 2, nibble: 3, flop: 2, thump: 2 })
    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        topPadding: 6
        spacing: 8
        Repeater {
            model: Object.keys(menu.anims)
            Rectangle {
                id: pet
                required property string modelData
                required property int index
                readonly property bool hot: menu.chosen === index
                readonly property bool current: menu.current === modelData
                width: 98
                height: 108
                radius: 12
                color: Theme.alpha(Theme.steel, hot ? 0.35 : 0.18)
                border { width: 1; color: current ? Theme.alpha(Theme.accent, 0.8) : "transparent" }
                onHotChanged: if (hot) hop.restart()

                property var queue: []
                property string last: ""
                property string frame: ""
                function step(): void {
                    if (!queue.length) {
                        const have = menu.anims[modelData];
                        const options = Object.keys(menu.acts).filter(a => have[a] && a !== last);
                        let dice = Math.random() * options.reduce((sum, a) => sum + menu.acts[a], 0);
                        last = options.find(a => (dice -= menu.acts[a]) < 0) ?? "rest";
                        queue = last === "rest" ? [[have.rest[0][0], 600 + Math.random() * 1200]] : have[last].slice();
                    }
                    const [name, ms] = queue.shift();
                    frame = name;
                    beat.interval = ms;
                    beat.start();
                }
                Timer { id: beat; onTriggered: if (menu.visible) pet.step() }
                function hello(): void {        // every opening starts with a wave
                    queue = (menu.anims[modelData].wave ?? []).slice();
                    step();
                }
                Component.onCompleted: hello()
                Connections {
                    target: menu
                    function onVisibleChanged(): void { if (menu.visible) pet.hello(); }
                }

                Item {
                    id: stage               // art columns 0-18, rows 1-18
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 8
                    width: 76
                    height: 72
                    clip: true
                    Image {
                        y: -4
                        width: 160
                        height: 80
                        smooth: false
                        source: pet.frame ? `file://${menu.pets}frames/${pet.frame}@2.png` : ""
                    }
                    SequentialAnimation {
                        id: hop
                        NumberAnimation { target: stage; property: "y"; to: 3; duration: 120; easing.type: Easing.OutQuad }
                        NumberAnimation { target: stage; property: "y"; to: 8; duration: 180; easing.type: Easing.OutBounce }
                    }
                }
                Label {
                    anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 6 }
                    text: menu.names[pet.modelData] ?? pet.modelData
                    size: 13
                    color: pet.hot || pet.current ? Theme.accent : Theme.fgMuted
                }
                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onPositionChanged: event => { if (menu.pointed(this, event)) menu.chosen = pet.index; }
                    onClicked: menu.choose(pet.modelData)
                }
            }
        }
    }
}
