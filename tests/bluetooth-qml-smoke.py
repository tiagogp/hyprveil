#!/usr/bin/env python3
"""Real Qt state-machine checks; mocked BlueZ/Process, no hardware/session required.

Run with PySide6 installed. This does not test actual radio, PIN, or D-Bus.
"""
import os
os.environ.setdefault("QT_QPA_PLATFORM", "offscreen")
import pathlib
import tempfile
from PySide6.QtCore import QUrl, qInstallMessageHandler
from PySide6.QtQuick import QQuickItem
from PySide6.QtGui import QGuiApplication
from PySide6.QtQml import QQmlEngine, QQmlComponent

repo = pathlib.Path(__file__).resolve().parent.parent
app = QGuiApplication([])
with tempfile.TemporaryDirectory(prefix="hyprveil-bt-qml-") as directory:
    scratch = pathlib.Path(directory)
    def put(path, content):
        target = scratch / path
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(content)
    def module(name, definitions):
        folder = name.replace(".", "/")
        lines = ["module " + name]
        for name, (content, singleton) in definitions.items():
            put(folder + "/" + name + ".qml", ("pragma Singleton\n" if singleton else "") + content)
            lines.append(("singleton " if singleton else "") + name + " 1.0 " + name + ".qml")
        put(folder + "/qmldir", "\n".join(lines))
    module("Quickshell", {"Singleton": ('import QtQml\nQtObject { default property list<QtObject> data }', False), 'ScriptModel': ('import QtQml\nimport QtQml.Models\nListModel { property var values: []; property string objectProp: ""; function sync() { clear(); for (const v of values) append({modelData: v}); } onValuesChanged: sync(); Component.onCompleted: sync() }', False), "Quickshell": ('import QtQml\nQtObject { function env(name) {return "/isolated";} }', True)})
    module("Quickshell.Io", {"Process": ('import QtQml\nQtObject { property var command: []; property bool running: false; property bool stdinEnabled: false; property QtObject stdout; property string written: ""; function write(text) { written += text; } signal exited(int exitCode, int exitStatus) }', False),
        "SplitParser": ('import QtQml\nQtObject { signal read(string data) }', False)})
    module("Quickshell.Bluetooth", {
        "Bluetooth": ('import QtQml\nQtObject { property var adapters: ({values: []}); property var defaultAdapter: null }', True),
        "BluetoothDeviceState": ('import QtQml\nQtObject { enum Value { Disconnected, Connected, Connecting, Disconnecting } }', False),
    })
    service_source = (repo / "config/quickshell/Services/BluetoothService.qml").read_text().replace("pragma Singleton\n", "")
    service_source = service_source.rsplit("}", 1)[0] + "function triggerScanStartForTest() { scanStart.triggered(); }\nproperty alias helper: pairer\n}"
    put("BluetoothUnderTest.qml", service_source)
    put("Harness.qml", '''import QtQuick
import Quickshell.Bluetooth
Item {
 property string result: ""
 QtObject { id: a; property string adapterId: "hci0"; property string name: "Internal"; property bool enabled: true; property bool discovering: false; property var devices: ({values:[d]}) }
 QtObject { id: b; property string adapterId: "hci1"; property string name: "USB"; property bool enabled: true; property bool discovering: false; property var devices: ({values:[]}) }
 QtObject { id: d; property string dbusPath: "/device"; property string name: ""; property string deviceName: ""; property string address: "AA:BB:CC:DD:EE:FF"; property bool connected: false; property bool paired: true; property bool blocked: false; property int state: BluetoothDeviceState.Disconnected; property int calls: 0
 function connect() { calls++; state = BluetoothDeviceState.Connecting; }
 function disconnect() { calls++; connected = false; state = BluetoothDeviceState.Disconnected; }
 function forget() { paired = false; }
 }
 BluetoothUnderTest { id: service; adaptersModel: ({values:[a,b]}); preferredAdapter: a }
 function expect(value, label) { if (!value) throw new Error(label); }
 Component.onCompleted: {
  try {
   expect(service.adapter === a, "default adapter");
   expect(service.label(d) === d.address, "unnamed address fallback");
   service.scan(); expect(!a.discovering, "inactive must not scan");
   service.active = true; service.scan(); expect(a.discovering && service.scanOwner === a, "owned discovery");
   service.active = false; expect(!a.discovering && !service.scanOwner, "close releases own scan");
   a.discovering = true; service.active = true; service.scan(); expect(!service.scanOwner, "external scan not owned");
   service.active = false; expect(a.discovering, "external scan not stopped"); a.discovering = false;
   service.active = true; service.scan(); service.selectedAdapterId = "hci1";
   expect(!a.discovering && service.adapter === b && service.devices.length === 0, "adapter scope and release");
   service.selectedAdapterId = "hci0";
   service.scan(); a.discovering = false; service.triggerScanStartForTest();
   expect(!service.scanOwner && service.error.length > 0 && service.notice.length === 0, "rejected discovery is an error");
   service.begin(d, "connect"); expect(service.busy && d.calls === 1, "connect tracked");
   service.begin(d, "connect"); expect(d.calls === 1, "duplicate operation rejected");
   d.connected = true; d.state = BluetoothDeviceState.Connected; expect(!service.busy, "backend confirms connect");
   service.begin(d, "disconnect"); expect(!service.busy && !d.connected, "backend confirms disconnect");
   d.paired = false; service.begin(d, "connect"); expect(!service.busy && service.error.length > 0, "unpaired needs native authentication");
   d.paired = true; service.begin(d, "connect"); service.cancelConnection(); expect(!service.busy && d.calls === 4, "cancel pending connection");
   service.begin(d, "forget"); expect(!service.busy && !d.paired && service.devices.length === 1, "forget confirmed while discovered device remains");
   service.pair(d);
   expect(service.busy && service.helper.running && service.helper.command[1] === "/device", "pairing starts the helper");
   service.handlePairing('{"event": "confirm", "code": "012345"}');
   expect(service.prompt === "confirm" && service.promptCode === "012345", "code to compare is shown");
   service.answerPrompt(true, ""); expect(service.helper.written === "yes\\n" && !service.prompt, "accepted code");
   service.handlePairing('{"event": "pin"}'); service.answerPrompt(true, "0000");
   expect(service.helper.written === "yes\\ncode 0000\\n", "typed PIN");
   service.handlePairing('not json'); expect(service.busy, "garbage from the helper ignored");
   service.handlePairing('{"event": "error", "reason": "AuthenticationFailed"}');
   expect(!service.busy && service.error.includes("código"), "pairing failure explained");
   service.helper.running = false; service.helper.exited(0, 0); service.pair(d); service.cancelConnection();
   expect(!service.busy && !service.helper.stdinEnabled, "cancel closes the helper");
   service.helper.running = false; service.helper.exited(0, 0); expect(service.helper.stdinEnabled, "helper reusable");
   service.pair(d); service.handlePairing('{"event": "paired", "connected": true}');
   expect(!service.busy && service.notice.includes("conectado"), "paired and connected");
   service.helper.running = false; service.helper.exited(0, 0);
   service.pair(d); service.helper.running = false; service.helper.exited(1, 0);
   expect(!service.busy && service.error.length > 0, "helper crash releases the UI");
   d.paired = true; service.begin(d, "connect"); a.enabled = false;
   expect(!service.busy && service.error.length > 0, "radio off releases pending operation immediately");
   a.enabled = true; service.begin(d, "connect"); service.pendingDevice = null;
   expect(!service.busy && service.error.length > 0, "invalidated backend object does not leave UI busy");
   a.devices = {values: []};
   service.begin(d, "connect"); expect(!service.busy, "removed target rejected");
   service.openManager(); expect(service.managerRunning, "tracked mature manager");
   result = "PASS: 30 Bluetooth discovery, adapter, device, pairing and operation scenarios";
  } catch (error) { result = "FAIL: " + error; }
 }
}''')
    engine = QQmlEngine()
    engine.addImportPath(str(scratch))
    component = QQmlComponent(engine, QUrl.fromLocalFile(str(scratch / "Harness.qml")))
    obj = component.create()
    if obj is None:
        raise RuntimeError("\n".join(error.toString() for error in component.errors()))
    result = obj.property("result")
    print(result)
    if not result.startswith("PASS:"):
        raise SystemExit(1)

    # Parse and lay out the real Ateliê components, not hand-written stand-ins.
    for name in ["Tokens.qml", "Accent.qml", "Surface.qml", "Glyph.qml", "Glide.qml", "Dissolve.qml"]:
        put("shell/" + name, (repo / "config/quickshell" / name).read_text())
    put("shell/qmldir", "singleton Tokens 1.0 Tokens.qml\nsingleton Accent 1.0 Accent.qml\nSurface 1.0 Surface.qml\nGlyph 1.0 Glyph.qml\nGlide 1.0 Glide.qml\nDissolve 1.0 Dissolve.qml")
    for name in ["BluetoothSection.qml", "Section.qml", "Button.qml", "Toggle.qml", "ToggleRow.qml", "SectionLabel.qml", "BusyBar.qml", "TextBox.qml", "EmptyState.qml"]:
        put("shell/Panel/" + name, (repo / "config/quickshell/Panel" / name).read_text())
    put("shell/Services/BluetoothService.qml", (repo / "config/quickshell/Services/BluetoothService.qml").read_text())
    put("shell/Services/Motion.qml", "pragma Singleton\nimport QtQml\nQtObject { function duration(ms) { return 0; } }")
    put("shell/Services/qmldir", "singleton BluetoothService 1.0 BluetoothService.qml\nsingleton Motion 1.0 Motion.qml")
    put("ViewHarness.qml", '''import QtQuick
import "shell/Panel"
import "shell/Services"
Item {
 width: 320; height: 1000
 QtObject { id: adapter; property string adapterId: "hci0"; property string name: "Adaptador Bluetooth"; property bool enabled: true; property bool discovering: false; property var devices: ({values:[device]}) }
 QtObject { id: adapterB; property string adapterId: "hci1"; property string name: "USB adapter"; property bool enabled: true; property bool discovering: false; property var devices: ({values:[]}) }
 QtObject { id: device; property string dbusPath: "/device"; property string name: "A very long Bluetooth headset name that must elide"; property string address: "AA:BB:CC:DD:EE:FF"; property bool connected: false; property bool paired: true; property bool pairing: false; property bool trusted: true; property string icon: "audio-headset"; property bool blocked: false; property int state: 0; property bool batteryAvailable: true; property real battery: 0 }
 BluetoothSection { id: panel; objectName: "panel"; width: parent.width; height: implicitHeight; active: true }
 function testPhase(mode: string) {
  BluetoothService.adaptersModel = {values: mode === "none" ? [] : mode === "multi" ? [adapter, adapterB] : [adapter]};
 }
 Component.onCompleted: {
  BluetoothService.adaptersModel = {values:[adapter]};
  BluetoothService.preferredAdapter = adapter;
  panel.detailsDevice = device;
  panel.forgetTarget = device;
 }
}''')
    messages = []
    qInstallMessageHandler(lambda kind, context, message: messages.append(message))
    ui_engine = QQmlEngine()
    ui_engine.addImportPath(str(scratch))
    ui_component = QQmlComponent(ui_engine, QUrl.fromLocalFile(str(scratch / "ViewHarness.qml")))
    ui = ui_component.create()
    if ui is None:
        raise RuntimeError("\n".join(error.toString() for error in ui_component.errors()))
    for width in [320, 340]:
        ui.setProperty("width", width)
        for phase in ["none", "single", "multi"]:
            ui.testPhase(phase)
            for _ in range(10):
                app.processEvents()
            panel = ui.findChild(QQuickItem, "panel")
            assert panel.height() > 0 and panel.implicitHeight() > 0, (width, phase)
            for item in panel.findChildren(QQuickItem):
                assert item.height() >= 0, (width, phase, item)
    messages = [message for message in messages if not message.startswith("Populating font family aliases")]
    if messages:
        raise RuntimeError("\n".join(messages))
    print("PASS: real Ateliê Bluetooth layouts at 320/340px, absent/single/multiple adapters, long name, 0% battery and removal confirmation; no Qt warnings")
    qInstallMessageHandler(None)
