#!/usr/bin/env python3
"""BlueZ side of the Bluetooth menu (view and documentation:
~/.config/quickshell/slate/menus/BluetoothMenu.qml, protocol: backend.py).

It follows BlueZ's signals, so the state is always current, and it is the
pairing agent: a code to type on a keyboard shows up in the device's row.
Commands: shown, hidden, power(on), search(on), toggle(path), pair(path),
repair(path), forget(path). Devices go by their D-Bus path. While the menu is
closed results become notifications.

When Bluetooth comes on (login, switch) the trusted devices in range get
connected. Pairing turns on Pairable first: BlueZ only keeps the keys (bonding)
when the adapter is pairable, else a device must be paired anew after every
disconnect.
"""
import os
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from backend import Backend, Gio, GLib, prop  # noqa: E402
from i18n import T  # noqa: E402

SEARCH_SECONDS = 60
ADAPTER, DEVICE = "org.bluez.Adapter1", "org.bluez.Device1"
AGENT_PATH = "/org/bluez/agent/slate"
REJECTED = "org.bluez.Error.Rejected"
AGENT_XML = """
<node><interface name="org.bluez.Agent1">
  <method name="Release"/>
  <method name="RequestPinCode"><arg type="o" direction="in"/><arg type="s" direction="out"/></method>
  <method name="DisplayPinCode"><arg type="o" direction="in"/><arg type="s" direction="in"/></method>
  <method name="RequestPasskey"><arg type="o" direction="in"/><arg type="u" direction="out"/></method>
  <method name="DisplayPasskey"><arg type="o" direction="in"/><arg type="u" direction="in"/><arg type="q" direction="in"/></method>
  <method name="RequestConfirmation"><arg type="o" direction="in"/><arg type="u" direction="in"/></method>
  <method name="RequestAuthorization"><arg type="o" direction="in"/></method>
  <method name="AuthorizeService"><arg type="o" direction="in"/><arg type="s" direction="in"/></method>
  <method name="Cancel"/>
</interface></node>"""
# the shell restarts this helper when its files change: devices you disconnected
# must not come back then, so only the first start of a session connects them
STARTED = os.path.join(os.environ.get("XDG_RUNTIME_DIR", "/tmp"), "slate-bluetooth-started")


def name(obj):
    return prop(obj, DEVICE, "Alias") or prop(obj, DEVICE, "Name") or "Device"


class Bluetooth(Backend):
    bus_name = "org.bluez"
    app = "Bluetooth"
    icon = "bluetooth"

    def __init__(self):
        super().__init__()
        self.searching = None       # GLib timeout id while discovery runs
        self.pairing = None         # device path we are pairing right now
        self.repair = None          # (address, name): pair it again once it shows up
        self.seen = {}              # found device path -> place in the search list
        self.was_powered = os.path.exists(STARTED)
        open(STARTED, "w").close()
        self.manager.connect("notify::name-owner", lambda *_a: self.announce_agent())
        self.bus.register_object(AGENT_PATH, Gio.DBusNodeInfo.new_for_xml(AGENT_XML).interfaces[0],
                                 self.on_agent)
        self.announce_agent()

    def adapter(self):
        """D-Bus path of the first adapter (None without one) and the object."""
        obj = next((o for o in self.manager.get_objects() if o.get_interface(ADAPTER)), None)
        return (obj.get_object_path() if obj else None), obj

    # --------------------------------------------------------------- agent
    def announce_agent(self):
        """Become the default agent (again, after bluetoothd restarted)."""
        if self.manager.get_name_owner() is None:
            return
        manager = "org.bluez.AgentManager1"
        self.call("/org/bluez", manager, "RegisterAgent",
                  GLib.Variant("(os)", (AGENT_PATH, "KeyboardDisplay")),
                  lambda *_a: self.call("/org/bluez", manager, "RequestDefaultAgent",
                                        GLib.Variant("(o)", (AGENT_PATH,))))

    def on_agent(self, _conn, _sender, _path, _iface, method, params, inv):
        args = params.unpack()
        dev = args[0] if args else None
        ours = dev is not None and dev == self.pairing
        ok = lambda: inv.return_value(None)
        if method in ("DisplayPasskey", "DisplayPinCode"):
            code = f"{args[1]:06d}" if method == "DisplayPasskey" else args[1]
            self.hint(dev, T("bluetooth.type_code", code=code))
            ok()
        elif method == "RequestConfirmation" and ours:
            # Numeric comparison: we asked for this pairing, so say yes; the
            # code is shown in case the device (a phone) asks to compare
            self.hint(dev, T("bluetooth.confirm_code", code=f"{args[1]:06d}"))
            ok()
        elif method == "RequestPinCode" and ours:
            inv.return_value(GLib.Variant("(s)", ("0000",)))        # old headsets
        elif method == "RequestAuthorization" and ours:
            ok()
        elif method == "AuthorizeService" and (
                ours or prop(self.manager.get_object(dev), DEVICE, "Paired", False)):
            ok()
        elif method in ("Release", "Cancel"):
            ok()
        else:
            inv.return_dbus_error(REJECTED, "Not pairing this device")

    def hint(self, dev, text):
        self.set_busy(dev, text)
        if not self.visible:
            self.notify("Bluetooth", text)

    # --------------------------------------------------------------- state
    def state(self):
        path, ad = self.adapter()
        powered = bool(prop(ad, ADAPTER, "Powered"))
        if powered and not self.was_powered:            # login, or switched on
            GLib.timeout_add_seconds(2, self.auto_connect)
        self.was_powered = powered
        if not powered and self.searching:
            GLib.source_remove(self.searching)
            self.searching = None
        if not self.searching:
            self.repair = None

        devices, signal = {}, {}
        for obj in self.manager.get_objects() if powered else []:
            if not obj.get_interface(DEVICE):
                continue
            dev = obj.get_object_path()
            paired, address = prop(obj, DEVICE, "Paired", False), prop(obj, DEVICE, "Address", "")
            if self.repair and address == self.repair[0] and not paired and not self.pairing:
                self.repair = None                      # it is back: pair it right away
                self.busy[dev] = T("bluetooth.pairing")
                GLib.idle_add(lambda d=dev: self.do_pair(d) and False)
            status = self.busy.get(dev, "")
            if not paired:
                if not prop(obj, DEVICE, "Name") or not (self.searching or status):
                    continue
                signal[dev] = prop(obj, DEVICE, "RSSI", -999)
            devices[dev] = dict(
                name=name(obj), icon=prop(obj, DEVICE, "Icon", ""), paired=paired, status=status,
                connected=prop(obj, DEVICE, "Connected", False),
                battery=prop(obj, "org.bluez.Battery1", "Percentage", -1),
                trusted=prop(obj, DEVICE, "Trusted", False), address=address)

        # Found devices keep their place: sorted by signal, the list jumped around
        # while you aimed at a row. The first ones come strongest first, later
        # ones go below.
        self.seen = {p: n for p, n in self.seen.items() if p in signal}
        for p in sorted(signal, key=lambda p: -signal[p]):
            self.seen.setdefault(p, max(self.seen.values(), default=-1) + 1)
        return dict(
            adapter=ad is not None, powered=powered, searching=bool(self.searching),
            repair=self.repair[1] if self.repair else "", devices=devices,
            paired=sorted((p for p, d in devices.items() if d["paired"]),
                          key=lambda p: (not devices[p]["connected"], devices[p]["name"].lower())),
            found=sorted(signal, key=self.seen.get))

    def auto_connect(self):
        """A headset that is already on does not always connect by itself."""
        for obj in self.manager.get_objects():
            is_ = lambda k, o=obj: prop(o, DEVICE, k, False)
            if is_("Paired") and is_("Trusted") and not is_("Connected") and not is_("Blocked"):
                self.call(obj.get_object_path(), DEVICE, "Connect")
        return False

    # ------------------------------------------------------------ commands
    def do_shown(self):
        self.visible = True

    def do_hidden(self):
        self.visible = False
        self.do_search(False)

    def do_power(self, on):
        path, ad = self.adapter()
        if ad:
            if on:
                subprocess.run(["rfkill", "unblock", "bluetooth"], capture_output=True)
            self.set_prop(path, ADAPTER, "Powered", GLib.Variant("b", on))

    def do_search(self, on):
        path, ad = self.adapter()
        if ad is None or on == bool(self.searching):
            return
        if on:
            self.call(path, ADAPTER, "SetDiscoveryFilter",
                      GLib.Variant("(a{sv})", ({"Transport": GLib.Variant("s", "auto")},)))
            self.call(path, ADAPTER, "StartDiscovery")
            self.searching = GLib.timeout_add_seconds(SEARCH_SECONDS, lambda: self.do_search(False))
        else:
            GLib.source_remove(self.searching)
            self.searching = None
            self.call(path, ADAPTER, "StopDiscovery")
        self.soon()

    def do_toggle(self, path):
        """Connect, or disconnect when connected."""
        obj = self.manager.get_object(path)
        if obj is None or path in self.busy:
            return
        leave = prop(obj, DEVICE, "Connected", False)
        failed = T("bluetooth.disconnect_failed" if leave else "common.connect_failed_to", name=name(obj))
        self.set_busy(path, T("common.disconnecting" if leave else "common.connecting"))
        self.call(path, DEVICE, "Disconnect" if leave else "Connect",
                  done=lambda err, _r: self.finished(path, err, failed))

    def do_pair(self, path):
        """Pair, trust and connect."""
        obj, (adapter, _ad) = self.manager.get_object(path), self.adapter()
        if obj is None or adapter is None or self.pairing:
            return
        title = name(obj)
        self.do_search(False)           # discovery disturbs pairing on many adapters
        self.pairing = path
        self.set_busy(path, T("bluetooth.pairing"))

        def paired(err, _r):
            if err and "AlreadyExists" not in self.error(err):
                self.pairing = None
                self.finished(path, err, T("bluetooth.pair_failed", name=title))
                return
            self.set_prop(path, DEVICE, "Trusted", GLib.Variant("b", True))
            self.set_busy(path, T("common.connecting"))
            self.call(path, DEVICE, "Connect", done=connected)

        def connected(err, _r):
            self.pairing = None
            self.finished(path, err, T("bluetooth.paired_no_conn", name=title))
            if not err and not self.visible:
                self.notify("Bluetooth", T("common.connected_to", name=title))
        self.set_prop(adapter, ADAPTER, "Pairable", GLib.Variant("b", True),
                      lambda *_a: self.call(path, DEVICE, "Pair", done=paired, timeout=90000))

    def do_forget(self, path):
        adapter, _ad = self.adapter()
        if adapter:
            self.call(adapter, ADAPTER, "RemoveDevice", GLib.Variant("(o)", (path,)))

    def do_repair(self, path):
        """Forget the device and pair it again as soon as the search sees it (it
        lost its pairing on its side, after a reset...)."""
        obj = self.manager.get_object(path)
        if obj:
            self.do_search(True)
            self.repair = (prop(obj, DEVICE, "Address"), name(obj))
            self.do_forget(path)

    @staticmethod
    def error(err):
        return Gio.DBusError.get_remote_error(err) or err.message

    def finished(self, path, err, failed):
        """A call is done: clear the row's status, show what went wrong."""
        self.busy.pop(path, None)
        if err:
            err = self.error(err).replace("org.bluez.Error.", "")
            self.show_error(path, T("common.failed", err=err))
            if not self.visible:
                self.notify("Bluetooth", f"{failed} ({err})", urgent=True)
        self.soon()


Bluetooth().run()
