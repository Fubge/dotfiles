"""Rings the kitchen timers (timers.py) for the slate shell: a notification that
stays (+5 min / Off) and a soft chime, up to three times or until it is closed.

Runs as long as the shell does, so timers ring with every menu closed. While none
runs it sleeps. Lines in and out: backend.py.
"""
import os
import subprocess
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import timers  # noqa: E402
from backend import Helper  # noqa: E402
from gi.repository import Gio, GLib  # noqa: E402
from i18n import T  # noqa: E402

NOTIFY = ("org.freedesktop.Notifications", "/org/freedesktop/Notifications",
          "org.freedesktop.Notifications")
SOUND = os.path.expanduser("~/.local/share/sounds/slate/timer.oga")
RINGS = 3                   # the sound plays this often unless stopped
RING_GAP = 1500             # ms of quiet between two rings
SNOOZE = 5 * 60


class Timers(Helper):
    def __init__(self):
        super().__init__()
        self.bus = Gio.bus_get_sync(Gio.BusType.SESSION)
        self.rings = {}         # notification id -> {"timer", "left", "proc"}
        self.wait = None
        for sig in ("ActionInvoked", "NotificationClosed"):
            self.bus.signal_subscribe(None, NOTIFY[2], sig, NOTIFY[1], None,
                                      Gio.DBusSignalFlags.NONE, self.on_signal)
        self.check()

    def state(self):
        s = timers.load()
        s["timers"].sort(key=timers.left)
        s["presets"] = [dict(name=n, minutes=m, icon=i, color=c) for n, m, i, c in timers.PRESETS]
        return s

    # ------------------------------------------------------------- waiting
    def check(self):
        """Ring what is due, then sleep until the next one: at most 1 s at a
        time, because GLib's clock stands still while the laptop is suspended."""
        if self.wait:
            GLib.source_remove(self.wait)
            self.wait = None
        s, now = timers.load(), time.time()
        due = [t for t in s["timers"] if "end" in t and t["end"] <= now]
        if due:
            s["timers"] = [t for t in s["timers"] if t not in due]
            s["ringing"] += [dict(t, at=now) for t in due]
            timers.save(s)
            for t in due:
                self.ring(t)
        ends = [t["end"] - now for t in s["timers"] if "end" in t]
        if ends:
            self.wait = GLib.timeout_add(int(max(0, min(1, *ends)) * 1000) + 5, self.waited)
        self.update()

    def waited(self):
        self.wait = None
        self.check()
        return False

    # ------------------------------------------------------------- ringing
    def ring(self, t):
        name = t["label"] or T("timer.name")
        try:
            nid = self.bus.call_sync(*NOTIFY, "Notify", GLib.Variant("(susssasa{sv}i)", (
                "Timer", 0, "alarm-symbolic",
                T("timer.done_title", icon=t["icon"] or timers.BELL, name=name),
                T("timer.done_body", time=timers.words(t["total"])),
                ["default", T("timer.stop"), "snooze", T("timer.snooze"), "off", T("timer.stop")],
                {"urgency": GLib.Variant("y", 2)}, -1)),
                GLib.VariantType("(u)"), Gio.DBusCallFlags.NONE, 2000, None).unpack()[0]
        except GLib.Error:
            nid = -int(time.time() * 1000)
        self.rings[nid] = {"timer": t, "left": RINGS, "proc": None}
        self.play(nid)

    def play(self, nid):
        r = self.rings.get(nid)
        if not r or r["left"] <= 0:
            return False
        r["left"] -= 1
        try:
            r["proc"] = subprocess.Popen(["pw-play", SOUND], stdout=subprocess.DEVNULL,
                                         stderr=subprocess.DEVNULL)
        except OSError:
            return False
        GLib.child_watch_add(GLib.PRIORITY_DEFAULT, r["proc"].pid,
                             lambda *_a: GLib.timeout_add(RING_GAP, self.play, nid))
        return False

    def silence(self, nid):
        r = self.rings.pop(nid, None)
        if r is None:
            return None
        if r["proc"] and r["proc"].poll() is None:
            r["proc"].terminate()
        s = timers.load()
        s["ringing"] = [x for x in s["ringing"] if x["id"] != r["timer"]["id"]]
        timers.save(s)
        self.soon()
        return r

    def on_signal(self, _c, _s, _p, _i, signal, params):
        r = self.silence(params.unpack()[0])
        if r and signal == "ActionInvoked" and params.unpack()[1] == "snooze":
            timers.add(r["timer"]["label"], SNOOZE, r["timer"]["icon"])
            self.check()

    def do_silence(self):
        for nid in list(self.rings):
            self.silence(nid)
            if nid > 0:
                self.bus.call(*NOTIFY, "CloseNotification", GLib.Variant("(u)", (nid,)), None,
                              Gio.DBusCallFlags.NONE, 1000, None, None)
        s = timers.load()               # also those from before a restart
        s["ringing"] = []
        timers.save(s)
        self.soon()

    # ---------------------------------------------------------------- menu
    @staticmethod
    def read(text):
        """(label, seconds, icon) of what was typed; "Pizza" alone is the preset."""
        name, sec = timers.parse(text)
        preset = next((p for p in timers.PRESETS if p[0].lower() == name.lower()), None)
        return name, sec or (preset[1] * 60 if preset else 0), preset[2] if preset else ""

    def do_parse(self, text):
        name, sec, icon = self.read(text)
        self.send(parsed=dict(text=text, name=name, seconds=sec, icon=icon))

    def do_start(self, text, seconds=None):
        """seconds: set with the mouse wheel or the arrows, wins over the text"""
        name, sec, icon = self.read(text)
        self.start(name, sec if seconds is None else seconds, icon)

    def do_preset(self, index):
        name, minutes, icon, _color = timers.PRESETS[index]
        self.start(name, minutes * 60, icon)

    def start(self, name, sec, icon):
        if sec <= 0:
            self.send(refused=True)
            return
        timers.add(name, sec, icon)
        self.check()
        self.send(started=dict(name=name or T("timer.name"),
                               at=time.strftime("%H:%M", time.localtime(time.time() + sec))))

    def do_change(self, id, how):
        timers.change(id, {"pause": timers.pause, "plus": timers.plus, "stop": lambda _t: False}[how])
        self.check()


if __name__ == "__main__":
    Timers().run()
