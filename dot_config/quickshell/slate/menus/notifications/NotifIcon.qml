// The app's real icon, or its glyph on a rounded square in a palette color
import QtQuick
import Quickshell
import "../../ui"

Item {
    id: root
    required property var item              // from notifications-backend.py
    property int size: 24
    function wiggle(): void { glyph.wiggle(); pop.restart(); }

    readonly property color ink: Theme[item.color] ?? Theme.accent
    width: size
    height: size
    readonly property string source: {
        if (item.system)
            return "";
        const names = [item.entry, item.app].filter(n => n);
        for (const name of names) {
            const app = DesktopEntries.byId(name) ?? DesktopEntries.heuristicLookup(name);
            const path = app ? Quickshell.iconPath(app.icon, true) : "";
            if (path)
                return path;
        }
        for (const name of [...names.map(n => n.toLowerCase().replace(/ /g, "-")), item.icon]) {
            const path = name ? Quickshell.iconPath(name, true) : "";
            if (path)
                return path;
        }
        return "";
    }
    Image {
        visible: root.source
        anchors.fill: parent
        source: root.source
        sourceSize: Qt.size(root.size * 2, root.size * 2)
    }
    Rectangle {
        visible: !root.source
        anchors.fill: parent
        radius: 8
        gradient: Gradient {
            GradientStop { position: 0; color: Qt.lighter(root.ink, 1.12) }
            GradientStop { position: 1; color: Qt.darker(root.ink, 1.15) }
        }
        opacity: root.item.urgency === 0 ? 0.75 : 1
        Icon { id: glyph; anchors.centerIn: parent; code: root.item.glyph; size: 14; font.family: Theme.fontIcon; color: Theme.bgDark }
    }
    SequentialAnimation {
        id: pop
        NumberAnimation { target: root; property: "scale"; to: 1.15; duration: 110; easing.type: Easing.OutQuad }
        NumberAnimation { target: root; property: "scale"; to: 1; duration: 220; easing.type: Easing.OutBack }
    }
}
