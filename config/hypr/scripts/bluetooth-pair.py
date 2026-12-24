#!/usr/bin/env python3
"""Pair one Bluetooth device, relaying BlueZ's authentication prompts as JSON lines.

Usage: bluetooth-pair.py /org/bluez/hciN/dev_XX_XX_XX_XX_XX_XX

BlueZ asks the agent registered by the *caller* of Pair(), so the agent only
exists while a pairing the user started is running; Blueman's own agent keeps
serving every other request. Codes travel over stdin/stdout, never argv.

stdout: {"event": "confirm"|"display", "code": "123456"}, {"event": "pin"|"passkey"|"authorize"},
        {"event": "paired", "connected": bool}, {"event": "error", "reason": "..."}
stdin:  "yes", "no" or "code <value>"
"""
import json
import re
import sys

import gi

gi.require_version("Gio", "2.0")
from gi.repository import Gio, GLib  # noqa: E402

BLUEZ = "org.bluez"
AGENT_PATH = "/org/hyprveil/PairingAgent"
AGENT_XML = """<node><interface name="org.bluez.Agent1">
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


def emit(event, **values):
    print(json.dumps({"event": event, **values}), flush=True)


def reason(error):
    name = Gio.DBusError.get_remote_error(error) or ""
    return name.rsplit(".", 1)[-1] or "Failed"


class Pairing:
    def __init__(self, device):
        self.device = device
        self.loop = GLib.MainLoop()
        self.status = 1
        self.waiting = None  # (kind, invocation) of the prompt on screen
        self.bus = Gio.bus_get_sync(Gio.BusType.SYSTEM)

    def call(self, path, interface, method, args=None, timeout=5000):
        return self.bus.call_sync(BLUEZ, path, interface, method, args, None,
                                  Gio.DBusCallFlags.NONE, timeout, None)

    def on_method(self, _bus, _sender, _path, _interface, method, args, invocation):
        values = args.unpack()
        # The agent answers for the one device the user picked, nothing else.
        if values and values[0] != self.device:
            invocation.return_dbus_error("org.bluez.Error.Rejected", "Another device")
            return
        prompts = {"RequestPinCode": "pin", "RequestPasskey": "passkey",
                   "RequestConfirmation": "confirm", "RequestAuthorization": "authorize"}
        if method in prompts:
            kind = prompts[method]
            self.waiting = (kind, invocation)
            if kind == "confirm":
                emit(kind, code=f"{values[1]:06d}")
            else:
                emit(kind)
            return
        if method == "DisplayPasskey":
            emit("display", code=f"{values[1]:06d}")
        elif method == "DisplayPinCode":
            emit("display", code=values[1])
        elif method == "Cancel":
            self.waiting = None
        invocation.return_value(None)

    def on_input(self, channel, _condition):
        status, line, _length, _end = channel.read_line()
        if status != GLib.IOStatus.NORMAL:
            self.cancel()
            return False
        answer = line.strip()
        if not self.waiting:
            return True
        kind, invocation = self.waiting
        if answer == "no":
            self.waiting = None
            invocation.return_dbus_error("org.bluez.Error.Rejected", "Rejected by the user")
        elif kind in ("confirm", "authorize") and answer == "yes":
            self.waiting = None
            invocation.return_value(None)
        elif kind == "pin" and re.fullmatch(r"code .{1,16}", answer):
            self.waiting = None
            invocation.return_value(GLib.Variant("(s)", (answer[5:],)))
        elif kind == "passkey" and re.fullmatch(r"code [0-9]{1,6}", answer):
            self.waiting = None
            invocation.return_value(GLib.Variant("(u)", (int(answer[5:]),)))
        else:
            emit(kind, retry=True)
        return True

    def cancel(self):
        try:
            self.call(self.device, "org.bluez.Device1", "CancelPairing")
        except GLib.Error:
            pass
        self.loop.quit()

    def on_paired(self, bus, result):
        try:
            bus.call_finish(result)
        except GLib.Error as error:
            if reason(error) != "AlreadyExists":
                emit("error", reason=reason(error))
                self.loop.quit()
                return
        try:
            # Trusted is what lets a headset reconnect on its own next time.
            self.call(self.device, "org.freedesktop.DBus.Properties", "Set",
                      GLib.Variant("(ssv)", ("org.bluez.Device1", "Trusted", GLib.Variant("b", True))))
        except GLib.Error:
            pass
        connected = True
        try:
            self.call(self.device, "org.bluez.Device1", "Connect", timeout=20000)
        except GLib.Error:
            connected = False  # Paired is still a success; phones often refuse this.
        emit("paired", connected=connected)
        self.status = 0
        self.loop.quit()

    def run(self):
        interface = Gio.DBusNodeInfo.new_for_xml(AGENT_XML).interfaces[0]
        self.bus.register_object(AGENT_PATH, interface, self.on_method, None, None)
        try:
            self.call("/org/bluez", "org.bluez.AgentManager1", "RegisterAgent",
                      GLib.Variant("(os)", (AGENT_PATH, "KeyboardDisplay")))
        except GLib.Error as error:
            emit("error", reason=reason(error))
            return 1
        channel = GLib.IOChannel.unix_new(sys.stdin.fileno())
        GLib.io_add_watch(channel, GLib.PRIORITY_DEFAULT,
                          GLib.IOCondition.IN | GLib.IOCondition.HUP, self.on_input)
        self.bus.call(BLUEZ, self.device, "org.bluez.Device1", "Pair", None, None,
                      Gio.DBusCallFlags.NONE, 90000, None, self.on_paired)
        self.loop.run()
        try:
            self.call("/org/bluez", "org.bluez.AgentManager1", "UnregisterAgent",
                      GLib.Variant("(o)", (AGENT_PATH,)))
        except GLib.Error:
            pass
        return self.status


if __name__ == "__main__":
    if len(sys.argv) != 2 or not re.fullmatch(r"/org/bluez/hci\d+/dev(_[0-9A-Fa-f]{2}){6}", sys.argv[1]):
        print("Usage: bluetooth-pair.py /org/bluez/hciN/dev_XX_XX_XX_XX_XX_XX", file=sys.stderr)
        sys.exit(2)
    sys.exit(Pairing(sys.argv[1]).run())
