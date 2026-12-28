"""Shared part of the helpers behind the slate shell's menus (wifi-backend.py,
bluetooth-backend.py, timer-backend.py): D-Bus calls, and the line protocol with the QML side
(~/.config/quickshell/slate/ui/Backend.qml).

One JSON object per line. Out: {"state": {...}} whenever something the menu shows
changed, other objects are messages. In: {"do": NAME, ...} calls do_NAME(...).
The helper ends when the shell closes its standard input.
"""
import json
import os
import subprocess

from gi.repository import Gio, GLib


def prop(obj, iface, name, default=None):
    proxy = obj.get_interface(iface) if obj else None
    value = proxy.get_cached_property(name) if proxy else None
    return value.unpack() if value is not None else default


class Helper:
    """The line protocol: a subclass has state() and do_NAME()."""

    def __init__(self):
        self.loop = GLib.MainLoop()
        self.visible = False    # is the menu open?
        self.timer = None
        self.last = None
        self.input = b""
        os.set_blocking(0, False)
        GLib.io_add_watch(0, GLib.PRIORITY_DEFAULT, GLib.IOCondition.IN | GLib.IOCondition.HUP,
                          self.on_input)

    def run(self):
        self.soon()
        self.loop.run()

    # ---------------------------------------------------------------- menu
    def on_input(self, *_a):
        try:
            data = os.read(0, 65536)
        except BlockingIOError:
            return True
        if not data:
            self.loop.quit()        # the shell is gone
            return False
        *lines, self.input = (self.input + data).split(b"\n")
        for line in lines:
            msg = json.loads(line)
            getattr(self, "do_" + msg.pop("do"))(**msg)
        return True

    @staticmethod
    def send(**data):
        print(json.dumps(data), flush=True)

    def soon(self):
        """Look at everything again in a moment (signals come in bursts)."""
        if self.timer is None:
            self.timer = GLib.timeout_add(60, self.update)
        return False

    def update(self):
        if self.timer:
            GLib.source_remove(self.timer)
            self.timer = None
        state = self.state()
        if state != self.last:
            self.last = state
            self.send(state=state)
        return False


class Backend(Helper):
    """For a system service with a D-Bus object manager."""
    bus_name = None             # D-Bus service
    root = "/"                  # its object manager
    app, icon = "", ""          # for notifications

    def __init__(self):
        super().__init__()
        self.bus = Gio.bus_get_sync(Gio.BusType.SYSTEM)
        self.busy = {}          # row -> "Connecting..." etc.
        self.manager = Gio.DBusObjectManagerClient.new_for_bus_sync(
            Gio.BusType.SYSTEM, Gio.DBusObjectManagerClientFlags.NONE,
            self.bus_name, self.root, None, None, None)
        for sig in ("object-added", "object-removed", "interface-added", "interface-removed",
                    "interface-proxy-properties-changed"):
            self.manager.connect(sig, lambda *_a: self.soon())

    def set_busy(self, row, text):
        self.busy[row] = text
        self.soon()

    def show_error(self, row, text):
        """An error in the row's status line, for 4 s."""
        self.set_busy(row, text)

        def over():
            if self.busy.get(row) == text:
                del self.busy[row]
            return self.soon()
        GLib.timeout_add_seconds(4, over)

    def notify(self, title, text, urgent=False):
        subprocess.Popen(["notify-send", "-a", self.app, "-t", "3000", "-i", self.icon,
                          *(["-u", "critical"] if urgent else ["-e"]), title, text])

    # --------------------------------------------------------------- D-Bus
    def call(self, path, iface, method, args=None, done=None, timeout=30000):
        """done(error, result); error is None or the GLib.Error."""
        def finish(conn, res):
            try:
                result, err = conn.call_finish(res).unpack(), None
            except GLib.Error as e:
                result, err = None, e
            if done:
                done(err, result)
        self.bus.call(self.bus_name, path, iface, method, args, None,
                      Gio.DBusCallFlags.NONE, timeout, None, finish)

    def set_prop(self, path, iface, name, value, done=None):
        self.call(path, "org.freedesktop.DBus.Properties", "Set",
                  GLib.Variant("(ssv)", (iface, name, value)), done)
