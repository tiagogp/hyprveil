#!/usr/bin/env python3
"""Wi-Fi connections and link details, straight from NetworkManager.

The Quickshell build in Fedora can only start a connection: it has no way to
send a password and never says why an attempt failed. This fills that gap.

Usage: network-tools.py details
           JSON: {"connectivity": 0-4, "links": [active connections]}
       network-tools.py join IFACE SSID KEYMGMT [hidden]
           KEYMGMT is open, owe, wpa-psk or sae. The password (or an empty line,
           to use the saved one) is read from stdin. Prints one word: connected,
           auth, not-found, no-address, no-device, invalid-password, timeout,
           cancelled or failed. SIGTERM cancels the attempt.
"""
import json
import signal
import sys

import gi

gi.require_version("Gio", "2.0")
from gi.repository import Gio, GLib, GLibUnix  # noqa: E402

NM = "org.freedesktop.NetworkManager"
ROOT = "/org/freedesktop/NetworkManager"
ACTIVATED, FAILED = 100, 120
SETTINGS = NM + ".Settings"
# NM_DEVICE_STATE_REASON_*: what a person can act on, everything else is "failed".
REASONS = {5: "no-address", 6: "no-address", 15: "no-address", 16: "no-address", 17: "no-address",
           7: "auth", 8: "auth", 9: "auth", 10: "auth", 11: "auth", 53: "not-found"}
TYPES = {1: "ethernet", 2: "wifi"}


class Manager:
    def __init__(self):
        self.bus = Gio.bus_get_sync(Gio.BusType.SYSTEM)

    def call(self, path, interface, method, args=None):
        return self.bus.call_sync(NM, path, interface, method, args, None,
                                  Gio.DBusCallFlags.NONE, 10000, None)

    def properties(self, path, interface):
        if path == "/":
            return {}
        reply = self.call(path, "org.freedesktop.DBus.Properties", "GetAll",
                          GLib.Variant("(s)", (interface,)))
        return reply.unpack()[0]

    def devices(self):
        for path in self.call(ROOT, NM, "GetDevices").unpack()[0]:
            yield path, self.properties(path, NM + ".Device")

    def details(self):
        rows = []
        for path, device in self.devices():
            kind = TYPES.get(device["DeviceType"])
            if not kind or device["State"] != ACTIVATED:
                continue
            ip4 = self.properties(device["Ip4Config"], NM + ".IP4Config")
            ip6 = self.properties(device["Ip6Config"], NM + ".IP6Config")
            link = self.properties(path, NM + (".Device.Wireless" if kind == "wifi" else ".Device.Wired"))
            active = self.properties(device["ActiveConnection"], NM + ".Connection.Active")
            speed = link.get("Bitrate", 0) // 1000 if kind == "wifi" else link.get("Speed", 0)
            rows.append({
                "device": device["Interface"], "type": kind, "name": active.get("Id", ""),
                "ipv4": [a["address"] for a in ip4.get("AddressData", [])],
                "ipv6": [a["address"] for a in ip6.get("AddressData", [])
                         if not a["address"].startswith("fe80")],
                "gateway": ip4.get("Gateway", ""),
                "dns": [n["address"] for n in ip4.get("NameserverData", [])],
                "mac": device.get("HwAddress", ""), "speed": speed,
            })
        connectivity = self.properties(ROOT, NM).get("Connectivity", 0)
        return {"connectivity": connectivity, "links": rows}

    def saved(self, ssid):
        """Path and settings of the saved profile for this network, if any."""
        for path in self.call(ROOT + "/Settings", SETTINGS, "ListConnections").unpack()[0]:
            settings = self.call(path, SETTINGS + ".Connection", "GetSettings").unpack()[0]
            if bytes(settings.get("802-11-wireless", {}).get("ssid", [])) == ssid:
                return path
        return None

    def set_password(self, path, key_mgmt, secret):
        reply = self.call(path, SETTINGS + ".Connection", "GetSettings").get_child_value(0)
        # Rebuilt from the original variants so that no other setting changes type.
        settings = {}
        for n in range(reply.n_children()):
            group = reply.get_child_value(n)
            values = group.get_child_value(1)
            settings[group.get_child_value(0).get_string()] = {
                values.get_child_value(m).get_child_value(0).get_string():
                    values.get_child_value(m).get_child_value(1).get_variant()
                for m in range(values.n_children())}
        settings["802-11-wireless-security"] = {
            "key-mgmt": GLib.Variant("s", key_mgmt), "psk": GLib.Variant("s", secret)}
        self.call(path, SETTINGS + ".Connection", "Update", GLib.Variant("(a{sa{sv}})", (settings,)))

    def join(self, interface, name, key_mgmt, secret, hidden):
        device = next((p for p, d in self.devices()
                       if d["Interface"] == interface and d["DeviceType"] == 2), None)
        if not device:
            return "no-device"
        ssid = name.encode()
        loop, outcome = GLib.MainLoop(), {"value": "timeout"}

        def done(value):
            outcome["value"] = value
            loop.quit()
            return GLib.SOURCE_REMOVE

        def changed(_bus, _sender, _path, _interface, _signal, args):
            state, _old, reason = args.unpack()
            if state == ACTIVATED:
                done("connected")
            elif state == FAILED:
                done(REASONS.get(reason, "failed"))

        self.bus.signal_subscribe(NM, NM + ".Device", "StateChanged", device, None,
                                  Gio.DBusSignalFlags.NONE, changed)
        GLibUnix.signal_add(GLib.PRIORITY_HIGH, signal.SIGTERM, done, "cancelled")
        GLib.timeout_add_seconds(40, done, "timeout")

        created = None
        connection = self.saved(ssid)
        if connection:
            if secret:
                self.set_password(connection, key_mgmt, secret)
            active = self.call(ROOT, NM, "ActivateConnection",
                               GLib.Variant("(ooo)", (connection, device, "/"))).unpack()[0]
        else:
            settings = {
                "connection": {"id": GLib.Variant("s", name),
                               "type": GLib.Variant("s", "802-11-wireless")},
                "802-11-wireless": {"ssid": GLib.Variant("ay", ssid),
                                    "hidden": GLib.Variant("b", hidden)},
                "ipv4": {"method": GLib.Variant("s", "auto")},
                "ipv6": {"method": GLib.Variant("s", "auto")},
            }
            if key_mgmt != "open":
                security = {"key-mgmt": GLib.Variant("s", key_mgmt)}
                if secret:
                    security["psk"] = GLib.Variant("s", secret)
                settings["802-11-wireless-security"] = security
            created, active = self.call(ROOT, NM, "AddAndActivateConnection", GLib.Variant(
                "(a{sa{sv}}oo)", (settings, device, "/"))).unpack()
        loop.run()

        if outcome["value"] in ("cancelled", "timeout"):
            try:
                self.call(ROOT, NM, "DeactivateConnection", GLib.Variant("(o)", (active,)))
            except GLib.Error:
                pass
        if outcome["value"] != "connected" and created:
            # Do not leave a profile behind that will never connect.
            self.call(created, SETTINGS + ".Connection", "Delete")
        return outcome["value"]


def main(argv):
    try:
        if argv == ["details"]:
            print(json.dumps(Manager().details()))
            return 0
        if (len(argv) in (4, 5) and argv[0] == "join" and 0 < len(argv[2].encode()) <= 32
                and argv[3] in ("open", "owe", "wpa-psk", "sae") and argv[4:] in ([], ["hidden"])):
            secret = sys.stdin.readline().rstrip("\n")
            if secret and argv[3] == "wpa-psk" and not 8 <= len(secret.encode()) <= 64:
                print("invalid-password")
                return 1
            result = Manager().join(argv[1], argv[2], argv[3], secret, len(argv) == 5)
            print(result)
            return 0 if result == "connected" else 1
    except GLib.Error as error:
        print(error.message, file=sys.stderr)
        print("unavailable")
        return 1
    print(__doc__, file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
