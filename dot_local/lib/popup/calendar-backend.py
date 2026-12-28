"""The two shared calendars (cal.py) for the slate shell's calendar and event
menus. Lines in and out: backend.py.

The state holds every occurrence of 2.5 years around one month, so paging and
picking days needs no round trip; `window` moves it. A change on disk (every
sync, a new event) sends it again.
"""
import datetime as dt
import os
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import cal  # noqa: E402
import event_text  # noqa: E402
from backend import Helper  # noqa: E402
from gi.repository import Gio, GLib  # noqa: E402
from i18n import T  # noqa: E402

BEFORE, AFTER = 370, 560        # days around the month in view
SYNC_EVERY = 120                # s: opening a menu syncs when the last one is older
SETTLE = 350                    # ms: a sync writes many files

# reminder choices: (label, timedelta before the start, or None)
TIMED = [(T("event.alarm_none"), None), (T("event.alarm_15"), dt.timedelta(minutes=-15)),
         (T("event.alarm_1h"), dt.timedelta(hours=-1)), (T("event.alarm_1d"), dt.timedelta(days=-1))]
ALLDAY = [(T("event.alarm_none"), None), (T("event.alarm_day9"), dt.timedelta(hours=9)),
          (T("event.alarm_eve18"), dt.timedelta(hours=-6)), (T("event.alarm_2d"), dt.timedelta(days=-2))]


def ms(t):
    return int(t.timestamp() * 1000)


def span(start, end, allday):
    """What the menus need to draw something: bounds in ms, first and last day."""
    if allday:
        s, e = (dt.datetime.combine(d, dt.time(), cal.TZ) for d in (start, end))
    else:
        s, e = start, max(start, end)
    last = (e - dt.timedelta(seconds=1)).date() if e > s else s.date()
    return dict(start=ms(s), end=ms(e), first=s.date().isoformat(), last=last.isoformat(),
                allday=allday, long=allday or e - s >= dt.timedelta(days=1),
                clock="" if allday else f"{s:%H:%M}")


class Calendars(Helper):
    def __init__(self):
        super().__init__()
        self.month = dt.date.today().replace(day=1)
        self.synced = 0
        self.settle = None
        self.edit_when = None
        self.watch()
        self.update()

    def watch(self):
        self.monitors = []
        for c in cal.calendars():
            m = Gio.File.new_for_path(c.path).monitor_directory(Gio.FileMonitorFlags.NONE, None)
            m.connect("changed", self.on_change)
            self.monitors.append(m)

    def on_change(self, *_a):
        if self.settle:
            GLib.source_remove(self.settle)
        self.settle = GLib.timeout_add(SETTLE, self.settled)

    def settled(self):
        self.settle = None
        self.update()
        return False

    def state(self):
        cals = cal.calendars()
        index = {c.id: i for i, c in enumerate(cals)}
        a = dt.datetime.combine(self.month - dt.timedelta(days=BEFORE), dt.time(), cal.TZ)
        b = a + dt.timedelta(days=BEFORE + AFTER)
        out = []
        for o in cal.occurrences(a, b):
            out.append(dict(span(o.start, o.end, o.allday), cal=index.get(o.cal.id, 0),
                            uid=o.event.uid, at=o.bounds()[0].isoformat(), title=o.summary,
                            place=o.location, time=o.time_text(), series=bool(o.event.rrule),
                            bell=bool(o.event.alarms)))
        return dict(cals=[dict(id=c.id, name=c.name, glyph=ord(c.glyph), color=c.color)
                          for c in cals],
                    own=next((i for i, c in enumerate(cals) if c.own), 0),
                    first=a.date().isoformat(), last=b.date().isoformat(), events=out,
                    alarms=dict(timed=[x[0] for x in TIMED], allday=[x[0] for x in ALLDAY]))

    # ------------------------------------------------------------ calendar
    def do_sync(self):
        if not self.monitors:           # the first sync made the folders
            self.watch()
        if time.time() - self.synced > SYNC_EVERY:
            self.synced = time.time()
            cal.sync()

    def do_window(self, month):
        self.month = dt.date.fromisoformat(month)
        self.update()

    def do_shift(self, uid, at, days):
        o = cal.find(uid, at)
        if o:
            cal.shift(o, days)
        self.update()

    def do_delete(self, uid, at):
        o = cal.find(uid, at)
        if o:
            cal.delete(o)
        self.update()

    # --------------------------------------------------------------- event
    @staticmethod
    def plan(what, when, preset):
        """(Plan, recognized words, words "Wann?" could not place). With an empty
        "Wann?" the date words are looked for in the title."""
        today = dt.date.today()
        preset = dt.date.fromisoformat(preset) if preset else None
        unknown = ""
        if when.strip():
            p = event_text.parse(when, today, preset)
            unknown = p.title
            title = " ".join(what.split())
            p.title = title[:1].upper() + title[1:]
        else:
            p = event_text.parse(what, today, preset)
        return event_text.Plan(p), p.chips, unknown

    def do_plan(self, what, when, preset=""):
        pl, chips, unknown = self.plan(what, when, preset)
        self.send(plan=dict(span(pl.start, pl.end, pl.allday), title=pl.title, chips=chips,
                            unknown=unknown,
                            time="" if pl.allday else f"{pl.start:%H:%M} – {pl.end:%H:%M}"))

    def do_edit(self, uid, at):
        """The event written out the way it would be typed, so the same parser
        reads it back ("20.11.2026 20:00-20:15")."""
        o = cal.find(uid, at)
        if not o:
            self.send(edit=None)
            return
        if o.allday:
            last = o.end - dt.timedelta(days=1)
            when = f"{o.start.day}.{o.start.month}.{o.start.year}"
            if last > o.start:
                when += f"-{last.day}.{last.month}.{last.year}"
        else:
            when = f"{o.start.day}.{o.start.month}.{o.start.year} {o.start:%H:%M}-{o.end:%H:%M}"
        self.edit_when = when           # left alone: the times stay exactly as they are
        # the choice that matches its first alarm; -1: it has another one
        alarm = 0
        if o.event.alarms:
            first = next((a for a in o.event.alarms if isinstance(a, dt.timedelta)), None)
            choices = ALLDAY if o.allday else TIMED
            alarm = next((i for i, c in enumerate(choices) if c[1] is not None and c[1] == first), -1)
        self.send(edit=dict(uid=uid, at=at, what=o.summary, when=when, where=o.location,
                            alarm=alarm, series=bool(o.event.rrule), calendar=o.cal.id,
                            name=o.cal.name, day=o.bounds()[0].date().isoformat()))

    def do_save(self, what, when, where, preset, calendar, alarm, touched, uid="", at=""):
        pl, _chips, _unknown = self.plan(what, when, preset)
        where = " ".join(where.split())
        choice = (ALLDAY if pl.allday else TIMED)[alarm][1] if alarm >= 0 else None
        try:
            if uid:
                o = cal.find(uid, at)
                times = {} if when == self.edit_when else dict(
                    start=pl.start, end=pl.end, allday=pl.allday)
                if not o or not cal.update(o, title=pl.title, location=where, cal_id=calendar,
                                           alarm=choice if touched else ..., **times):
                    raise OSError(0, T("event.gone"))
            else:
                cal.add(calendar, pl.title, pl.start, pl.end, pl.allday, where, choice)
        except OSError as e:
            self.send(failed=e.strerror)
            return
        self.update()
        day = pl.start.date() if isinstance(pl.start, dt.datetime) else pl.start
        self.send(saved=day.isoformat())


if __name__ == "__main__":
    Calendars().run()
