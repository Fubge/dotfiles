"""The notification daemon behind the slate shell: owns org.freedesktop.Notifications
on the session bus, so notify-send and every app land here. menus/notifications/ draws
the cards, menus/NotificationCenter.qml the list of what came in.

History: every notification (not the volume-like bars, not "transient" ones) goes into
~/.local/state/notifications/history.json. What was opened, closed by hand, or whose
app got the focus leaves it again; only cards that time out stay. The bar bell reads
$XDG_RUNTIME_DIR/notifications.status (a waybar JSON line) on every `Changed`.
Do not disturb: only critical cards show, the rest goes quietly to the center.

Out: `state` {dnd, read_at, items}, {"card": {...}} shows or changes a card,
{"gone": id} takes one away. In: the do_... methods below.
Updates (same id, or the same x-canonical-private-synchronous / x-dunst-stack-tag)
change the card in place.
"""
import json
import os
import socket
import threading
import time

import gi

gi.require_version("GdkPixbuf", "2.0")
from gi.repository import GdkPixbuf, Gio, GLib  # noqa: E402

import hypr  # noqa: E402
import notif  # noqa: E402
from backend import Helper  # noqa: E402
from i18n import T  # noqa: E402
from notif import G  # noqa: E402

STATE = os.path.join(os.environ.get("XDG_STATE_HOME") or os.path.expanduser("~/.local/state"),
                     "notifications")
HISTORY = os.path.join(STATE, "history.json")       # {"dnd", "read_at", "items": [...]}
IMAGES = os.path.join(STATE, "images")              # pictures sent along
RUN = os.environ.get("XDG_RUNTIME_DIR", "/tmp")
BAR_STATUS = os.path.join(RUN, "notifications.status")

NAME = "org.freedesktop.Notifications"
PATH = "/org/freedesktop/Notifications"
CENTER = "dotfiles.Notifications.Center"            # our own interface: scripts, the bar
THUMB = 96
TIMEOUT = {0: 4000, 1: 6000, 2: 0}      # by urgency (low, normal, critical), ms; 0 = stays
EXPIRED, DISMISSED, CLOSED = 1, 2, 3    # NotificationClosed reasons
HISTORY_MAX = 60       # the center keeps the newest this many
# Bar bell with new ones: the dot into bell-badge's cut out corner, measured
# for JetBrainsMono Nerd Font at the bar's 14 px (10.5 pt): letter spacing
# after the bell (1/1024 pt), dot size, dot rise (1/1024 pt)
BADGE_DOT = (-3060, "7pt", 5643)

XML = """<node><interface name="org.freedesktop.Notifications">
  <method name="Notify">
    <arg type="s" direction="in"/><arg type="u" direction="in"/>
    <arg type="s" direction="in"/><arg type="s" direction="in"/>
    <arg type="s" direction="in"/><arg type="as" direction="in"/>
    <arg type="a{sv}" direction="in"/><arg type="i" direction="in"/>
    <arg type="u" direction="out"/>
  </method>
  <method name="CloseNotification"><arg type="u" direction="in"/></method>
  <method name="GetCapabilities"><arg type="as" direction="out"/></method>
  <method name="GetServerInformation">
    <arg type="s" direction="out"/><arg type="s" direction="out"/>
    <arg type="s" direction="out"/><arg type="s" direction="out"/>
  </method>
  <signal name="NotificationClosed"><arg type="u"/><arg type="u"/></signal>
  <signal name="ActionInvoked"><arg type="u"/><arg type="s"/></signal>
</interface><interface name="dotfiles.Notifications.Center">
  <method name="Remove"><arg type="u" direction="in"/></method>
  <method name="ToggleDnd"/>
  <signal name="Changed"/>
</interface></node>"""


def accent():
    """The palette's orange, for the bell's dot (the shell passes it on)."""
    return os.environ.get("SLATE_ACCENT", "orange")


def owns(cls, names):
    """Is a window of this class the app behind a notification (app name or
    desktop entry: "discord", "vivaldi" in "vivaldi-stable")?"""
    return any(n and (n.lower() == cls or n.lower() in cls) for n in names)


def focus_app(names):
    """Clicked: jump to the app's window."""
    for c in hypr.read("j/clients", []):
        cls = c.get("class", "").lower()
        if cls and owns(cls, names):
            hypr.request('dispatch hl.dsp.focus({ window = "address:%s" })' % c["address"])
            return


def picture(hints, app_icon):
    """A picture sent along (image-data, image-path, or a file as icon), cropped
    to a square: a file in IMAGES, or None."""
    pix = None
    data = hints.get("image-data") or hints.get("image_data") or hints.get("icon_data")
    try:
        if data is not None:
            w, h, stride, alpha = (data.get_child_value(i).unpack() for i in (0, 1, 2, 3))
            raw = data.get_child_value(6).get_data_as_bytes()
            pix = GdkPixbuf.Pixbuf.new_from_bytes(raw, GdkPixbuf.Colorspace.RGB, alpha, 8, w, h, stride)
        else:
            for path in (hints.get("image-path"), hints.get("image_path"), app_icon):
                path = path.unpack() if isinstance(path, GLib.Variant) else path
                if path and path.startswith("file://"):
                    path = GLib.filename_from_uri(path)[0]
                if path and path.startswith("/") and os.path.isfile(path):
                    pix = GdkPixbuf.Pixbuf.new_from_file_at_scale(path, 512, 512, True)
                    break
        if pix is None:
            return None
        w, h = pix.get_width(), pix.get_height()
        side = min(w, h)
        pix = pix.new_subpixbuf((w - side) // 2, (h - side) // 2, side, side)
        file = os.path.join(IMAGES, f"{time.time_ns()}.png")    # a new name: QML caches by path
        pix.scale_simple(THUMB, THUMB, GdkPixbuf.InterpType.BILINEAR).savev(file, "png", [], [])
        return file
    except (GLib.Error, TypeError, ValueError):
        return None


def dress(item):
    """What the cards and the center need to draw it."""
    glyph, color, system = notif.pick(item["app"], item["entry"], item["icon"])
    if item["urgency"] == 2:
        color = "red"
        if glyph == G["bell"]:
            glyph = G["alert"]
    vague = item["icon"].startswith(notif.GENERIC_ICONS)
    return {**item, "glyph": ord(glyph), "color": color, "system": system or item["urgency"] == 2,
            "icon": "" if vague else item["icon"], "markup": notif.body_markup(item["body"]).replace("\n", "<br>")}


class Notifications(Helper):
    def __init__(self):
        super().__init__()
        self.bus = None
        self.live = {}          # id -> {names, urgency, tag, default}: cards on the screen
        self.data = {"dnd": False, "read_at": 0, "items": []}
        try:
            with open(HISTORY) as f:
                self.data.update(json.load(f))
        except (OSError, ValueError):
            pass
        os.makedirs(IMAGES, exist_ok=True)
        used = {i.get("image") for i in self.items}
        for name in os.listdir(IMAGES):         # left over from cards that are gone
            if os.path.join(IMAGES, name) not in used:
                self.unlink(os.path.join(IMAGES, name))
        self.next_id = max([i["id"] for i in self.items] + [0]) + 1
        Gio.bus_own_name(Gio.BusType.SESSION, NAME,
                         Gio.BusNameOwnerFlags.ALLOW_REPLACEMENT | Gio.BusNameOwnerFlags.REPLACE,
                         self.acquired, None, None)
        threading.Thread(target=self.follow_focus, daemon=True).start()

    @property
    def items(self):
        return self.data["items"]

    def state(self):
        return {"dnd": self.data["dnd"], "read_at": self.data["read_at"],
                "items": [dress(i) for i in self.items]}

    # ------------------------------------------------------------- history
    @staticmethod
    def unlink(path):
        try:
            os.unlink(path)
        except OSError:
            pass

    def changed(self):
        """Save, tell the bar and the shell."""
        for path, text in ((HISTORY, json.dumps(self.data)), (BAR_STATUS, self.bell() + "\n")):
            with open(path + ".tmp", "w") as f:
                f.write(text)
            os.replace(path + ".tmp", path)
        if self.bus:
            self.bus.emit_signal(None, PATH, CENTER, "Changed", None)
        self.update()

    def bell(self):
        unread = sum(1 for i in self.items if i["time"] > self.data["read_at"])
        if self.data["dnd"]:
            text, cls, tip = G["bell-sleep"], "dnd", T("notif.bar_dnd")
        elif unread:
            # the bell with a cut out corner, an orange dot laid into the cut
            # (one label, so nothing covers anything): BADGE_DOT says where
            space, size, rise = BADGE_DOT
            text = (f'<span letter_spacing="{space}">{G["bell-badge"]}</span>'
                    f'<span size="{size}" rise="{rise}" foreground="{accent()}">●</span>')
            cls, tip = "unread", T("notif.bar_unread", n=unread)
        else:
            text, cls, tip = G["bell"], "read" if self.items else "empty", T("notif.bar_idle")
        return json.dumps({"text": text, "class": cls, "tooltip": tip})

    def forget(self, nid):
        """Dealt with: it leaves the center, the bell's dot goes with it."""
        for item in [i for i in self.items if i["id"] == nid]:
            self.items.remove(item)
            if item.get("image") and nid not in self.live:
                self.unlink(item["image"])

    # --------------------------------------------------------------- cards
    def notify(self, params):
        app, replaces, icon, summary, body, actions, _hints, timeout = params.unpack()
        raw = params.get_child_value(6)
        hints = {raw.get_child_value(i).get_child_value(0).get_string():
                 raw.get_child_value(i).get_child_value(1).get_variant() for i in range(raw.n_children())}

        def hint(name, default):
            return hints[name].unpack() if name in hints else default
        urgency = max(0, min(2, int(hint("urgency", 1))))
        value = hint("value", None)
        entry = hint("desktop-entry", "")
        name, summary, body = notif.tidy(app, summary, body, value is not None)
        tag = next(((app, str(hint(k, ""))) for k in ("x-canonical-private-synchronous",
                                                      "x-dunst-stack-tag", "synchronous") if k in hints), None)
        nid = replaces if replaces in self.live else \
            next((i for i, c in self.live.items() if tag and c["tag"] == tag), None)
        if nid is None:
            if any(i["id"] == replaces for i in self.items):
                nid = replaces
            else:
                nid = self.next_id
                self.next_id += 1
        shown = nid in self.live or not self.data["dnd"] or urgency == 2
        item = {"id": nid, "app": name, "entry": entry,
                "icon": "" if icon.startswith(("/", "file://")) else icon,
                "summary": summary, "body": body, "urgency": urgency, "time": time.time(),
                "image": picture(hints, icon), "default": "default" in actions[::2]}
        if shown:
            self.live[nid] = {"names": (app, entry), "urgency": urgency, "tag": tag,
                              "default": item["default"]}
            self.send(card={**dress(item), "value": None if value is None else max(0, min(100, int(value))),
                            "actions": [{"key": k, "label": label or k} for k, label in zip(actions[::2], actions[1::2])
                                        if k != "default"],
                            "timeout": timeout if timeout >= 0 else TIMEOUT[urgency]})
        if value is None and not hint("transient", False):      # bars do not go to the center
            self.items[:] = [i for i in self.items if i["id"] != nid]
            self.items.insert(0, item)
            for old in self.items[HISTORY_MAX:]:
                self.forget(old["id"])
            self.changed()
        return nid

    def dismiss(self, nid, reason):
        if self.live.pop(nid, None):
            self.emit(NAME, "NotificationClosed", GLib.Variant("(uu)", (nid, reason)))
            self.send(gone=nid)

    def do_expired(self, id):
        self.dismiss(id, EXPIRED)

    def do_discard(self, id):
        """Closed by hand: seen, so off the list as well."""
        self.dismiss(id, DISMISSED)
        self.forget(id)
        self.changed()

    def do_discard_all(self):
        """All cards on the screen; what was missed before stays in the center."""
        for nid in list(self.live):
            self.dismiss(nid, DISMISSED)
            self.forget(nid)
        self.changed()

    def do_action(self, id, key):
        self.emit(NAME, "ActionInvoked", GLib.Variant("(us)", (id, key)))
        self.do_discard(id)

    def do_open(self, id):
        """A click on the card or in the center: the app's default action, and its
        window comes to the front (some apps' own request is ignored, rules.lua)."""
        item = next((i for i in self.items if i["id"] == id), None)
        names = self.live[id]["names"] if id in self.live else (item["app"], item["entry"]) if item else ()
        if (self.live.get(id) or item or {}).get("default"):
            self.emit(NAME, "ActionInvoked", GLib.Variant("(us)", (id, "default")))
        focus_app(names)
        self.do_discard(id)

    def do_clear(self):
        for item in list(self.items):
            self.forget(item["id"])
        self.do_discard_all()

    def do_read(self):
        self.data["read_at"] = time.time()
        self.changed()

    def do_dnd(self):
        self.data["dnd"] = not self.data["dnd"]
        if self.data["dnd"]:
            for nid in [i for i, c in self.live.items() if c["urgency"] < 2]:
                self.dismiss(nid, DISMISSED)
        self.changed()

    # --------------------------------------------------------------- focus
    def seen(self, cls):
        """A window got the focus: its app's notifications are read."""
        gone = {i["id"] for i in self.items if owns(cls, (i["app"], i["entry"]))}
        gone |= {nid for nid, c in self.live.items() if owns(cls, c["names"])}
        for nid in gone:
            self.dismiss(nid, DISMISSED)
            self.forget(nid)
        if gone:
            self.changed()
        return False

    def follow_focus(self):
        while True:
            try:
                with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as sock:
                    sock.connect(hypr.SOCK.replace(".socket.sock", ".socket2.sock"))
                    for line in sock.makefile(encoding="utf-8", errors="replace"):
                        cls = line.removeprefix("activewindow>>").split(",", 1)[0].lower()
                        if line.startswith("activewindow>>") and cls:
                            GLib.idle_add(self.seen, cls)
            except OSError:
                pass
            time.sleep(2)         # Hyprland restarted (or not there): try again

    # --------------------------------------------------------------- D-Bus
    def emit(self, iface, signal, args):
        if self.bus:
            self.bus.emit_signal(None, PATH, iface, signal, args)

    def acquired(self, conn, _name):
        self.bus = conn
        for iface in Gio.DBusNodeInfo.new_for_xml(XML).interfaces:
            conn.register_object(PATH, iface, self.called, None, None)
        self.changed()

    def called(self, _conn, _sender, _path, _iface, method, params, invocation):
        result = None
        if method == "Notify":
            result = GLib.Variant("(u)", (self.notify(params),))
        elif method == "CloseNotification":
            self.dismiss(params.unpack()[0], CLOSED)
        elif method == "GetCapabilities":
            result = GLib.Variant("(as)", (["actions", "body", "body-markup", "icon-static", "persistence",
                                            "x-canonical-private-synchronous", "x-dunst-stack-tag"],))
        elif method == "GetServerInformation":
            result = GLib.Variant("(ssss)", ("notifications", "dotfiles", "2.0", "1.2"))
        elif method == "Remove":
            self.do_discard(params.unpack()[0])
        elif method == "ToggleDnd":
            self.do_dnd()
        invocation.return_value(result)


if __name__ == "__main__":
    Notifications().run()
