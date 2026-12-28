"""What "Kino morgen 20 Uhr" means: the German one-liner of the new event menu
(~/.config/quickshell/slate/menus/EventMenu.qml), read by calendar-backend.py.

    Kino morgen 20 Uhr                  tomorrow 20:00-21:00
    Zahnarzt 24.11. 14:30 für 30 min    that day, 14:30-15:00
    Fr 18-20 Grillen bei Oma            next Friday 18:00-20:00
    Urlaub 10.12.-14.12.                all-day, five days
    Pizza in 3 Tagen abends             19:00
    Wäsche                              all-day on the preset day (today)

Try it: python3 ~/.local/lib/popup/event_text.py "Kino morgen 20 Uhr"
"""
import datetime as dt
import re
import sys

import cal

DEFAULT_LENGTH = dt.timedelta(hours=1)

WEEKDAYS = {"montag": 0, "mo": 0, "dienstag": 1, "di": 1, "mittwoch": 2, "mi": 2,
            "donnerstag": 3, "do": 3, "freitag": 4, "fr": 4, "samstag": 5, "sa": 5,
            "sonnabend": 5, "sonntag": 6}
DAYTIMES = {"morgens": 8, "vormittags": 10, "mittags": 12, "nachmittags": 15,
            "abends": 19, "nachts": 22}
MONTHS = {m.lower(): i + 1 for i, m in enumerate(cal.MONTHS)}
MONTHS.update({m.lower().rstrip("."): i + 1 for i, m in enumerate(cal.MONTHS_SHORT)})
MONTHS["maerz"] = 3
FILLER = {"am", "um", "von", "bis", "ab", "für", "den", "ganztägig", "ganztags", "in"}


class Parsed:
    def __init__(self):
        self.title = ""
        self.date = None
        self.end_date = None       # all-day ranges, inclusive
        self.start = None          # dt.time
        self.end = None            # dt.time
        self.length = None         # timedelta
        self.allday_word = False
        self.chips = []


def _year_for(day, month, today):
    try:
        d = dt.date(today.year, month, day)
    except ValueError:
        return None
    if d < today - dt.timedelta(days=1):
        try:
            d = dt.date(today.year + 1, month, day)
        except ValueError:
            return None
    return d


def _date(day, month, year, today):
    try:
        day, month = int(day), int(month)
        if year:
            year = int(year)
            year += 2000 if year < 100 else 0
            return dt.date(year, month, day)
        return _year_for(day, month, today)
    except (ValueError, TypeError):
        return None


def parse(text, today, preset=None):
    """German one-liner -> Parsed. Matches are cut out of the text (left to
    right through the patterns below); what remains is the title."""
    p = Parsed()
    s = " " + text + " "
    low = s.lower()

    def take(pattern, fn):
        nonlocal s, low
        for m in list(re.finditer(pattern, low)):
            if fn(m) is not False:
                p.chips.append(s[m.start():m.end()].strip())
                s = s[:m.start()] + " " * (m.end() - m.start()) + s[m.end():]
                low = s.lower()
                return True
        return False

    B = r"(?<![\w.:])"           # word start, not inside a number
    E = r"(?![\w])"

    # date ranges: 10.12.-14.12.(2026)
    def date_range(m):
        a = _date(m["d1"], m["m1"], m["y1"] or m["y2"], today)
        b = _date(m["d2"], m["m2"], m["y2"], today)
        if not a or not b:
            return False
        if b < a:
            b = _date(m["d2"], m["m2"], str(a.year + 1), today)
        p.date, p.end_date = a, b
    take(B + r"(?P<d1>\d{1,2})\.(?P<m1>\d{1,2})\.(?P<y1>\d{2,4})?\s*(?:-|–|bis)\s*"
         r"(?P<d2>\d{1,2})\.(?P<m2>\d{1,2})\.?(?P<y2>\d{4})?" + E, date_range)

    # the weekend: "kommendes Wochenende", "am Wochenende", "dieses Wochenende"
    # -> Sat-Sun; a weekday range in the same text ("... von Fr bis So") wins
    # and is counted from that weekend's week
    weekend = None
    if p.date is None:
        def wkend(m):
            nonlocal weekend
            ahead = (5 - today.weekday()) % 7
            if today.weekday() == 6:                # Sunday: "dieses" = today's
                ahead = -1 if (m["this"] and not m["n"]) else 6
            if m["n"] and m["n"].startswith("über"):
                ahead += 7
            weekend = today + dt.timedelta(days=ahead)
        take(B + r"(?:am\s+|übers?\s+|an\s+dem\s+)?(?:(?P<this>dieses|diesem)\s+|"
             r"(?P<n>(?:über)?nächste[ns]?|kommende[ns]?)\s+)?wochenende" + E, wkend)

    # weekday ranges: Fr-So, von Freitag bis Sonntag, nächsten Mo bis Mi
    if p.date is None:
        days = dict(WEEKDAYS, so=6)           # "so" alone is a word, in a range Sunday
        names = "|".join(sorted(days, key=len, reverse=True))

        def wd_range(m):
            a, b = days[m["w1"]], days[m["w2"]]
            if weekend:
                start = weekend - dt.timedelta(days=5) + dt.timedelta(days=a)
            else:
                start = today + dt.timedelta(days=(a - today.weekday()) % 7 or 7)
                if m["n"] and m["n"].startswith("übernächst"):
                    start += dt.timedelta(days=7)
            p.date = start
            p.end_date = start + dt.timedelta(days=(b - a) % 7)
        take(B + r"(?:von\s+|am\s+)?(?P<n>(?:über)?nächsten?\s+|kommenden?\s+)?(?P<w1>" + names
             + r")\.?\s*(?:-|–|bis)\s*(?:zum\s+)?(?P<w2>" + names + r")\.?" + E, wd_range)
    if p.date is None and weekend:
        p.date, p.end_date = weekend, weekend + dt.timedelta(days=1)

    # explicit dates: 24.11. / 24.11.2026 / 24.11 / 24. November
    def explicit(m):
        d = _date(m["d"], m["m"], m["y"], today)
        if not d:
            return False
        p.date = d
    if p.date is None:
        take(B + r"(?:am\s+)?(?P<d>\d{1,2})\.(?P<m>\d{1,2})\.(?P<y>\d{4}|\d{2}(?!\d))?" + E, explicit) or \
            take(B + r"(?:am\s+)?(?P<d>\d{1,2})\.(?P<m>1[0-2]|0?[1-9])(?P<y>)(?![\d.:])(?!\s*uhr)", explicit)
    if p.date is None:
        names = "|".join(sorted(MONTHS, key=len, reverse=True))

        def named(m):
            d = _date(m["d"], MONTHS[m["m"].rstrip(".")], m["y"], today)
            if not d:
                return False
            p.date = d
        take(B + r"(?:am\s+)?(?P<d>\d{1,2})\.?\s*(?P<m>" + names + r")\.?(?:\s+(?P<y>\d{4}))?" + E,
             named)

    # relative days
    if p.date is None:
        rel = {"heute": 0, "morgen": 1, "übermorgen": 2, "uebermorgen": 2}

        def relative(m):
            p.date = today + dt.timedelta(days=rel[m[1]])
        take(B + r"(heute|übermorgen|uebermorgen|morgen)" + E, relative)
    if p.date is None:
        def in_days(m):
            n = int(m[1])
            unit = m[2]
            p.date = today + dt.timedelta(days=n * (7 if unit.startswith("woche") else 1))
        take(B + r"in\s+(\d{1,3})\s+(tag|tagen|woche|wochen)" + E, in_days)
    if p.date is None:
        def next_week(m):
            p.date = today + dt.timedelta(days=7 - today.weekday())
        take(B + r"(?:nächste|nächsten|kommende)\s+woche" + E, next_week)
    if p.date is None:
        names = "|".join(sorted(WEEKDAYS, key=len, reverse=True))

        def weekday(m):
            word = m["w"]
            if word in ("mo", "di", "mi", "do", "fr", "sa") and not (m["n"] or m["dot"] or m["am"]
                                                                    or re.match(r"\s*\d", low[m.end():])):
                return False       # "do" / "mi" alone could be a word
            wd = WEEKDAYS[word]
            ahead = (wd - today.weekday()) % 7 or 7
            if m["n"] and ahead < 7 and m["n"].startswith(("übernächst",)):
                ahead += 7
            p.date = today + dt.timedelta(days=ahead)
        take(B + r"(?P<am>am\s+)?(?P<n>(?:über)?nächsten?\s+|kommenden?\s+)?(?P<w>" + names
             + r")(?P<dot>\.)?" + E, weekday)

    # length: für 2 Std, 30 min, für 1,5 h ("20h" alone is a time)
    def length(m):
        n = float(m["n"].replace(",", "."))
        unit = m["u"]
        p.length = dt.timedelta(minutes=n) if unit.startswith("min") else dt.timedelta(hours=n)
    take(B + r"für\s+(?P<n>\d+(?:[.,]\d+)?)\s*(?P<u>min|minuten|std|stunden?|h)" + E, length) or \
        take(B + r"(?P<n>\d+(?:[.,]\d+)?)\s*(?P<u>min|minuten|std|stunden?)" + E, length)

    # time ranges: 18-20, 18:30–20 Uhr, von 9 bis 11.30
    def time_range(m):
        h1, h2 = int(m["h1"]), int(m["h2"])
        m1, m2 = int(m["m1"] or 0), int(m["m2"] or 0)
        if h1 > 24 or h2 > 24 or m1 > 59 or m2 > 59:
            return False
        p.start, p.end = dt.time(h1 % 24, m1), dt.time(h2 % 24, m2)
    if p.date is None or p.end_date is None:
        take(B + r"(?:von\s+)?(?P<h1>\d{1,2})(?:[:.](?P<m1>\d{2}))?\s*(?:uhr\s*)?(?:-|–|bis)\s*"
             r"(?P<h2>\d{1,2})(?:[:.](?P<m2>\d{2}))?(?:\s*uhr)?" + E, time_range)

    # single time: 20 Uhr, 20:15, um 9, 9.30 Uhr, 20h
    if p.start is None:
        def single(m):
            h, mi = int(m["h"]), int(m["m"] or 0)
            if h > 24 or mi > 59:
                return False
            p.start = dt.time(h % 24, mi)
        take(B + r"(?:um\s+)?(?P<h>\d{1,2})(?:[:.](?P<m>\d{2}))?\s*(?:uhr|h)" + E, single) or \
            take(B + r"(?:um\s+)?(?P<h>\d{1,2}):(?P<m>\d{2})" + E, single) or \
            take(B + r"um\s+(?P<h>\d{1,2})(?P<m>)" + E, single)
    if p.start is None:
        def daytime(m):
            p.start = dt.time(DAYTIMES[m[1]], 0)
        take(B + r"(" + "|".join(DAYTIMES) + r")" + E, daytime)

    def allday(m):
        p.allday_word = True
    take(B + r"(ganztägig|ganztags|den ganzen tag|ganzer tag)" + E, allday)

    words = [w for w in s.split()]
    while words and words[-1].lower().strip(",.") in FILLER:
        words.pop()
    while words and words[0].lower().strip(",.") in FILLER:
        words.pop(0)
    title = " ".join(words).strip(" ,-–")
    # spoken lead-ins: "ich will mein Auto fertig machen" -> "Auto fertig machen"
    title = re.sub(r"^(?:ich\s+)?(?:will|muss|möchte|sollte|werde|wollte|würde\s+gern|"
                   r"möchte\s+gern|hab\s+vor|habe\s+vor)?\s*(?:noch\s+|mal\s+|gern\s+)*"
                   r"(?:mein|meine|meinen|meinem|meiner|unser|unsere|unseren)?\s+",
                   "", " " + title if not title.lower().startswith("ich ") else title,
                   flags=re.I).strip() or title
    title = re.sub(r"\s+([,.!?])", r"\1", title)
    p.title = title[:1].upper() + title[1:]
    if p.date is None:
        p.date = preset or today
    return p


class Plan:
    """What will be saved: start/end as datetimes or dates (all-day)."""

    def __init__(self, p):
        self.title = p.title
        self.allday = p.start is None or p.allday_word or p.end_date is not None
        if self.allday:
            self.start = p.date
            self.end = (p.end_date or p.date) + dt.timedelta(days=1)
        else:
            self.start = dt.datetime.combine(p.date, p.start, cal.TZ)
            if p.end is not None:
                end = dt.datetime.combine(p.date, p.end, cal.TZ)
                if end <= self.start:
                    end += dt.timedelta(days=1)
            else:
                end = self.start + (p.length or DEFAULT_LENGTH)
            self.end = end


if __name__ == "__main__":
    for t in sys.argv[1:]:
        pl = Plan(parse(t, dt.date.today()))
        print(f"{t!r:45} -> {pl.title!r:22} {pl.start} .. {pl.end}"
              + ("  (all day)" if pl.allday else ""))
