// New event (SUPER+SHIFT+K, N in the calendar, right click on the bar's date) in two
// fields, "What?" and "When?", or changing one (click in the calendar).
//
// "What?" is the title as typed. "When?" is read by ~/.local/lib/popup/event_text.py:
// words it knows light up as chips, others are struck through. With "When?" empty the
// one-liner works too ("Kino morgen 20 Uhr"). A ticket shows what will be saved, below
// it that week with the new event glowing between the others.
//
// Keys: Enter saves, Tab moves on, Alt + first letter picks the calendar, Alt+R the next
// reminder, Escape closes (what you typed stays until it is saved). Opened from the
// calendar, saving and Escape lead back to it.
import QtQuick
import "../ui"

Popup {
    id: menu
    title: Theme.tr(saved ? (editing ? "event.changed" : "event.added") : editing ? "event.edit" : "event.new")
    titleSize: 21
    titleColor: saved ? Theme.green : Theme.accent
    cardWidth: 560
    cardAlpha: 1
    padding: 26
    firstFocus: what.input

    required property CalendarData calendar
    signal finished(string day)             // back to the calendar (shell.qml)

    property bool fromCalendar: false
    property var editing: null              // the backend's `edit` message
    property string preset                  // the day it starts from
    property string owner                   // calendar id
    property int alarm: 0                   // -1: it has another one than these
    property bool alarmTouched: false
    property var plan: null                 // what will be saved
    property bool saved: false
    property bool saving: false
    property string problem: ""
    property string today
    property real now: Date.now()

    readonly property int index: Math.max(0, calendar.cals.findIndex(c => c.id === owner))
    readonly property color ink: calendar.color(index)
    readonly property var alarms: calendar.state.alarms?.[plan?.allday ? "allday" : "timed"] ?? []

    // -------------------------------------------------------- opening it
    property var whenRead: null
    function prepare(done: var): void {
        const at = options.indexOf("--edit");
        const day = option("--date");
        begin(/^\d{4}-\d\d-\d\d$/.test(day) ? day : "", at >= 0 ? { uid: options[at + 1], at: options[at + 2] } : null, done);
    }
    function begin(day: string, event: var, done: var): void {
        fromCalendar = options.includes("--back");
        saved = saving = alarmTouched = false;
        problem = "";
        now = Date.now();
        today = calendar.today();
        if (editing)                            // an edit left with Escape: not for a new event
            what.text = when.text = where.text = "";
        editing = null;
        alarm = 0;
        preset = day;
        owner = calendar.cals[calendar.state.own ?? 0]?.id ?? "";
        if (event) {
            whenRead = done;
            calendar.send(Object.assign({ do: "edit" }, { uid: event.uid, at: event.at }));
            return;
        }
        ask();
        done();
    }
    function fill(event: var): void {
        if (event) {
            editing = event;
            what.text = event.what;
            when.text = event.when;
            where.text = event.where;
            owner = event.calendar;
            alarm = event.alarm;
            preset = event.day;
            ask();
        }
        if (whenRead)
            whenRead();
        whenRead = null;
    }
    Connections {
        target: menu.calendar
        function onMessage(data: var): void {
            if (data.edit !== undefined)
                menu.fill(data.edit);
            else if (data.plan) {
                // times and days have other reminders: the first one, "none"
                if (menu.plan && menu.plan.allday !== data.plan.allday && menu.ready) {
                    menu.alarm = 0;
                    menu.alarmTouched = true;
                }
                if (data.plan.first !== menu.plan?.first)
                    tile.flip();
                menu.plan = data.plan;
                menu.ready = true;
            } else if (data.saved !== undefined) {
                menu.saving = false;
                menu.preset = data.saved;
                menu.saved = true;              // first: the ticket keeps what was saved
                what.text = when.text = where.text = "";
                menu.retype();
                hop.restart();
                bye.start();
            } else if (data.failed !== undefined) {
                menu.saving = false;
                menu.problem = Theme.tr("event.save_failed", { err: data.failed });
            }
        }
    }
    property bool ready: false                  // the first plan since it opened came
    onOpened: ready = false
    onVisibleChanged: if (!visible) bye.stop()

    function ask(): void {
        calendar.send({ do: "plan", what: what.text, when: when.text, preset: preset });
    }
    function changed(): void {
        if (!visible || saved)
            return;
        problem = "";
        ask();
    }

    // ------------------------------------------------------------- actions
    function save(): void {
        if (saved || saving)
            return;
        // the plan may still be on its way for a fast typist: the backend reads the text
        // again, only the title is checked here
        if (!what.text.trim() || (!when.text.trim() && plan && !plan.title)) {
            problem = Theme.tr("event.no_title");
            shaking.restart();
            what.focusInput();
            return;
        }
        saving = true;
        calendar.send({ do: "save", what: what.text, when: when.text, where: where.text, preset: preset, calendar: owner,
                        alarm: alarm, touched: alarmTouched, uid: editing?.uid ?? "", at: editing?.at ?? "" });
    }
    function leave(): void {
        close();
        if (fromCalendar)
            finished(preset || today);
    }
    function back(): bool { leave(); return true; }
    Timer { id: bye; interval: 1000; onTriggered: menu.leave() }

    function altKey(event: var): void {
        const letter = String.fromCharCode(event.key).toUpperCase();
        const cal = calendar.cals.find(c => c.name[0].toUpperCase() === letter);
        if (letter === "R")
            pickAlarm((alarm + 1) % alarms.length);
        else if (cal)
            owner = cal.id;
        else
            return;
        event.accepted = true;
    }
    function pickAlarm(i: int): void { alarm = i; alarmTouched = true; }

    component Line: Field {
        width: parent.width
        border { width: 1; color: input.activeFocus ? Theme.alpha(Theme.accent, 0.6) : "transparent" }
        onAccepted: menu.save()
        onAltPressed: event => menu.altKey(event)
    }
    component Centered: Label { width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight }

    // ---------------------------------------------------------------- view
    Centered {
        text: menu.editing ? (menu.editing.series ? Theme.tr("event.series") : "") + Theme.tr("event.from_cal", { name: menu.editing.name })
            : menu.preset && menu.preset !== menu.today && !menu.saved
                ? Theme.tr("event.for_day", { date: menu.calendar.weekdayName(menu.preset) + ", " + menu.calendar.dayMonth(menu.preset) })
            : Theme.tr("event.hello_sub")
        size: 12
        color: Theme.comment
        bottomPadding: 12
    }
    Line {
        id: what
        height: 46
        size: 17
        placeholder: Theme.tr("event.what")
        border.color: shaking.running ? Theme.red : input.activeFocus ? Theme.alpha(Theme.accent, 0.6) : "transparent"
        onTextChanged: menu.changed()
        Shake { id: shaking; target: what }
    }
    Item { width: 1; height: 3 }
    Line {
        id: when
        height: 38
        size: 15
        placeholder: Theme.tr("event.when")
        onTextChanged: menu.changed()
    }
    Item {
        width: parent.width
        height: 30                              // always there: nothing jumps while typing
        Row {
            x: 4
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6
            Repeater {
                model: (menu.plan?.chips ?? []).map(c => ({ text: c, known: true })).concat(menu.plan?.unknown ? [{ text: menu.plan.unknown, known: false }] : [])
                Rectangle {
                    id: chip
                    required property var modelData
                    width: Math.min(word.implicitWidth + 20, 240)
                    height: 20
                    radius: 10
                    color: modelData.known ? Theme.alpha(Theme.accent, 0.15) : "transparent"
                    border { width: 1; color: Theme.alpha(modelData.known ? Theme.accent : Theme.comment, 0.45) }
                    Label {
                        id: word
                        anchors.centerIn: parent
                        width: Math.min(implicitWidth, chip.width - 12)
                        elide: Text.ElideRight
                        text: chip.modelData.text
                        size: 12
                        font.strikeout: !chip.modelData.known
                        color: chip.modelData.known ? Theme.accent : Theme.comment
                    }
                }
            }
        }
    }
    Line {
        id: where
        height: 34
        size: 13
        placeholder: Theme.tr("event.where")
    }

    Item { width: 1; height: 10 }
    Rectangle {                                 // the ticket
        id: ticket
        width: parent.width
        height: 90
        radius: 14
        topLeftRadius: 4
        bottomLeftRadius: 4
        color: Theme.alpha(Theme.bgAlt, 0.9)
        Rectangle {
            width: 4
            height: parent.height
            topLeftRadius: 4
            bottomLeftRadius: 4
            color: menu.saved ? Theme.green : menu.ink
            Behavior on color { ColorAnimation { duration: 200 } }
        }
        DateTile {
            id: tile
            x: 20
            anchors.verticalCenter: parent.verticalCenter
            month: menu.calendar.monthShort(menu.plan?.first ?? menu.calendar.today())
            day: Number((menu.plan?.first ?? "0000-00-01").slice(8))
            isToday: menu.plan?.first === menu.today
        }
        Column {
            anchors { left: tile.right; leftMargin: 16; right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
            spacing: 1
            Label { width: parent.width; text: menu.plan?.title || "…"; size: 17; font.weight: Font.Bold; color: menu.plan?.title ? Theme.fg : Theme.comment; elide: Text.ElideRight }
            Label {
                width: parent.width
                text: {
                    const p = menu.plan, cal = menu.calendar;
                    if (!p)
                        return "";
                    const day = cal.weekdayName(p.first) + ", " + cal.dayMonth(p.first);
                    if (!p.allday)
                        return day + " · " + p.time;
                    const days = cal.between(p.first, p.last) + 1;
                    return days > 1 ? cal.dateText(p.first) + " – " + cal.dateText(p.last) + " · " + Theme.trn("cal.days", days)
                        : day + " · " + Theme.tr("cal.allday");
                }
                size: 13
                color: Theme.fgMuted
                elide: Text.ElideRight
            }
            Label {
                text: {
                    const p = menu.plan, near = p ? menu.calendar.near(p.first) : "";
                    if (!p)
                        return "";
                    if (near && (p.allday || p.first !== menu.today))
                        return near;
                    return p.start > menu.now ? menu.calendar.until(p.start, menu.now) : Theme.tr(near ? "event.already_past" : "event.past");
                }
                size: 12
                color: Theme.accent
            }
        }
        SequentialAnimation {
            id: hop
            NumberAnimation { target: ticket; property: "scale"; to: 1.03; duration: 130; easing.type: Easing.OutQuad }
            NumberAnimation { target: ticket; property: "scale"; to: 1; duration: 260; easing.type: Easing.OutBounce }
        }
    }

    Item { width: 1; height: 6 }
    Rectangle {                                 // that week, the new event in it
        id: week
        width: parent.width
        height: 86
        radius: 14
        color: Theme.mix(Theme.bg, Theme.steel, 0.28)
        readonly property string monday: menu.plan ? menu.calendar.add(menu.plan.first, -menu.calendar.weekday(menu.plan.first)) : ""
        readonly property var fresh: menu.plan ? Object.assign({ cal: menu.index, uid: "", fresh: true }, menu.plan, { title: menu.plan.title || Theme.tr("event.new_short") }) : null
        readonly property var days: {
            if (!fresh)
                return [];
            const sunday = menu.calendar.add(monday, 6);
            const others = menu.calendar.events.filter(e => e.first <= sunday && e.last >= monday && e.uid !== menu.editing?.uid);
            return Array.from({ length: 7 }, (_, i) => {
                const day = menu.calendar.add(monday, i);
                const all = menu.calendar.on(day, menu.saved && !menu.editing ? others : [...others, fresh]);
                // three fit, and the new one is always one of them
                const rest = all.filter(e => !e.fresh).slice(0, 2);
                const shown = all.length > 3 && all.some(e => e.fresh) ? all.filter(e => e.fresh || rest.includes(e)) : all.slice(0, 3);
                return { day: day, shown: shown, more: all.length - shown.length, chosen: fresh.first <= day && day <= fresh.last };
            });
        }
        Repeater {
            model: week.days
            Rectangle {
                id: cell
                required property var modelData
                required property int index
                readonly property bool isToday: modelData.day === menu.today
                x: 2 + index * (week.width - 2) / 7
                y: 2
                z: 7 - index
                width: (week.width - 2) / 7 - 2
                height: week.height - 4
                radius: 3
                topLeftRadius: index === 0 ? 12 : 3
                bottomLeftRadius: index === 0 ? 12 : 3
                topRightRadius: index === 6 ? 12 : 3
                bottomRightRadius: index === 6 ? 12 : 3
                color: modelData.chosen ? Theme.mix(Theme.bg, Theme.steel, 0.3) : index >= 5 ? Theme.mix(Theme.bg, Theme.bgAlt, 0.45) : Theme.bg
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 3
                    spacing: 2
                    Label { height: 20; text: menu.calendar.weekdayName(cell.modelData.day).slice(0, 2); size: 9; font.weight: Font.ExtraBold; color: Theme.comment }
                    Rectangle {
                        width: 20
                        height: 20
                        radius: 10
                        color: cell.isToday ? Theme.accent : "transparent"
                        Label { anchors.centerIn: parent; text: Number(cell.modelData.day.slice(8)); size: 12; font.weight: Font.Bold; color: cell.isToday ? Theme.bg : cell.modelData.day < menu.today ? Theme.fgMuted : Theme.fg }
                    }
                    Label { visible: cell.modelData.more > 0; height: 20; text: "+" + cell.modelData.more; size: 9; color: Theme.comment }
                }
                Column {
                    x: 3
                    y: 26
                    width: parent.width - 6
                    spacing: 3
                    Repeater {
                        model: cell.modelData.shown
                        Item {
                            id: line
                            required property var modelData
                            width: parent.width
                            height: 14
                            opacity: modelData.fresh ? 1 : 0.75
                            EventChip {
                                event: line.modelData
                                day: cell.modelData.day
                                column: cell.index
                                small: true
                                overlap: 4
                                fresh: line.modelData.fresh ?? false
                                over: !fresh && line.modelData.end <= menu.now
                                ink: menu.calendar.color(line.modelData.cal)
                            }
                        }
                    }
                }
            }
        }
    }

    Item { width: 1; height: 8 }
    Row {
        readonly property bool ownEntrance: true
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: 26
        Repeater {
            model: menu.calendar.cals
            Item {
                id: choice
                required property var modelData
                required property int index
                width: face.width
                height: face.height + 20
                RoundChoice {
                    id: face
                    code: choice.modelData.glyph
                    name: choice.modelData.name
                    ink: choice.modelData.color
                    size: 58
                    nameSize: 13
                    on: menu.owner === choice.modelData.id
                    onClicked: { menu.owner = choice.modelData.id; what.focusInput(); }
                }
                Row {
                    anchors { horizontalCenter: parent.horizontalCenter; top: face.bottom; topMargin: 4 }
                    spacing: 3
                    opacity: 0.7
                    Keycap { text: "alt"; height: 15 }
                    Keycap { text: choice.modelData.name[0].toUpperCase(); height: 15 }
                }
                PopIn { id: pop; target: choice; delay: choice.index * 70 }
                Connections { target: menu; function onOpened(): void { pop.begin(); } }
            }
        }
    }
    Item { width: 1; height: 10 }
    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: 6
        Icon { anchors.verticalCenter: parent.verticalCenter; width: 24; code: 0xF009A; color: Theme.comment }
        Repeater {
            model: menu.alarms
            Segment {
                id: reminder
                required property string modelData
                required property int index
                activeFocusOnTab: false
                width: Math.max(64, implicit.width + 24)
                TextMetrics { id: implicit; font { family: Theme.font; pixelSize: 13 } text: reminder.modelData }
                text: modelData
                active: menu.alarm === index
                onClicked: { menu.pickAlarm(index); what.focusInput(); }
            }
        }
    }
    Centered {
        topPadding: 12
        size: 13
        color: menu.problem ? Theme.red : Theme.comment
        text: menu.problem || (menu.saved ? Theme.tr("event.to_nextcloud", { name: menu.calendar.cals[menu.index]?.name ?? "" })
            : Theme.tr(menu.editing ? "event.hint_edit" : "event.hint_new"))
    }
}
