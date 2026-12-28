// Displays: the screens to scale, as they stand. Click one to set it up, drag any one
// to where it stands on the desk (it snaps to the nearest edge of another one)
import QtQuick
import "../../ui"

Column {
    id: page
    required property var menu
    property var displays: ({ screens: [] })
    readonly property var screens: displays.screens
    property string selected
    readonly property var screen: screens.find(s => s.id === selected) ?? screens.find(s => !s.internal) ?? screens[0] ?? null
    function set(values: var): void { menu.change({ do: "screen", id: screen.id, values: values }); }
    function scaleText(s: real): string { return String(Math.round(s * 100) / 100).replace(".", Theme.comma) + "×"; }
    spacing: 10

    Rectangle {
        id: desk
        width: parent.width
        height: 136
        radius: 12
        color: Theme.alpha(Theme.bgDark, 0.55)
        readonly property var on: page.screens.filter(s => !s.off)
        readonly property var off: page.screens.filter(s => s.off)
        readonly property real west: Math.min(...on.map(s => s.x))
        readonly property real north: Math.min(...on.map(s => s.y))
        readonly property real across: Math.max(...on.map(s => s.x + s.w)) - west
        readonly property real down: Math.max(...on.map(s => s.y + s.h)) - north
        readonly property real room: width - 28 - (off.length ? 90 : 0)
        // room around the layout, so a screen can be dragged past the others
        readonly property real zoom: 0.8 * Math.min(room / Math.max(1, across), (height - 28) / Math.max(1, down))
        readonly property real x0: 14 + (room - across * zoom) / 2
        readonly property real y0: (height - down * zoom) / 2

        Repeater {
            model: page.screens
            Rectangle {
                id: tile
                required property var modelData
                readonly property var s: modelData
                readonly property bool chosen: page.screen?.id === s.id
                readonly property bool movable: !s.off && desk.on.length > 1
                property point shift: Qt.point(0, 0)        // while dragged
                readonly property bool lifted: shift.x !== 0 || shift.y !== 0

                x: (s.off ? desk.width - 94 : desk.x0 + (s.x - desk.west) * desk.zoom + 2) + shift.x
                y: (s.off ? 14 + desk.off.indexOf(s) * 54 : desk.y0 + (s.y - desk.north) * desk.zoom + 2) + shift.y
                z: lifted ? 2 : 0
                width: s.off ? 80 : Math.max(40, s.w * desk.zoom - 4)
                height: s.off ? 46 : Math.max(30, s.h * desk.zoom - 4)
                radius: 8
                opacity: s.off ? 0.6 : 1
                color: lifted ? Theme.mix(Theme.bgAlt, Theme.accent, 0.3) : chosen ? Theme.alpha(Theme.accent, 0.14)
                    : Theme.alpha(Theme.steel, area.containsMouse ? 0.5 : 0.28)
                border { width: 2; color: chosen || lifted ? Theme.accent : Theme.alpha(Theme.steel, 0.8) }
                Behavior on color { ColorAnimation { duration: 150 } }
                Column {
                    anchors { left: parent.left; right: parent.right; margins: 6; verticalCenter: parent.verticalCenter }
                    Label {
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        text: (tile.s.main ? Theme.glyph(0xF04CE) + " " : "") + tile.s.name
                        size: 13
                        font.weight: Font.Bold
                        color: tile.chosen || tile.lifted ? Theme.fg : Theme.fgMuted
                        elide: Text.ElideRight
                    }
                    Label {
                        visible: tile.height > 44
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        text: tile.s.off ? Theme.tr("common.off").toLowerCase() : `${tile.s.size[0]}×${tile.s.size[1]} · ${tile.s.hz} Hz`
                        size: 11
                        color: Theme.comment
                        elide: Text.ElideRight
                    }
                }
                MouseArea {
                    id: area
                    anchors.fill: parent
                    hoverEnabled: true
                    preventStealing: true
                    cursorShape: tile.lifted ? Qt.ClosedHandCursor : tile.movable ? Qt.OpenHandCursor : Qt.PointingHandCursor
                    property point from
                    onPressed: event => from = mapToItem(desk, event.x, event.y)
                    onPositionChanged: event => {
                        const p = mapToItem(desk, event.x, event.y);
                        const dx = p.x - from.x, dy = p.y - from.y;
                        if (pressed && tile.movable && (tile.lifted || Math.abs(dx) + Math.abs(dy) > 5))
                            tile.shift = Qt.point(dx, dy);
                    }
                    onReleased: {
                        page.selected = tile.s.id;
                        if (!tile.lifted)
                            return;
                        // it stays where it was dropped until the new layout is known
                        page.menu.change({ do: "drop", id: tile.s.id, x: tile.s.x + tile.shift.x / desk.zoom,
                                           y: tile.s.y + tile.shift.y / desk.zoom, near: 14 / desk.zoom });
                        back.restart();
                    }
                    onCanceled: tile.shift = Qt.point(0, 0)
                }
                Timer { id: back; interval: 900; onTriggered: tile.shift = Qt.point(0, 0) }
            }
        }
    }
    Label { visible: !page.screens.length; width: parent.width; horizontalAlignment: Text.AlignHCenter; text: Theme.tr("sys.no_displays"); size: 13; color: Theme.comment }

    Card {
        id: card
        visible: page.screen !== null
        readonly property var s: page.screen ?? ({ name: "", id: "", sizes: [], rates: [], scales: [], size: [0, 0] })
        readonly property bool picture: !s.off && s.position !== "mirror"
        code: s.internal ? 0xF0322 : 0xF0379
        title: s.internal ? s.name : s.name === s.id ? s.id : s.name + "  ·  " + s.id
        corner: Pressable {
            visible: card.picture
            width: mainText.implicitWidth + 22
            height: 24
            radius: 12
            color: card.s.main ? Theme.alpha(Theme.accent, 0.12) : "transparent"
            border { width: 1; color: card.s.main ? Theme.alpha(Theme.accent, 0.8) : hot ? Theme.accent : Theme.alpha(Theme.steel, 0.7) }
            onClicked: if (!card.s.main) page.menu.change({ do: "main", id: card.s.id })
            Label {
                id: mainText
                anchors.centerIn: parent
                text: Theme.glyph(card.s.main ? 0xF04CE : 0xF04D2) + "  " + Theme.tr(card.s.main ? "sys.main" : "sys.make_main")
                size: 12
                color: card.s.main ? Theme.accent : parent.hot ? Theme.fg : Theme.comment
            }
        }

        Setting { visible: !card.s.internal; text: Theme.tr("sys.arrange"); sub: Theme.tr("sys.arrange_sub") }
        Choices {
            visible: !card.s.internal
            options: ["left", "right", "above", "below", "mirror", "off"].map(p => ({ value: p, text: Theme.tr(p === "off" ? "common.off" : "sys." + p) }))
            value: card.s.position
            onPicked: p => page.set({ position: p })
        }
        Setting {
            visible: card.picture && card.s.sizes.length > 1
            text: Theme.tr("sys.resolution")
            Stepper {
                values: card.s.sizes.map(s => [s, s[0] + " × " + s[1]])
                value: card.s.size
                onChanged: size => page.set({ size: size })
            }
        }
        Setting {
            visible: card.picture && card.s.rates.length > 1
            text: Theme.tr("sys.refresh")
            Choices {
                each: Math.min(76, 330 / Math.max(1, options.length))
                options: card.s.rates.map(r => ({ value: r, text: r + " Hz" }))
                value: card.s.hz
                onPicked: r => page.set({ rate: r })
            }
        }
        Setting {
            visible: card.picture
            text: Theme.tr("sys.scale")
            sub: Theme.tr("sys.looks_like", { w: Math.round(card.s.w ?? 0), h: Math.round(card.s.h ?? 0) })
        }
        Choices {
            visible: card.picture
            options: card.s.scales.map(s => ({ value: s, text: page.scaleText(s) }))
            value: card.s.scales.reduce((a, b) => Math.abs(b - card.s.scale) < Math.abs(a - card.s.scale) ? b : a, 1)
            onPicked: s => page.set({ scale: s })
        }
        Setting {
            visible: card.picture
            text: Theme.tr("sys.vrr")
            sub: Theme.tr("sys.vrr_sub")
            Choices {
                each: 92
                options: [{ value: 0, text: Theme.tr("common.off") }, { value: 2, text: Theme.tr("sys.vrr_games") }, { value: 1, text: Theme.tr("sys.always") }]
                value: card.s.vrr
                onPicked: v => page.set({ vrr: v })
            }
        }
        SwitchSetting {
            visible: card.s.internal ?? false
            text: Theme.tr("sys.battery_60")
            sub: Theme.tr("sys.battery_60_sub")
            on: page.displays.battery_60 ?? true
            onChanged: on => page.menu.change({ do: "internal", values: { battery_60: on } })
        }
        SwitchSetting {
            visible: card.s.internal ?? false
            text: Theme.tr("sys.lid_off")
            sub: Theme.tr("sys.lid_off_sub")
            on: page.displays.off_with_external ?? false
            onChanged: on => page.menu.change({ do: "internal", values: { off_with_external: on } })
        }
        Label { visible: card.s.off ?? false; topPadding: 4; width: parent.width; text: Theme.tr("sys.disabled_note"); size: 11; color: Theme.comment; wrapMode: Text.WordWrap }
    }
}
