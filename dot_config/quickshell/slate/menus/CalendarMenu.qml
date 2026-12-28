// Calendar (click on the bar's date, SUPER+K): the two shared Nextcloud calendars, kept
// in sync by vdirsyncer (CalendarData, ~/.local/lib/popup/cal.py).
//
// Left the month (MonthGrid), right the chosen day: a date tile, its events as cards, a
// friendly line when it is empty, and what comes after. The round faces top right hide
// and show a calendar.
//
// Click a card, or double click an event in the month: change it (EventMenu). Drag an
// event onto another day: it moves there with its times (not a series: a drag would
// move every week). Double click a day: a new event.
//
// Keys: arrows (or h j k l) move the day, Page Up / Down the month, T today, N or Enter
// a new event, Escape closes. popup-cmd calendar-popup show --date 2026-11-20.
import QtQuick
import "../ui"

Popup {
    id: menu
    title: Theme.tr("cal.title")
    titled: false
    cardWidth: 1090
    cardAlpha: 1                            // a busy window behind must not shine through
    padding: 22

    required property CalendarData calendar
    signal create(string day)               // shell.qml opens the event menu
    signal edit(var event)

    readonly property int afterDays: 60     // "Later": look this far ahead
    property string today: calendar.today()
    property real now: Date.now()
    property string selected: today
    property string month: selected.slice(0, 8) + "01"
    property var hidden: []                 // calendars switched off with their faces
    property string armed: ""               // the event whose trash can asks
    property string leaving: ""

    readonly property var events: calendar.events.filter(e => !hidden.includes(calendar.cals[e.cal]?.id))
    readonly property var dayEvents: calendar.on(selected, events)
    readonly property var after: events.filter(e => e.first > selected && e.first <= calendar.add(selected, afterDays)).slice(0, 3)
    function key(event: var): string { return event.uid + event.at; }

    // -------------------------------------------------------------- moving
    function go(day: string): void {
        const first = day.slice(0, 8) + "01", was = month;
        armed = "";
        if (day !== selected)
            tile.flip();
        selected = day;
        if (first === was)
            return;
        month = first;
        slide.turn(first > was ? 1 : -1);
        if (first < calendar.add(calendar.state.first ?? first, 45) || first > calendar.add(calendar.state.last ?? first, -95))
            calendar.send({ do: "window", month: first });
        head.restart();
    }
    function page(by: int): void {              // same day in the new month, if it has one
        const d = calendar.parse(month), day = calendar.parse(selected).getDate();
        const last = new Date(d.getFullYear(), d.getMonth() + by + 1, 0).getDate();
        go(calendar.iso(new Date(d.getFullYear(), d.getMonth() + by, Math.min(day, last))));
    }
    function prepare(done: var): void {
        now = Date.now();
        today = calendar.today();
        const wanted = option("--date");
        armed = leaving = "";
        selected = /^\d{4}-\d\d-\d\d$/.test(wanted) ? wanted : today;
        month = selected.slice(0, 8) + "01";
        slide.settle();
        if (month < calendar.state.first || month > calendar.state.last)
            calendar.send({ do: "window", month: month });
        done();
    }
    onOpened: {
        head.restart();
        calendar.send({ do: "sync" });
    }
    Timer { running: menu.visible; interval: 20000; repeat: true; onTriggered: { menu.now = Date.now(); menu.today = menu.calendar.today(); } }

    onKeyPressed: event => {
        const by = { [Qt.Key_Left]: -1, [Qt.Key_H]: -1, [Qt.Key_Right]: 1, [Qt.Key_L]: 1,
                     [Qt.Key_Up]: -7, [Qt.Key_K]: -7, [Qt.Key_Down]: 7, [Qt.Key_J]: 7 }[event.key];
        event.accepted = true;
        if (by)
            go(calendar.add(selected, by));
        else if (event.key === Qt.Key_PageUp)
            page(-1);
        else if (event.key === Qt.Key_PageDown)
            page(1);
        else if (event.key === Qt.Key_T || event.key === Qt.Key_Home)
            go(today);
        else if ([Qt.Key_N, Qt.Key_Return, Qt.Key_Enter, Qt.Key_Plus].includes(event.key))
            create(selected);
        else
            event.accepted = false;
    }

    function trash(event: var): void {
        if (armed !== key(event)) {
            armed = key(event);
            return;
        }
        leaving = armed;
        gone.event = event;
        gone.start();
    }
    Timer { id: gone; property var event; interval: 230; onTriggered: menu.calendar.send({ do: "delete", uid: event.uid, at: event.at }) }

    // a small playful line under the month's name
    function greeting(): string {
        const inMonth = events.filter(e => e.first.slice(0, 7) === month.slice(0, 7)).length;
        const a = calendar.parse(today), b = calendar.parse(month);
        const months = (b.getFullYear() - a.getFullYear()) * 12 + b.getMonth() - a.getMonth();
        if (months === 0) {
            const sunday = calendar.add(today, 6 - calendar.weekday(today));
            const n = events.filter(e => e.end >= now && e.first <= sunday).length;
            return n ? Theme.trn("cal.week_left", n) : Theme.tr("cal.week_free");
        }
        return (months > 0 ? Theme.trn("cal.in_months", months) : Theme.trn("cal.ago_months", -months)) + " · "
            + (inMonth ? Theme.trn("cal.events", inMonth) : Theme.tr("cal.events_zero"));
    }

    component RoundButton: Rectangle {
        id: round
        required property int code
        signal clicked
        width: 34
        height: 34
        radius: 17
        color: Theme.alpha(Theme.steel, roundMouse.containsMouse ? 0.5 : 0)
        Icon { id: arrow; anchors.centerIn: parent; code: round.code; size: 19; font.family: Theme.fontIcon; color: roundMouse.containsMouse ? Theme.accent : Theme.fgMuted }
        MouseArea { id: roundMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onEntered: arrow.wiggle(); onClicked: round.clicked() }
    }

    Item {
        id: body
        width: parent.width
        height: 596

        // ---------------------------------------------------------- month
        Item {
            id: monthSide
            width: 700
            height: parent.height

            Rectangle {
                y: 9
                width: todayRow.width + 28
                height: 32
                radius: 16
                color: todayMouse.containsMouse ? Theme.accent : "transparent"
                border { width: 1; color: Theme.alpha(Theme.accent, 0.6) }
                Behavior on color { ColorAnimation { duration: 150 } }
                Row {
                    id: todayRow
                    anchors.centerIn: parent
                    spacing: 6
                    Label { text: Theme.glyph(0xF00F6); size: 14; color: todayMouse.containsMouse ? Theme.bg : Theme.accent }
                    Label { text: Theme.tr("cal.today"); size: 13; color: todayMouse.containsMouse ? Theme.bg : Theme.accent }
                }
                MouseArea { id: todayMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: menu.go(menu.today) }
            }
            RoundButton { anchors { right: headBox.left; verticalCenter: headBox.verticalCenter } code: 0xF0141; onClicked: menu.page(-1) }
            RoundButton { anchors { left: headBox.right; verticalCenter: headBox.verticalCenter } code: 0xF0142; onClicked: menu.page(1) }
            Item {
                id: headBox
                anchors.horizontalCenter: parent.horizontalCenter
                width: 236                      // the arrows stay put whatever the month
                height: 50
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 8
                    Label {
                        id: season              // winter, spring, summer, autumn
                        anchors.verticalCenter: parent.verticalCenter
                        text: Theme.glyph([0xF0717, 0xF0717, 0xF1510, 0xF024A, 0xF024A, 0xF05A8, 0xF05A8, 0xF05A8, 0xF032A, 0xF032A, 0xF032A, 0xF0717][Number(menu.month.slice(5, 7)) - 1])
                        size: 20
                        color: Theme.accent
                        renderType: Text.QtRendering
                        SequentialAnimation on rotation {
                            running: menu.visible
                            loops: Animation.Infinite
                            NumberAnimation { from: -10; to: 10; duration: 3000; easing.type: Easing.InOutSine }
                            NumberAnimation { from: 10; to: -10; duration: 3000; easing.type: Easing.InOutSine }
                        }
                    }
                    Typed { id: head; text: menu.calendar.month(menu.month) + " " + menu.month.slice(0, 4); size: 21; weight: Font.Bold; color: Theme.accent }
                }
                Label { y: 30; width: parent.width; horizontalAlignment: Text.AlignHCenter; text: menu.greeting(); size: 12; color: Theme.comment }
            }
            Row {
                anchors.right: parent.right
                spacing: 8
                Repeater {
                    model: menu.calendar.cals
                    RoundChoice {
                        required property var modelData
                        code: modelData.glyph
                        name: modelData.name
                        ink: modelData.color
                        on: !menu.hidden.includes(modelData.id)
                        onClicked: {
                            if (!on)
                                menu.hidden = menu.hidden.filter(id => id !== modelData.id);
                            else if (menu.hidden.length < menu.calendar.cals.length - 1)    // one always stays
                                menu.hidden = [...menu.hidden, modelData.id];
                        }
                    }
                }
            }

            Row {
                y: 66
                Repeater {
                    model: menu.calendar.words("weekdays_short")
                    Label {
                        required property string modelData
                        required property int index
                        width: monthSide.width / 7
                        height: 22
                        horizontalAlignment: Text.AlignHCenter
                        text: modelData.toUpperCase()
                        size: 11
                        font { weight: Font.ExtraBold; letterSpacing: 2 }
                        color: index >= 5 ? Theme.fgMuted : Theme.comment
                    }
                }
            }
            // Two months: the one shown, and the one that slides out when paging
            Item {
                id: slide
                y: 92
                width: parent.width
                height: 504
                clip: true
                property bool flipped: false
                property int side: 1
                property real shift: 0          // 1: the new month is still outside
                readonly property MonthGrid front: flipped ? second : first
                function settle(): void {
                    sliding.stop();
                    shift = 0;
                    front.month = menu.month;
                }
                function turn(to: int): void {
                    sliding.stop();
                    flipped = !flipped;
                    side = to;
                    front.month = menu.month;
                    sliding.start();
                }
                NumberAnimation { id: sliding; target: slide; property: "shift"; from: 1; to: 0; duration: 280; easing.type: Easing.OutCubic }
                component Page: MonthGrid {
                    readonly property bool front: slide.front === this
                    x: front ? slide.shift * slide.side * (width + 12) : (slide.shift - 1) * slide.side * (width + 12)
                    visible: front || slide.shift > 0
                    width: slide.width
                    height: slide.height
                    calendar: menu.calendar
                    events: visible || front ? menu.events : []
                    selected: front ? menu.selected : ""
                    today: menu.today
                    now: menu.now
                    drop: front ? carried.day : ""
                    dragged: carried.event
                    hoverDay: front && mouse.containsMouse && !carried.event ? dayAt(mouse.mouseX, mouse.mouseY) : ""
                    hoverEvent: front && mouse.containsMouse && !carried.event ? eventAt(mouse.mouseX, mouse.mouseY) : null
                }
                Page { id: first }
                Page { id: second }
                MouseArea {
                    id: mouse
                    anchors.fill: parent
                    hoverEnabled: true
                    preventStealing: true
                    cursorShape: carried.event ? Qt.ClosedHandCursor : Qt.PointingHandCursor
                    onPressed: event => carried.press(slide.front.eventAt(event.x, event.y), mouse, event)
                    onPositionChanged: event => carried.move(mouse, event)
                    onReleased: event => {
                        if (carried.release())
                            return;
                        const day = slide.front.dayAt(event.x, event.y);
                        if (day)
                            menu.go(day);
                    }
                    onCanceled: carried.stop()
                    onDoubleClicked: event => {
                        const what = slide.front.eventAt(event.x, event.y), day = slide.front.dayAt(event.x, event.y);
                        if (what)
                            menu.edit(what);
                        else if (day)
                            menu.create(day);
                    }
                    property real turned: 0
                    onWheel: event => {
                        turned += event.angleDelta.y;
                        if (Math.abs(turned) >= 120) {
                            menu.page(turned > 0 ? -1 : 1);
                            turned = 0;
                        }
                    }
                }
            }
        }

        // ------------------------------------------------------------ day
        Rectangle { x: monthSide.width + 22; width: 1; height: parent.height; color: Theme.alpha(Theme.steel, 0.35) }
        Item {
            id: pane
            anchors { left: monthSide.right; leftMargin: 44; right: parent.right }
            height: parent.height

            DateTile {
                id: tile
                month: menu.calendar.monthShort(menu.selected)
                day: Number(menu.selected.slice(8))
                isToday: menu.selected === menu.today
            }
            Column {
                anchors { left: tile.right; leftMargin: 14; right: parent.right; verticalCenter: tile.verticalCenter }
                readonly property string near: { menu.today; return menu.calendar.near(menu.selected); }
                readonly property string full: menu.calendar.weekdayName(menu.selected) + ", " + menu.calendar.dayMonth(menu.selected)
                Label { width: parent.width; text: parent.near || parent.full; size: 20; fontSizeMode: Text.HorizontalFit; minimumPixelSize: 13; font.weight: Font.Bold }
                Label {
                    width: parent.width
                    readonly property int delta: menu.calendar.between(menu.today, menu.selected)
                    text: (parent.near ? parent.full + " · " : delta > 0 ? Theme.tr("cal.in_days_dot", { n: delta }) : Theme.tr("cal.ago_days_dot", { n: -delta }))
                        + (menu.dayEvents.length ? Theme.trn("cal.events", menu.dayEvents.length) : Theme.tr("cal.events_zero"))
                    size: 12
                    fontSizeMode: Text.HorizontalFit
                    minimumPixelSize: 10
                    color: Theme.comment
                }
            }

            Column {
                id: list
                y: 84
                width: parent.width
                spacing: 8
                // the cards that fit above "Later" and the button
                readonly property int most: menu.after.length ? 4 : 5
                Repeater {
                    model: menu.dayEvents.slice(0, list.most)
                    EventCard {
                        id: card
                        required property var modelData
                        required property int index
                        event: modelData
                        calendar: menu.calendar
                        now: menu.now
                        armed: menu.armed === menu.key(modelData)
                        leaving: menu.leaving === menu.key(modelData)
                        hot: cardMouse.containsMouse && !carried.event
                        MouseArea {
                            id: cardMouse
                            anchors.fill: parent
                            z: -1                       // the trash can is above
                            hoverEnabled: true
                            preventStealing: true
                            cursorShape: Qt.PointingHandCursor
                            onPressed: event => carried.press(card.modelData, cardMouse, event)
                            onPositionChanged: event => carried.move(cardMouse, event)
                            onReleased: if (!carried.release()) menu.edit(card.modelData)
                            onCanceled: carried.stop()
                        }
                        onTrashed: menu.trash(modelData)
                    }
                }
                Label {
                    visible: menu.dayEvents.length > list.most
                    leftPadding: 4
                    text: Theme.trn("cal.more", menu.dayEvents.length - list.most)
                    size: 12
                    color: Theme.comment
                }
                Item {
                    visible: !menu.dayEvents.length
                    width: parent.width
                    height: 150
                    // another one every day
                    readonly property int which: Math.abs(menu.calendar.between("2026-01-01", menu.selected)) % 5
                    Icon {
                        id: friend
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 22
                        code: [0xF0176, 0xF02D1, 0xF0F62, 0xF18FB, 0xF04DD][parent.which]
                        size: 40
                        color: Theme.accent
                        SequentialAnimation on y {
                            running: menu.visible && !menu.dayEvents.length
                            loops: Animation.Infinite
                            NumberAnimation { from: 22; to: 16; duration: 1200; easing.type: Easing.InOutSine }
                            NumberAnimation { from: 16; to: 22; duration: 1200; easing.type: Easing.InOutSine }
                        }
                    }
                    Label { y: 82; width: parent.width; horizontalAlignment: Text.AlignHCenter; text: Theme.tr("cal.empty" + (parent.which + 1)); size: 16; font.weight: Font.Bold }
                    Label { y: 106; width: parent.width; horizontalAlignment: Text.AlignHCenter; text: Theme.tr("cal.empty" + (parent.which + 1) + "_sub"); size: 12; color: Theme.comment }
                }
            }

            Column {
                anchors { top: list.bottom; topMargin: 14; bottom: add.top; bottomMargin: 8 }
                width: parent.width
                visible: menu.after.length > 0
                clip: true
                Label { leftPadding: 2; height: 22; text: Theme.tr("cal.after"); size: 11; font { weight: Font.ExtraBold; letterSpacing: 2 } color: Theme.comment }
                Repeater {
                    model: menu.after
                    Rectangle {
                        id: row
                        required property var modelData
                        width: parent.width
                        height: 28
                        radius: 8
                        color: Theme.alpha(Theme.steel, rowMouse.containsMouse ? 0.35 : 0)
                        Rectangle { x: 8; anchors.verticalCenter: parent.verticalCenter; width: 8; height: 8; radius: 4; color: menu.calendar.color(row.modelData.cal) }
                        Label { x: 26; height: parent.height; text: menu.calendar.dateText(row.modelData.first); size: 12; color: Theme.fgMuted }
                        Label { x: 110; height: parent.height; text: row.modelData.clock; size: 12; color: Theme.comment }
                        Label { x: 154; width: parent.width - x - 6; height: parent.height; text: row.modelData.title; size: 13; elide: Text.ElideRight }
                        MouseArea { id: rowMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: menu.go(row.modelData.first) }
                    }
                }
            }

            Rectangle {
                id: add
                anchors.bottom: parent.bottom
                width: parent.width
                height: 40
                radius: 12
                readonly property color ink: addMouse.containsMouse ? Theme.bg : Theme.accent
                color: addMouse.containsMouse ? Theme.accent : Theme.alpha(Theme.accent, 0.07)
                border { width: 1; color: Theme.alpha(Theme.accent, 0.55) }
                Behavior on color { ColorAnimation { duration: 160 } }
                Row {
                    anchors.centerIn: parent
                    spacing: 8
                    Icon { id: plus; anchors.verticalCenter: parent.verticalCenter; code: 0xF0415; color: add.ink }
                    Label { anchors.verticalCenter: parent.verticalCenter; text: Theme.tr("cal.new_on", { date: menu.calendar.dateText(menu.selected) }); size: 13; color: add.ink }
                    Keycap { anchors.verticalCenter: parent.verticalCenter; text: "N" }
                }
                MouseArea { id: addMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onEntered: plus.wiggle(); onClicked: menu.create(menu.selected) }
            }
        }

        // ------------------------------------------------- drag and drop
        Rectangle {
            id: carried
            property var event: null            // what is being dragged
            property var held: null             // pressed, not moved yet
            property point from
            property string day                 // the day under it
            function press(what: var, area: Item, at: var): void {
                held = what && !what.series ? what : null;
                from = area.mapToItem(body, at.x, at.y);
            }
            function move(area: Item, at: var): void {
                const p = area.mapToItem(body, at.x, at.y);
                if (held && Math.abs(p.x - from.x) + Math.abs(p.y - from.y) > 8) {
                    event = held;
                    held = null;
                }
                if (!event)
                    return;
                x = p.x + 10;
                y = p.y + 6;
                const there = body.mapToItem(slide, p.x, p.y);
                day = slide.front.dayAt(there.x, there.y);
            }
            function stop(): void { event = held = null; day = ""; }
            function release(): bool {          // true: it was a drag, not a click
                const what = event, to = day;
                stop();
                if (!what)
                    return false;
                const days = to ? menu.calendar.between(what.first, to) : 0;
                if (days) {
                    menu.calendar.send({ do: "shift", uid: what.uid, at: what.at, days: days });
                    menu.selected = to;
                }
                return true;
            }
            visible: event !== null
            width: Math.min(180, name.implicitWidth + 20)
            height: 22
            radius: 7
            color: event ? menu.calendar.color(event.cal) : "transparent"
            Label { id: name; anchors { fill: parent; leftMargin: 10; rightMargin: 6 } text: carried.event?.title ?? ""; size: 12; font.weight: Font.Bold; color: Theme.bg; elide: Text.ElideRight }
        }
    }
    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        topPadding: 14
        spacing: 16
        Repeater {
            model: [[["←", "→"], "key_day"], [["↑", "↓"], "key_week"], [["key_pgup", "key_pgdn"], "key_month"], [["T"], "today"],
                    [["N"], "key_new"], [["key_click"], "key_edit"], [["key_drag"], "key_move"]]
            Row {
                id: hint
                required property var modelData
                spacing: 3
                Repeater {
                    model: hint.modelData[0]
                    Keycap { required property string modelData; text: modelData.startsWith("key_") ? Theme.tr("cal." + modelData) : modelData; height: 16; opacity: 0.75 }
                }
                Label { height: 16; leftPadding: 2; text: Theme.tr("cal." + hint.modelData[1]); size: 11; color: Theme.comment }
            }
        }
    }
}
