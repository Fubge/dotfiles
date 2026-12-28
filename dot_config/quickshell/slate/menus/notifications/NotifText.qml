// The inside of a notification, for the cards and the center: icon, app, age and an x;
// summary and body; a picture on the right
import QtQuick
import "../../ui"

Column {
    id: root
    required property var item
    required property real now
    property bool hot: false                // the mouse is over the card: the x shows
    property bool fresh: false              // an orange dot: new since the last look
    property int bodyLines: 4
    property bool typing: false             // the summary types itself
    signal closed

    readonly property string age: {
        const minutes = Math.floor((now - item.time * 1000) / 60000);
        return minutes < 1 ? Theme.tr("cal.now") : minutes < 60 ? minutes + " min" : minutes < 1440 ? Math.floor(minutes / 60) + " h"
            : Qt.formatDate(new Date(item.time * 1000), "dd.MM.");
    }
    readonly property bool critical: item.urgency === 2
    function begin(): void { summary.restart(); icon.wiggle(); }
    function wiggle(): void { icon.wiggle(); }

    spacing: 8
    Item {
        width: parent.width
        height: 24
        NotifIcon { id: icon; item: root.item }
        Row {
            anchors { left: icon.right; leftMargin: 8; verticalCenter: parent.verticalCenter }
            spacing: 5
            Label { text: root.item.app; size: 12; font.weight: Font.DemiBold; color: root.critical ? Theme.red : Theme.fgMuted; width: Math.min(implicitWidth, root.width - 130); elide: Text.ElideRight }
            Label { text: "· " + root.age; size: 12; color: Theme.comment }
            Rectangle { visible: root.fresh; anchors.verticalCenter: parent.verticalCenter; width: 6; height: 6; radius: 3; color: Theme.accent }
        }
        Rectangle {
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            width: 22
            height: 22
            radius: 11
            opacity: root.hot || cross.containsMouse ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 160 } }
            color: Theme.alpha(Theme.steel, cross.containsMouse ? 0.5 : 0)
            Icon { anchors.centerIn: parent; code: 0xF0156; size: 13; font.family: Theme.fontIcon; color: cross.containsMouse ? Theme.fg : Theme.comment }
            MouseArea { id: cross; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.closed() }
        }
    }
    Item {
        visible: root.item.summary || root.item.body || root.item.image
        width: parent.width
        height: Math.max(words.height, picture.visible ? 48 : 0)
        Column {
            id: words
            width: parent.width - (picture.visible ? 60 : 0)
            spacing: 3
            Label {
                id: summary
                visible: root.item.summary
                width: parent.width
                size: 14
                font.weight: root.item.urgency === 0 ? Font.DemiBold : Font.Bold
                color: root.item.urgency === 0 ? Theme.fgMuted : Theme.fg
                wrapMode: Text.Wrap
                maximumLineCount: 2
                elide: Text.ElideRight
                // typed in about 650 ms, with the caret; the rest is there but invisible
                property int count: -1
                readonly property string full: root.item.summary
                textFormat: count >= 0 ? Text.StyledText : Text.PlainText
                function plain(t: string): string { return t.replace(/&/g, "&amp;").replace(/</g, "&lt;"); }
                text: count >= 0 ? plain(full.slice(0, count)) + `<font color="${Theme.accent}">▎</font>` : full
                function restart(): void { if (full.length > 1 && full.length < 60) { count = 0; clock.restart(); } }
                onFullChanged: { clock.stop(); count = -1; }
                Timer {
                    id: clock
                    interval: Math.max(12, Math.min(45, 650 / Math.max(1, summary.full.length)))
                    repeat: true
                    onTriggered: if (++summary.count > summary.full.length + 8) { stop(); summary.count = -1; }
                }
            }
            Label {
                visible: root.item.body
                width: parent.width
                size: 13
                textFormat: Text.StyledText
                text: root.item.markup
                color: Theme.fgMuted
                wrapMode: Text.Wrap
                maximumLineCount: root.bodyLines
                elide: Text.ElideRight
            }
        }
        Image {
            id: picture
            visible: root.item.image ?? false
            anchors.right: parent.right
            width: 48
            height: 48
            source: root.item.image ? "file://" + root.item.image : ""
            sourceSize: Qt.size(96, 96)
        }
    }
}
