// A network or device: icon, name, status line, optionally an arrow that opens
// its card. What is put inside is the card's content (shown while `expanded`).
import QtQuick

Rectangle {
    id: root
    required property int icon
    required property string text
    property string status: ""
    property bool active: false             // connected: orange icon
    property bool busy: false               // something runs: status breathes
    property bool hasMore: false
    property bool expanded: false
    default property alias card: card.data
    signal clicked
    signal moreClicked

    function shake(): void { shaking.restart(); }
    function focusRow(): void { row.forceActiveFocus(); }

    width: parent?.width ?? 0
    height: expanded ? row.height + card.height + 14 : row.height
    radius: 10
    color: Theme.alpha(Theme.steel, expanded ? 0.25 : 0)
    onExpandedChanged: if (expanded) unfold.restart()

    Pressable {
        id: row
        width: parent.width - (root.hasMore ? 42 : 0)
        height: root.status ? 50 : 36
        radius: 8
        color: hot ? Theme.steel : Theme.alpha(Theme.steel, 0)
        onHeated: glyph.wiggle()
        onClicked: root.clicked()

        Icon {
            id: glyph
            code: root.icon
            x: 14
            width: 20
            anchors.verticalCenter: parent.verticalCenter
            color: root.active ? Theme.accent : Theme.fgMuted
        }
        Column {
            anchors { left: glyph.right; leftMargin: 12; right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
            Label {
                width: parent.width
                text: root.text
                elide: Text.ElideRight
            }
            Label {
                id: state
                visible: root.status
                width: parent.width
                text: root.status
                size: 12
                color: root.busy ? Theme.accent : root.active || row.hot ? Theme.fgMuted : Theme.comment
                elide: Text.ElideRight
                Breathing { target: state; active: root.busy }
            }
        }
    }
    Pressable {
        visible: root.hasMore
        anchors { right: parent.right; rightMargin: 2; verticalCenter: row.verticalCenter }
        width: 36
        height: 30
        radius: 8
        color: hot ? Theme.steel : Theme.alpha(Theme.steel, 0)
        onClicked: root.moreClicked()
        Icon {
            anchors.centerIn: parent
            code: 0xF0140
            color: parent.hot ? Theme.fg : Theme.comment
            rotation: root.expanded ? 180 : 0
            Behavior on rotation { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        }
    }
    Column {
        id: card
        visible: root.expanded
        x: 10
        y: row.height + 2
        width: parent.width - 20
        spacing: 7
    }

    transform: Translate { id: shift }
    ParallelAnimation {
        id: unfold
        NumberAnimation { target: card; property: "opacity"; from: 0; to: 1; duration: 220 }
        NumberAnimation { target: card; property: "y"; from: row.height - 4; to: row.height + 2; duration: 220; easing.type: Easing.OutCubic }
    }
    SequentialAnimation {
        id: shaking
        NumberAnimation { target: shift; property: "x"; to: -7; duration: 76 }
        NumberAnimation { target: shift; property: "x"; to: 6; duration: 76 }
        NumberAnimation { target: shift; property: "x"; to: -4; duration: 76 }
        NumberAnimation { target: shift; property: "x"; to: 2; duration: 76 }
        NumberAnimation { target: shift; property: "x"; to: 0; duration: 76 }
    }
}
