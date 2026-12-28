// The shared calendars for CalendarMenu and EventMenu, from calendar-backend.py, and
// the words for days and times. A day is an ISO string ("2026-11-20"): they compare
// and sort by themselves; first / last are an event's days, start / end its times (ms).
import QtQuick
import "../ui"

Backend {
    id: data
    name: "calendar"
    readonly property var cals: state.cals ?? []
    readonly property var events: state.events ?? []

    // ------------------------------------------------------------- days
    function iso(d: date): string {
        return d.getFullYear() + "-" + String(d.getMonth() + 1).padStart(2, "0") + "-" + String(d.getDate()).padStart(2, "0");
    }
    function parse(day: string): date {
        const [y, m, d] = day.split("-").map(Number);
        return new Date(y, m - 1, d);
    }
    function today(): string { return iso(new Date()); }
    function add(day: string, n: int): string {
        const d = parse(day);
        d.setDate(d.getDate() + n);             // by calendar: safe over clock changes
        return iso(d);
    }
    function between(a: string, b: string): int {
        return Math.round((parse(b) - parse(a)) / 86400000);
    }
    function weekday(day: string): int { return (parse(day).getDay() + 6) % 7; }     // 0 = Monday

    // ------------------------------------------------------------ events
    function color(index: int): color { return cals[index]?.color ?? Theme.slate; }
    // a day's events the way they are listed: long ones first
    function on(day: string, list: var): var {
        return list.filter(e => e.first <= day && day <= e.last)
            .sort((a, b) => (b.long - a.long) || (a.start - b.start) || (b.allday - a.allday) || (a.uid < b.uid ? -1 : 1));
    }

    // ------------------------------------------------------------- words
    function words(key: string): var { return Theme.strings["cal." + key] ?? []; }
    function month(day: string): string { return words("months")[parse(day).getMonth()] ?? ""; }
    function monthShort(day: string): string { return words("months_short")[parse(day).getMonth()] ?? ""; }
    function dayMonth(day: string): string {
        return Theme.tr("cal.day_month", { d: parse(day).getDate(), month: month(day) });
    }
    function weekdayName(day: string): string { return words("weekdays")[weekday(day)] ?? ""; }
    function near(day: string): string {        // "Today", "Tomorrow", ... or ""
        const key = { "-1": "yesterday", "0": "today", "1": "tomorrow", "2": "day_after" }[between(today(), day)];
        return key ? Theme.tr("cal." + key) : "";
    }
    function dateText(day: string): string {
        return Theme.tr("cal.date", { wd: words("weekdays_short")[weekday(day)], d: parse(day).getDate(), mon: monthShort(day) });
    }
    function until(time: real, now: real): string {
        const mins = Math.round((time - now) / 60000);
        if (mins <= 0)
            return Theme.tr("cal.now");
        if (mins < 60)
            return Theme.tr("cal.in_min", { n: mins });
        if (mins < 1440) {
            const h = Math.floor(mins / 60), m = mins % 60;
            return h < 3 && m >= 10 ? Theme.tr("cal.in_hm", { h: h, m: String(m).padStart(2, "0") })
                : Theme.tr("cal.in_h", { n: Math.round(mins / 60) });
        }
        const days = between(iso(new Date(now)), iso(new Date(time)));
        return days === 1 ? Theme.tr("cal.tomorrow_lc") : Theme.tr("cal.in_days", { n: days });
    }
    function left(time: real, now: real): string {
        const mins = Math.max(1, Math.round((time - now) / 60000));
        return mins < 60 ? Theme.tr("cal.left_min", { n: mins })
            : Theme.tr("cal.left_hm", { h: Math.floor(mins / 60), m: String(mins % 60).padStart(2, "0") });
    }
}
