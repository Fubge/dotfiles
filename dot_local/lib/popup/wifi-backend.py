#!/usr/bin/env python3
"""NetworkManager side of the Wi-Fi menu (view and documentation:
~/.config/quickshell/slate/menus/WifiMenu.qml, protocol: backend.py).

It follows NetworkManager's signals, so the state is always current. Commands:
shown, hidden, scan, power(on), join(ssid, password), leave(ssid),
auto(ssid, on), forget(ssid). Message {"ask": ssid}: joining failed, most
likely the password. While the menu is closed results become notifications.
"""
import os
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from backend import Backend, GLib, prop  # noqa: E402
from i18n import T  # noqa: E402

SCAN_EVERY = 20         # s between scans while the menu is open
ATTEMPT_TIMEOUT = 40    # s until a connection that never came up counts as failed

NM = "org.freedesktop.NetworkManager"
NM_PATH = "/org/freedesktop/NetworkManager"
I_DEV, I_WIFI = NM + ".Device", NM + ".Device.Wireless"
I_AP, I_ACTIVE = NM + ".AccessPoint", NM + ".Connection.Active"
I_CONN, I_IP4 = NM + ".Settings.Connection", NM + ".IP4Config"
DEV_ETHERNET, DEV_WIFI = 1, 2
ACTIVATED, DEACTIVATED = 2, 4                       # active connection states
KEY_PSK, KEY_8021X, KEY_SAE = 0x100, 0x200, 0x400   # AP WpaFlags / RsnFlags


def text(ssid):
    return bytes(ssid).decode("utf-8", "replace")


class Wifi(Backend):
    bus_name, root = NM, "/org/freedesktop"
    app, icon = "Wi-Fi", "network-wireless"

    def __init__(self):
        super().__init__()
        self.known = {}         # SSID -> saved connection
        self.nets = {}          # SSID -> network in range
        self.attempt = None     # the connection being brought up
        self.scan_from = None   # LastScan when we asked for a scan
        self.scan_timer = None
        for sig in ("object-added", "object-removed"):
            self.manager.connect(sig, self.on_object)
        self.manager.connect("interface-proxy-signal", self.on_signal)
        self.manager.connect("notify::name-owner", lambda *_a: self.load_known())
        self.load_known()

    # ------------------------------------------------------ saved networks
    def on_object(self, _mgr, obj):
        if obj.get_object_path().startswith(NM_PATH + "/Settings/"):
            self.load_known()               # a connection was saved or deleted

    def on_signal(self, _mgr, _obj, _iface, _sender, name, _params):
        if name == "Updated":               # a saved connection changed
            self.load_known()

    def load_known(self):
        """Saved Wi-Fi connections (their settings are not properties: ask)."""
        paths = [o.get_object_path() for o in self.manager.get_objects()
                 if o.get_interface(I_CONN)]
        found, left = {}, [len(paths)]

        def got(path, err, result):
            if not err:
                conn = result[0].get("connection", {})
                wifi = result[0].get("802-11-wireless")
                if conn.get("type") == "802-11-wireless" and wifi and wifi.get("ssid"):
                    found[text(wifi["ssid"])] = dict(path=path, uuid=conn.get("uuid", ""),
                                                     auto=conn.get("autoconnect", True))
            left[0] -= 1
            if left[0] == 0:
                self.known = found
                self.soon()
        for p in paths:
            self.call(p, I_CONN, "GetSettings", done=lambda e, r, p=p: got(p, e, r))
        if not paths:
            self.known = {}
            self.soon()

    # --------------------------------------------------------------- state
    def device(self, kind=DEV_WIFI):
        return next((o for o in self.manager.get_objects()
                     if prop(o, I_DEV, "DeviceType") == kind), None)

    def ip(self, dev):
        path = prop(dev, I_DEV, "Ip4Config", "/")
        obj = self.manager.get_object(path) if path != "/" else None
        data = prop(obj, I_IP4, "AddressData", [])
        return data[0].get("address", "") if data else ""

    def networks(self, dev):
        """Networks in range, one per SSID (its strongest access point)."""
        active_ap = prop(dev, I_WIFI, "ActiveAccessPoint", "/")
        dev_state = prop(dev, I_DEV, "State", 0)
        nets = {}
        for ap in prop(dev, I_WIFI, "AccessPoints", []):
            obj = self.manager.get_object(ap)
            ssid = text(prop(obj, I_AP, "Ssid", []))
            if not ssid:
                continue                    # hidden network
            strength = prop(obj, I_AP, "Strength", 0)
            is_active = ap == active_ap and dev_state == 100
            old = nets.get(ssid)
            if old and (old["active"] or old["strength"] >= strength) and not is_active:
                continue
            keys = prop(obj, I_AP, "WpaFlags", 0) | prop(obj, I_AP, "RsnFlags", 0)
            wep = bool(prop(obj, I_AP, "Flags", 0) & 1)
            freq = prop(obj, I_AP, "Frequency", 0)
            known = self.known.get(ssid)
            nets[ssid] = dict(
                ssid=ssid, ap=ap, strength=strength, active=is_active,
                secured=bool(keys) or wep, enterprise=bool(keys & KEY_8021X),
                sae_only=bool(keys & KEY_SAE) and not keys & KEY_PSK,
                security=("WPA3" if keys & KEY_SAE else "WPA2" if keys else
                          "WEP" if wep else T("wifi.open")),
                band="6 GHz" if freq > 5925 else "5 GHz" if freq > 4900 else "2.4 GHz",
                known=known is not None, auto=bool(known and known["auto"]),
                status=self.busy.get(ssid, ""))
        if dev_state in range(40, 100) and active_ap != "/":        # connecting
            ssid = text(prop(self.manager.get_object(active_ap), I_AP, "Ssid", []))
            if ssid in nets and not nets[ssid]["status"]:
                nets[ssid]["status"] = T("common.connecting")
        return nets

    def state(self):
        self.check_attempt()
        nm, dev, ether = self.manager.get_object(NM_PATH), self.device(), self.device(DEV_ETHERNET)
        enabled = dev is not None and bool(prop(nm, NM, "WirelessEnabled"))
        self.nets = nets = self.networks(dev) if enabled else {}
        if self.scan_from is not None and prop(dev, I_WIFI, "LastScan", 0) != self.scan_from:
            self.scan_from = None
        by_signal = sorted(nets.values(), key=lambda n: -n["strength"])
        current = [n["ssid"] for n in by_signal if n["active"]]
        return dict(
            nm=nm is not None, adapter=dev is not None, enabled=enabled,
            hw=prop(nm, NM, "WirelessHardwareEnabled", True),
            wired=(self.ip(ether) or T("wifi.no_address")) if prop(ether, I_DEV, "State") == 100 else "",
            scanning=self.scan_from is not None, ip=self.ip(dev) if current else "", current=current,
            saved=[n["ssid"] for n in by_signal if n["known"] and not n["active"]],
            other=[n["ssid"] for n in by_signal if not n["known"] and not n["active"]],
            nets=nets)

    # ------------------------------------------------------------ commands
    def do_shown(self):
        self.visible = True
        self.do_scan()
        if self.scan_timer is None:
            self.scan_timer = GLib.timeout_add_seconds(SCAN_EVERY, lambda: self.do_scan() or True)

    def do_hidden(self):
        self.visible = False
        if self.scan_timer:
            GLib.source_remove(self.scan_timer)
            self.scan_timer = None

    def do_scan(self):
        dev = self.device()
        if dev is None:
            return

        def over(*_a):
            self.scan_from = None
            return self.soon()
        self.scan_from = prop(dev, I_WIFI, "LastScan", 0)
        self.call(dev.get_object_path(), I_WIFI, "RequestScan", GLib.Variant("(a{sv})", ({},)),
                  done=lambda err, _r: over() if err else None)
        GLib.timeout_add_seconds(12, over)      # never "searching" forever
        self.soon()

    def do_power(self, on):
        self.set_prop(NM_PATH, NM, "WirelessEnabled", GLib.Variant("b", on))

    def do_join(self, ssid, password=None):
        n, known = self.nets.get(ssid), self.known.get(ssid)
        dev = self.device()
        if n is None or dev is None or ssid in self.busy:
            return
        self.set_busy(ssid, T("common.connecting"))
        dev = dev.get_object_path()

        def activate(*_a):
            self.call(NM_PATH, NM, "ActivateConnection",
                      GLib.Variant("(ooo)", (known["path"], dev, n["ap"])),
                      done=lambda err, r: self.started(n, err, r and r[0], known["path"], False))
        if known and password:          # saved, but the password changed: store the new one
            self.nmcli(known, "802-11-wireless-security.psk", password, activate)
        elif known:
            activate()
        else:
            settings = {"802-11-wireless": {"ssid": GLib.Variant("ay", ssid.encode())}}
            if password:
                settings["802-11-wireless-security"] = {
                    "key-mgmt": GLib.Variant("s", "sae" if n["sae_only"] else "wpa-psk"),
                    "psk": GLib.Variant("s", password)}
            self.call(NM_PATH, NM, "AddAndActivateConnection",
                      GLib.Variant("(a{sa{sv}}oo)", (settings, dev, n["ap"])),
                      done=lambda err, r: self.started(n, err, r and r[1], r and r[0], True))

    def do_leave(self, ssid):
        active = prop(self.device(), I_DEV, "ActiveConnection", "/")
        if active != "/":
            self.set_busy(ssid, T("common.disconnecting"))
            self.call(NM_PATH, NM, "DeactivateConnection", GLib.Variant("(o)", (active,)),
                      done=lambda _e, _r: (self.busy.pop(ssid, None), self.soon()))

    def do_forget(self, ssid):
        if ssid in self.known:
            self.call(self.known[ssid]["path"], I_CONN, "Delete")

    def do_auto(self, ssid, on):
        if ssid in self.known:
            self.nmcli(self.known[ssid], "connection.autoconnect", "yes" if on else "no",
                       self.load_known)

    @staticmethod
    def nmcli(known, setting, value, then):
        proc = subprocess.Popen(["nmcli", "connection", "modify", "uuid", known["uuid"], setting, value],
                                stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        GLib.child_watch_add(GLib.PRIORITY_DEFAULT, proc.pid, lambda *_a: then())

    # ---------------------------------------- the connection being started
    def started(self, n, err, active, conn, new):
        if err:
            self.failed(n["ssid"], n["secured"], err.message.split(": ")[-1])
            return
        self.attempt = dict(ssid=n["ssid"], active=active, conn=conn, new=new,
                            secured=n["secured"], seen=False, since=GLib.get_monotonic_time())
        self.soon()

    def check_attempt(self):
        """Follow the connection we started: up -> done, gone -> failed."""
        a = self.attempt
        if a is None:
            return
        obj = self.manager.get_object(a["active"]) if a["active"] else None
        state = prop(obj, I_ACTIVE, "State")
        if state == ACTIVATED:
            self.attempt = None
            self.busy.pop(a["ssid"], None)
            if not self.visible:
                self.notify(T("wifi.title"), T("common.connected_to", name=a["ssid"]))
        elif state == DEACTIVATED or (obj is None and a["seen"]) or \
                GLib.get_monotonic_time() - a["since"] > ATTEMPT_TIMEOUT * 1e6:
            self.attempt = None
            if a["new"] and a["conn"]:      # do not keep a wrong password
                self.call(a["conn"], I_CONN, "Delete")
            self.failed(a["ssid"], a["secured"], T("wifi.no_connection"))
        else:
            a["seen"] = a["seen"] or obj is not None
            GLib.timeout_add(500, self.soon)        # look again in a moment

    def failed(self, ssid, secured, err):
        self.busy.pop(ssid, None)
        if not self.visible:
            self.notify(T("wifi.title"), T("common.connect_failed_to", name=ssid), urgent=True)
        elif secured:
            self.send(ask=ssid)
        else:
            self.show_error(ssid, T("common.failed", err=err))
        self.soon()


Wifi().run()
