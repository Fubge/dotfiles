// The month like Google's month view: a quiet grid, each day with its events as lines
// (EventChip), today's number in an orange circle. Always as high, so paging moves
// nothing else: months with five weeks have room for one more line per day.
import QtQuick
import "../ui"

Rectangle {
    id: grid
    required property CalendarData calendar
    required property var events            // the ones not hidden
    property string month                   // its first day
    property string selected
    property string today
    property real now
    property string drop                    // an event is dragged over this day
    property var dragged: null
    signal picked(string day)
    signal doubled(string day)
    signal edited(var event)

    readonly property string start: month ? calendar.add(month, -calendar.weekday(month)) : ""
    readonly property int weeks: month && calendar.add(start, 35).slice(0, 7) === month.slice(0, 7) ? 6 : 5
    readonly property var cells: {
        if (!month)
            return [];
        const end = calendar.add(start, weeks * 7 - 1);
        const inView = events.filter(e => e.first <= end && e.last >= start);
        return Array.from({ length: weeks * 7 }, (_, i) => {
            const day = calendar.add(start, i);
            return { day: day, events: calendar.on(day, inView) };
        });
    }
    readonly property real cellWidth: (width - 2) / 7
    readonly property real cellHeight: (height - 2) / weeks
    readonly property int lines: Math.floor((cellHeight - 32) / 18)

    function dayAt(x: real, y: real): string {
        const column = Math.floor((x - 1) / cellWidth), row = Math.floor((y - 1) / cellHeight);
        return column >= 0 && column < 7 && row >= 0 && row < weeks ? cells[row * 7 + column]?.day ?? "" : "";
    }
    // the event under the mouse, for dragging and double clicks
    function eventAt(x: real, y: real): var {
        const day = dayAt(x, y);
        const line = Math.floor(((y - 1) % cellHeight - 30) / 18);
        const events = cells.find(c => c.day === day)?.events ?? [];
        return line >= 0 && line < shownOf(events) ? events[line] : null;
    }
    function shownOf(events: var): int { return events.length <= lines ? events.length : lines - 1; }

    radius: 14
    color: Theme.mix(Theme.bg, Theme.steel, 0.28)      // shows as the grid lines
    Repeater {
        model: grid.cells
        Rectangle {
            id: cell
            required property var modelData
            required property int index
            readonly property string day: modelData.day
            readonly property int column: index % 7
            readonly property int row: Math.floor(index / 7)
            readonly property bool other: day.slice(0, 7) !== grid.month.slice(0, 7)
            readonly property bool isToday: day === grid.today
            readonly property bool chosen: day === grid.selected
            readonly property bool target: day === grid.drop
            readonly property int shown: grid.shownOf(modelData.events)

            x: 2 + column * grid.cellWidth
            y: 2 + row * grid.cellHeight
            z: grid.weeks * 7 - index               // bars reach over the cell on the right
            width: grid.cellWidth - 2
            height: grid.cellHeight - 2
            radius: 3
            topLeftRadius: index === 0 ? 12 : 3
            topRightRadius: index === 6 ? 12 : 3
            bottomLeftRadius: index === grid.weeks * 7 - 7 ? 12 : 3
            bottomRightRadius: index === grid.weeks * 7 - 1 ? 12 : 3
            color: target ? Theme.mix(Theme.bg, Theme.accent, 0.12) : chosen ? Theme.mix(Theme.bg, Theme.steel, 0.3)
                : grid.hoverDay === day ? Theme.mix(Theme.bg, Theme.steel, 0.18)
                : column >= 5 ? Theme.mix(Theme.bg, Theme.bgAlt, 0.45) : Theme.bg
            border { width: target ? 2 : chosen ? 1 : 0; color: Theme.alpha(Theme.accent, target ? 0.8 : 0.55) }
            onChosenChanged: if (chosen) hop.restart()

            Rectangle {
                id: number
                anchors.horizontalCenter: parent.horizontalCenter
                y: 3
                width: 24
                height: 24
                radius: 12
                color: cell.isToday ? Theme.accent : "transparent"
                Label {
                    anchors.centerIn: parent
                    text: Number(cell.day.slice(8))
                    size: 13
                    font.weight: cell.isToday ? Font.ExtraBold : cell.other || cell.day < grid.today ? Font.Normal : Font.Bold
                    color: cell.isToday ? Theme.bg : cell.other ? Theme.alpha(Theme.comment, 0.5)
                        : cell.day < grid.today ? Theme.fgMuted : Theme.fg
                }
                SequentialAnimation {
                    id: hop
                    NumberAnimation { target: number; property: "y"; to: -2; duration: 90; easing.type: Easing.OutQuad }
                    NumberAnimation { target: number; property: "y"; to: 3; duration: 170; easing.type: Easing.OutBounce }
                }
            }
            Column {
                x: 4
                y: 28
                width: parent.width - 8
                spacing: 2
                opacity: cell.other ? 0.4 : 1
                Repeater {
                    model: cell.modelData.events.slice(0, cell.shown)
                    Item {
                        id: line
                        required property var modelData
                        width: parent.width
                        height: 16
                        opacity: grid.dragged?.uid === modelData.uid && grid.dragged?.at === modelData.at ? 0.35 : 1
                        EventChip {
                            event: line.modelData
                            day: cell.day
                            column: cell.column
                            ink: grid.calendar.color(line.modelData.cal)
                            over: line.modelData.end <= grid.now
                            hot: grid.hoverEvent === line.modelData
                        }
                    }
                }
                Label {
                    visible: cell.modelData.events.length > cell.shown
                    text: Theme.tr("cal.more_short", { n: cell.modelData.events.length - cell.shown })
                    leftPadding: 6
                    size: 11
                    color: Theme.comment
                }
            }
        }
    }
    property string hoverDay
    property var hoverEvent: null
}
