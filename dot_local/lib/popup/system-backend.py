"""Helper of the system menu (menus/SystemMenu.qml): reads and changes the settings
(settings.py), and arranges the screens. Out: `state`, see state() below, and
{"settled": true} once a change of the screens is through.

Hyprland reads the settings through hypr/settings.lua; `eval Slate.apply(section)`
makes it look again. Risky display changes undo themselves after CONFIRM_SECONDS
unless one says "keep" - that counts here, so it works with a black screen too.
"""
import os
import shutil
import subprocess
import threading

from gi.repository import GLib

import hypr
import nightlight as nl
import settings
from backend import Helper
from i18n import T, dec

BIN = os.path.expanduser("~/.local/bin/")
INTERNAL = "eDP-1"
CONFIRM_SECONDS = 15

# Scale steps. Hyprland only takes a scale that leaves the logical size whole
# and rounds any other to the next one that does (1.5 on 2560x1440 gives
# 1706.67 px and turns into 1.6), so each screen only offers the steps its
# mode divides evenly: 2880x1800 has 1.5, 2560x1440 has 4/3 (1920x1080).
SCALES = [1.0, 1.25, 4 / 3, 1.5, 1.6, 1.75, 2.0]


def scales_for(m):
    def whole(px, s):
        return abs(px / s - round(px / s)) < 1e-6
    fit = [s for s in SCALES if whole(m["width"], s) and whole(m["height"], s)]
    if len(fit) > 5 and 1.25 in fit and 1.5 in fit:
        fit.remove(4 / 3)   # five fit in the row; 1.25 and 1.5 sit either side
    return fit


IDLE_VALUES = [0, 30, 60, 90, 120, 150, 180, 240, 270, 300, 330, 360, 600, 900, 1200,
               1800, 2700, 3600, 5400, 7200]
IDLE_DEFAULTS = {"ac": {"dim": 150, "lock": 300, "off": 330, "suspend": 1800},
                 "battery": {"dim": 120, "lock": 240, "off": 270, "suspend": 900}}
PROFILES = {"performance": T("power.performance"), "balanced": T("power.balanced"),
            "power-saver": T("power.saver")}


def run(argv, timeout=4):
    try:
        return subprocess.run(argv, capture_output=True, text=True, timeout=timeout).stdout
    except (OSError, subprocess.TimeoutExpired):
        return ""


def idle_text(s):
    if s <= 0:
        return T("sys.never")
    if s < 60:
        return f"{s} s"
    if s >= 3600 and s % 1800 == 0:
        h = s / 3600
        return (f"{h:.0f} h" if h == int(h) else dec(f"{h:.1f} h"))
    m = s / 60
    return f"{m:.0f} min" if m == int(m) else dec(f"{m:.1f} min")


def on_ac():
    for ps in os.listdir("/sys/class/power_supply"):
        base = os.path.join("/sys/class/power_supply", ps)
        try:
            if (open(base + "/type").read().strip() == "Mains"
                    and open(base + "/online").read().strip() == "1"):
                return True
        except OSError:
            pass
    return False


def start(*argv):
    subprocess.Popen([BIN + argv[0], *argv[1:]], start_new_session=True,
                     stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def idle_steps(source):
    saved = settings.get("idle").get(source, {})
    return {k: int(saved.get(k, v)) for k, v in IDLE_DEFAULTS[source].items()}


# ------------------------------------------------------------------ monitors
def monitors():
    return [m for m in hypr.read("j/monitors all", []) if isinstance(m, dict)]


def short_name(m):
    if m["name"] == INTERNAL:
        return "Laptop"
    return m.get("model") or m["description"] or m["name"]


def mode_table(m):
    """{(w, h): {rounded Hz: "99.95"}} from the monitor's available modes."""
    table = {}
    for s in m.get("availableModes", []):
        try:
            res, hz = s.removesuffix("Hz").split("@")
            w, h = map(int, res.split("x"))
        except ValueError:
            continue
        rates = table.setdefault((w, h), {})
        r = round(float(hz))
        if r not in rates or float(hz) > float(rates[r]):
            rates[r] = hz
    return table


def current_mode(m):
    table = mode_table(m)
    rates = table.get((m["width"], m["height"]), {})
    hz = rates.get(round(m["refreshRate"]), f"{m['refreshRate']:.2f}")
    return f"{m['width']}x{m['height']}@{hz}"


def derive_position(m, mons):
    """Where an external screen sits now, relative to the laptop panel."""
    if m.get("disabled"):
        return "off"
    if m.get("mirrorOf", "none") not in ("none", "", None):
        return "mirror"
    lap = next((x for x in mons if x["name"] == INTERNAL and not x.get("disabled")), None)
    if not lap:
        return "right"
    lw = lap["width"] / lap["scale"]
    lh = lap["height"] / lap["scale"]
    w = m["width"] / m["scale"]
    h = m["height"] / m["scale"]
    if m["x"] >= lap["x"] + lw:
        return "right"
    if m["x"] + w <= lap["x"]:
        return "left"
    if m["y"] + h <= lap["y"]:
        return "above"
    return "below"


def refit_position(entry, m, mons):
    """A new mode or scale changes a screen's logical size. Exact coordinates
    were set for the old size: keep the edge that touches the laptop flush and
    the alignment along it, so the screens neither overlap nor drift apart."""
    try:
        x, y = (int(v) for v in str(entry.get("position", "")).split("x"))
        w, h = (int(v) for v in str(entry["mode"]).split("@")[0].split("x"))
        scale = float(entry["scale"])
    except (KeyError, ValueError):
        return                       # named spot, "preferred" or "auto": Hyprland places it
    side = derive_position(m, mons)
    ow, oh = m["width"] / m["scale"], m["height"] / m["scale"]
    nw, nh = w / scale, h / scale
    if side in ("left", "right"):
        if side == "left":
            x += ow - nw
        y += (oh - nh) / 2
    elif side in ("above", "below"):
        if side == "above":
            y += oh - nh
        x += (ow - nw) / 2
    entry["position"] = f"{round(x)}x{round(y)}"


def geo(m):
    """x, y, width, height in layout (logical) pixels."""
    return m["x"], m["y"], m["width"] / m["scale"], m["height"] / m["scale"]


def snap(m, x, y, on, near):
    """Nearest spot for screen m dropped at (x, y): touching an edge of
    another screen, sharing at least MIN_SHARE px of it, overlapping none.
    Within `near` px it lines up with the other's top, middle or bottom
    (left, middle, right). None if nothing fits."""
    MIN_SHARE = 100
    _x, _y, w, h = geo(m)
    others = [geo(o) for o in on if o["name"] != m["name"]]

    def line_up(v, lo, size, own):
        for t in (lo, lo + (size - own) / 2, lo + size - own):
            if abs(v - t) <= near:
                return t
        return v

    def overlaps(cx, cy):
        return any(cx < ox + ow and cx + w > ox and cy < oy + oh and cy + h > oy
                   for ox, oy, ow, oh in others)
    best = None
    for ox, oy, ow, oh in others:
        spots = []
        for cx in (ox + ow, ox - w):                       # right of it / left of it
            cy = min(max(y, oy - h + MIN_SHARE), oy + oh - MIN_SHARE)
            spots.append((cx, line_up(cy, oy, oh, h)))
        for cy in (oy - h, oy + oh):                       # above / below
            cx = min(max(x, ox - w + MIN_SHARE), ox + ow - MIN_SHARE)
            spots.append((line_up(cx, ox, ow, w), cy))
        for cx, cy in spots:
            if overlaps(cx, cy):
                continue
            d = (cx - x) ** 2 + (cy - y) ** 2
            if best is None or d < best[0]:
                best = (d, (round(cx), round(cy)))
    return best and best[1]


def main_of(mons, saved):
    """Description of the main screen ("internal" for the laptop), as
    hypr/monitors.lua picks it."""
    want = saved.get("main")
    ext = [m for m in mons if m["name"] != INTERNAL and not m.get("disabled")
           and m.get("mirrorOf", "none") in ("none", "", None)]
    if want == "internal" or not ext:
        return "internal"
    for m in ext:
        if m["description"] == want:
            return want
    return ext[0]["description"]


def risky(change):
    """Changes that can leave you without a usable picture ask to be
    kept. Moving a screen cannot (it only shifts the layout), and a
    countdown that reverts it after 15 s looked like the arrangement
    forgetting itself."""
    safe = change.get("position") not in (None, "off", "mirror")
    return bool(set(change) - {"vrr", "position"}) or (
        "position" in change and not safe)


def screen_entry(screens, m, mons, change):
    cur = screens.get(m["description"]) or {}
    if not cur:
        # store the whole current state, so it stays as it is now
        cur = {"position": derive_position(m, mons)}
        if not m.get("disabled") and cur["position"] != "mirror":
            cur.update(mode=current_mode(m), scale=m["scale"])
    if change.get("position") not in (None, "off", "mirror") and "mode" not in cur:
        cur.update(mode="preferred", scale="auto")
    moved = ({"mode", "scale"} & set(change)) and "position" not in change
    cur.update(change)
    if moved:
        refit_position(cur, m, mons)
    return cur


class System(Helper):
    def __init__(self):
        super().__init__()
        self.slow = {}              # hub lines that take a moment (nmcli, checkupdates)
        self.asking = False
        self.confirm = None         # [settings before, seconds left]

    # --------------------------------------------------------------- state
    def state(self):
        mons = monitors()
        return {"hub": self.hub(mons), "updates": self.slow.get("n_updates", 0),
                "confirm": self.confirm[1] if self.confirm else 0,
                "displays": self.displays(mons), "mouse": self.mouse(), "touchpad": self.touchpad(),
                "keyboard": self.keyboard(), "nightlight": self.nightlight(), "idle": self.idle()}

    def hub(self, mons):
        on = [m for m in mons if not m.get("disabled")]
        return {
            "displays": (T("sys.n_displays", n=len(on)) if len(on) > 1 else "" if not on else
                         T("sys.laptop_only") if on[0]["name"] == INTERNAL else short_name(on[0])),
            "mouse": T("sys.speed_status", v=dec(f"{float(hypr.option('input:sensitivity', 0)):+.1f}")),
            "keyboard": f"{str(hypr.option('input:kb_layout', 'de')).upper()} · "
                        f"{hypr.option('input:repeat_rate', 25)}/s",
            "nightlight": nl.status(),
            "idle": T("sys.locks_after", time=idle_text(idle_steps("ac" if on_ac() else "battery")["lock"])),
            "wallpaper": "Super + W", "keybinds": "Super + H", **self.slow}

    def look(self):
        """The slow lines, in a thread."""
        def show(lines):
            self.slow.update(lines)
            self.soon()
        out = {}
        wifi = run(["nmcli", "-t", "-f", "TYPE,NAME", "connection", "show", "--active"]).splitlines()
        names = [ln.split(":", 1)[1] for ln in wifi if ln.startswith("802-11-wireless:")]
        wired = any(ln.startswith("802-3-ethernet:") for ln in wifi)
        out["wifi"] = names[0] if names else T("sys.wired") if wired else T("sys.not_connected")
        bt = run(["busctl", "get-property", "org.bluez", "/org/bluez/hci0", "org.bluez.Adapter1", "Powered"])
        out["bluetooth"] = T("common.on" if "true" in bt else "common.off").lower()
        vol = run(["wpctl", "get-volume", "@DEFAULT_AUDIO_SINK@"])
        try:
            out["sound"] = T("sys.muted") if "MUTED" in vol else f"{round(float(vol.split()[1]) * 100)} %"
        except (IndexError, ValueError):
            out["sound"] = ""
        try:
            with open("/sys/class/power_supply/BAT0/capacity") as f:
                battery = f.read().strip() + " %"
        except OSError:
            battery = ""
        profile = PROFILES.get(run(["powerprofilesctl", "get"]).strip(), "")
        out["power"] = " · ".join(x for x in (battery, profile) if x)
        GLib.idle_add(show, out)
        # needs the network, a few seconds
        n = len([ln for ln in run(["checkupdates"], 20).splitlines() if ln.strip()])
        self.asking = False
        GLib.idle_add(show, {"n_updates": n, "updates": T("sys.n_updates", n=n) if n else T("sys.up_to_date")})

    def displays(self, mons):
        saved = settings.get("displays")
        internal = saved.get("internal", {})
        main = main_of(mons, saved)
        return {"screens": [self.screen(m, mons, saved, main) for m in mons],
                "battery_60": internal.get("battery_60", True),
                "off_with_external": internal.get("off_with_external", False)}

    @staticmethod
    def screen(m, mons, saved, main):
        inside = m["name"] == INTERNAL
        mine = saved.get("internal", {}) if inside else saved.get("screens", {}).get(m["description"], {})
        position = "" if inside else mine.get("position", derive_position(m, mons))
        if not inside and position not in ("left", "right", "above", "below", "mirror", "off"):
            position = derive_position(m, mons)     # dragged: exact coordinates
        off = bool(m.get("disabled"))
        x, y, w, h = (0, 0, 0, 0) if off else geo(m)
        table = mode_table(m)
        size = [m["width"], m["height"]]
        sizes = sorted(table, key=lambda s: (s[0] * s[1], s[0]), reverse=True)
        return {"id": m["name"], "name": short_name(m), "internal": inside, "off": off,
                "main": not off and main == ("internal" if inside else m["description"]),
                "x": x, "y": y, "w": w, "h": h, "size": size, "hz": round(m["refreshRate"]),
                "position": position,
                "sizes": [list(s) for s in sizes] if tuple(size) in table else [],
                "rates": sorted(table.get(tuple(size), {})),
                "scale": 1 if off else m["scale"], "scales": [] if off else scales_for(m),
                "vrr": mine.get("vrr", 0)}

    @staticmethod
    def mouse():
        m = settings.get("mouse")
        return {"sensitivity": float(m.get("sensitivity", hypr.option("input:sensitivity", 0))),
                "scroll": float(m.get("scroll", hypr.option("input:scroll_factor", 1.0))),
                "accel": m.get("accel", hypr.option("input:accel_profile", "flat")) == "adaptive",
                "natural": bool(m.get("natural", hypr.option("input:natural_scroll", False))),
                "left_handed": bool(m.get("left_handed", hypr.option("input:left_handed", False)))}

    @staticmethod
    def touchpad():
        t = settings.get("touchpad")

        def get(key, option, default):
            return t.get(key, hypr.option("input:touchpad:" + option, default))
        return {"sensitivity": float(t.get("sensitivity", 0)),
                "scroll": float(get("scroll", "scroll_factor", 0.5)),
                "tap": bool(get("tap", "tap_to_click", True)),
                "natural": bool(get("natural", "natural_scroll", True)),
                "dwt": bool(get("dwt", "disable_while_typing", True)),
                "clickfinger": bool(get("clickfinger", "clickfinger_behavior", True))}

    @staticmethod
    def keyboard():
        k = settings.get("keyboard")
        options = str(k.get("options", hypr.option("input:kb_options", "")))
        return {"layout": k.get("layout", hypr.option("input:kb_layout", "de")),
                "options": [o for o in options.split(",") if o],
                "repeat_delay": int(k.get("repeat_delay", hypr.option("input:repeat_delay", 600))),
                "repeat_rate": int(k.get("repeat_rate", hypr.option("input:repeat_rate", 25)))}

    @staticmethod
    def nightlight():
        c = nl.config()
        sun, zone = nl.sun_times(), nl.zone()
        return {"mode": c["mode"], "temp": int(c["temp"]), "range": list(nl.TEMP_RANGE),
                "start": nl.parse(c["start"]), "end": nl.parse(c["end"]),
                "sun": T("sys.sun_today", set=nl.hhmm(sun[1]), rise=nl.hhmm(sun[0]), fade=nl.FADE_MIN,
                         zone=zone[0].split("/")[-1].replace("_", " ")) if sun else "",
                "installed": shutil.which("hyprsunset") is not None}

    @staticmethod
    def idle():
        def side(source):
            return {**idle_steps(source), "lid": settings.get("idle").get(source, {}).get("lid", "suspend")}
        return {"ac": side("ac"), "battery": side("battery"), "on_ac": on_ac(),
                "values": [[v, idle_text(v)] for v in IDLE_VALUES]}

    # ------------------------------------------------------------ commands
    def do_look(self):
        self.update()
        if not self.asking:
            self.asking = True
            threading.Thread(target=self.look, daemon=True).start()

    def do_set(self, section, values):
        """mouse, touchpad, keyboard: the values as Hyprland's settings.lua wants them."""
        settings.update(section, values)
        hypr.request(f"eval Slate.apply('{section}')")
        self.soon()

    def do_night(self, values):
        settings.update("nightlight", values)
        start("nightlight", "refresh")
        self.soon()

    def do_night_preview(self, temp):
        start("nightlight", "preview", str(temp))

    def do_night_refresh(self):
        start("nightlight", "refresh")

    def do_idle(self, source, values):
        cur = {**settings.get("idle").get(source, {}), **idle_steps(source), **values}
        settings.update("idle", {source: cur})
        if "lid" in values:
            hypr.request("eval Slate.apply('idle')")
        start("idle-config", "apply")
        self.soon()

    # ------------------------------------------------------------- screens
    def do_main(self, id):
        m = next(m for m in monitors() if m["name"] == id)
        self.apply({"main": "internal" if id == INTERNAL else m["description"]})

    def do_internal(self, values):
        self.internal(values)

    def do_screen(self, id, values):
        """position, scale, vrr; size [w, h] and rate (Hz) make a mode."""
        mons = monitors()
        m = next(m for m in mons if m["name"] == id)
        size = values.pop("size", None)
        rate = values.pop("rate", None)
        if size or rate:
            w, h = size or (m["width"], m["height"])
            rates = mode_table(m)[(w, h)]
            # another resolution keeps the refresh rate if it has it
            hz = rates.get(rate or round(m["refreshRate"])) or rates[max(rates)]
            values["mode"] = f"{w}x{h}@{hz}"
        if m["name"] == INTERNAL:
            self.internal(values)
        else:
            self.place(mons, {m["description"]: values}, risky(values))

    def do_drop(self, id, x, y, near):
        """A screen was dragged to x, y (layout pixels): it snaps to its neighbors."""
        mons = monitors()
        on = [m for m in mons if not m.get("disabled")]
        m = next(m for m in on if m["name"] == id)
        spot = snap(m, x, y, on, near)
        if spot is None or spot == (m["x"], m["y"]):
            self.send(settled=True)
        elif id == INTERNAL:
            # the panel stays at 0x0: everything else moves the other way
            self.place(mons, {o["description"]: {"position": f"{o['x'] - spot[0]}x{o['y'] - spot[1]}"}
                              for o in on if o["name"] != INTERNAL}, False)
        else:
            self.place(mons, {m["description"]: {"position": f"{spot[0]}x{spot[1]}"}}, False)

    def place(self, mons, changes, risk):
        screens = settings.get("displays").get("screens", {})
        for m in mons:
            if m["name"] != INTERNAL and m["description"] in changes:
                screens[m["description"]] = screen_entry(screens, m, mons, changes[m["description"]])
        self.apply({"screens": screens}, risk)

    def internal(self, values):
        cur = settings.get("displays").get("internal", {})
        if not cur:
            lap = next((m for m in monitors() if m["name"] == INTERNAL), None)
            if lap and not lap.get("disabled"):
                cur = {"mode": current_mode(lap), "scale": lap["scale"]}
        cur.update(values)
        self.apply({"internal": cur}, bool(set(values) & {"mode", "scale", "off_with_external"}))

    def apply(self, values, risk=False):
        old = settings.load()
        settings.update("displays", values)
        hypr.request("eval Slate.apply('displays')")
        if risk and self.confirm:
            self.confirm[1] = CONFIRM_SECONDS       # keep the oldest state to go back to
        elif risk:
            self.confirm = [old, CONFIRM_SECONDS]
            GLib.timeout_add_seconds(1, self.tick)
        self.settle()

    def settle(self):
        """Hyprland needs a moment until the screens are as they should be."""
        self.soon()

        def done():
            self.update()
            self.send(settled=True)
        GLib.timeout_add(700, done)

    def tick(self):
        if not self.confirm:
            return False
        self.confirm[1] -= 1
        if self.confirm[1] <= 0:
            self.do_revert()
            return False
        self.soon()
        return True

    def do_keep(self):
        self.confirm = None
        self.soon()

    def do_revert(self):
        if self.confirm:
            settings.save(self.confirm[0])
            self.confirm = None
            hypr.request("eval Slate.apply('displays')")
            self.settle()


if __name__ == "__main__":
    System().run()
