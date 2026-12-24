#!/usr/bin/env python3
"""Run production Wi-Fi state/UI in real Qt with an isolated NM mock.

Optional development check: PYTHONPATH=/path/to/PySide6 python3 tests/wifi-qml-smoke.py
No NetworkManager, Wayland, credentials, HOME or real radio is accessed.
"""
import os
os.environ['QT_QPA_PLATFORM'] = 'offscreen'
import pathlib
import shutil
import tempfile
import json
from PySide6.QtCore import QUrl, QObject, qInstallMessageHandler
from PySide6.QtGui import QGuiApplication
from PySide6.QtQml import QQmlEngine, QQmlComponent
from PySide6.QtTest import QTest

repo = pathlib.Path(__file__).resolve().parents[1]
app = QGuiApplication([])
messages = []
qInstallMessageHandler(lambda kind, ctx, msg: messages.append(msg))
with tempfile.TemporaryDirectory(prefix='hyprveil-wifi-') as temporary:
    scratch = pathlib.Path(temporary)
    shutil.copytree(repo / 'config/quickshell', scratch / 'shell')
    def put(path, text):
        file = scratch / path
        file.parent.mkdir(parents=True, exist_ok=True)
        file.write_text(text + '\n')
    def module(name, types):
        folder = name.replace('.', '/')
        lines = ['module ' + name]
        for cls, (source, singleton) in types.items():
            put(folder + '/' + cls + '.qml', ('pragma Singleton\n' if singleton else '') + source)
            lines.append(('singleton ' if singleton else '') + cls + ' 1.0 ' + cls + '.qml')
        put(folder + '/qmldir', '\n'.join(lines))
    module('Quickshell', {'Singleton': ('import QtQml\nQtObject { default property list<QtObject> data }', False),
        'ScriptModel': ('import QtQml\nimport QtQml.Models\nListModel { property var values: []; property string objectProp: ""; function sync() { clear(); for (const v of values) append({modelData: v}); } onValuesChanged: sync(); Component.onCompleted: sync() }', False),
        'Quickshell': ('import QtQml\nQtObject { function env(name) { return "/isolated"; } }', True)})
    module('Quickshell.Io', {
        'Process': ('''import QtQml
QtObject { objectName: "mockEditor"; property var command; property bool running: false;
property var environment; property QtObject stdout; property bool stdinEnabled: false; property string written: "";
function write(text) { written += text; } signal exited(int code, int status) }''', False),
        'SplitParser': ('import QtQml\nQtObject { signal read(string data) }', False),
        'StdioCollector': ('''import QtQml
QtObject { property string text: ""; signal streamFinished() }''', False),
    })
    module('Quickshell.Networking', {
        'Networking': ('''import QtQml
QtObject { property var devices: ({values:[]}); property bool wifiEnabled: true;
property bool wifiHardwareEnabled: true; }''', True),
        'DeviceType': ('import QtQml\nQtObject { enum Value { Wifi, Ethernet } }', False),
        'WifiSecurityType': ('import QtQml\nQtObject { enum Value { Open, WpaPsk, Wpa2Psk, Sae, Owe, WpaEap, Unknown } }', False),
    })
    put('shell/Time.qml', 'pragma Singleton\nimport QtQml\nQtObject { readonly property date today: new Date() }')
    put('shell/Services/Motion.qml', 'pragma Singleton\nimport QtQml\nQtObject { function duration(ms) { return 0; } }')
    put('shell/Services/qmldir', 'singleton Network 1.0 Network.qml\nsingleton Motion 1.0 Motion.qml')
    put('MockDevice.qml', '''import QtQml
import Quickshell.Networking
QtObject {
    property string name: "wlan0"
    property int type: DeviceType.Wifi
    property bool connected: false
    property bool scannerEnabled: false
    property var networks: ({values:[]})
}''')
    put('MockNetwork.qml', '''import QtQml
import Quickshell.Networking
QtObject {
    property var device
    property string name: "Atelie"
    property bool known: false
    property bool connected: false
    property bool stateChanging: false
    property real signalStrength: 0.8
    property int security: WifiSecurityType.Wpa2Psk
    property int disconnectCalls: 0
    property int forgetCalls: 0
    function disconnect() { disconnectCalls++; stateChanging = false; connected = false; }
    function forget() { forgetCalls++; known = false; }
}''')
    put('Harness.qml', '''import QtQuick
import Quickshell.Networking
import "shell/Services" as Services
import "shell/Panel"
Item {
    id: root
    width: 360; height: 900
    property var checks: []
    property var errors: []
    property var service: Services.Network
    property var doomed: null
    Component { id: networkFactory; MockNetwork {} }
    property alias panel: panel
    property alias first: first
    property alias second: second
    property alias wifi: wifi
    property alias backup: backup
    QtObject {
        id: backend
        property var devices: ({values:[wifi, backup]})
        property bool wifiEnabled: true
        property bool wifiHardwareEnabled: true
    }
    MockDevice { id: wifi; networks: ({values:[first, second, hidden]}) }
    MockDevice { id: backup; name: "wlan1"; networks: ({values:[other]}) }
    MockNetwork { id: first; device: wifi }
    MockNetwork { id: second; device: wifi; name: "Saved"; known: true; signalStrength: .1 }
    MockNetwork { id: hidden; device: wifi; name: "" }
    MockNetwork { id: other; device: backup; name: "Other" }
    WifiSection { id: panel; width: root.width; active: false }
    function check(label, valid) {
        checks.push(label);
        if (!valid) errors.push(label);
    }
    function setup() { Services.Network.backend = backend; }
    function exercise() {
        const n = Services.Network;
        const wired = Array.from(n.data).find(item => item.objectName === "wiredStatus");
        wired.stdout.text = "ethernet:ens160:connected\\nloopback:lo:connected (externally)";
        wired.stdout.streamFinished();
        check("older backend shows Ethernet from NetworkManager", n.wiredInterface === "ens160");
        wired.stdout.text = "ethernet:ens160:disconnected\\nloopback:lo:connected (externally)";
        wired.stdout.streamFinished();
        check("disconnected Ethernet clears the network label", n.wiredInterface === "");
        check("hidden networks filtered and saved sorted first", n.networks.length === 2 && n.networks[0] === second);
        check("scanner idle when panel closed", !wifi.scannerEnabled);
        panel.active = true;
        check("scanner enabled only on selected adapter", wifi.scannerEnabled && !backup.scannerEnabled);
        n.selectDevice("wlan1");
        check("switch moves scanner", !wifi.scannerEnabled && backup.scannerEnabled);
        n.selectDevice("wlan0");
        n.connectNetwork(first);
        check("new protected network asks for its password first", n.passwordNetwork === first && !n.busy && n.joiner === null);
        n.submitPassword("test-only-secret");
        check("password goes to the helper on stdin only", n.busy && n.passwordNetwork === null
            && n.joiner.written === "test-only-secret\\n" && !n.joiner.command.join(" ").includes("test-only-secret"));
        check("helper gets adapter, network and key type", n.joiner.command.slice(1).join(" ") === "join wlan0 Atelie wpa-psk");
        answer("auth");
        check("bad password is retryable", n.passwordNetwork === first && n.error.length > 0 && !n.busy);
        n.cancelPassword();
        check("password cancellation", n.passwordNetwork === null);
        n.connectNetwork(second);
        check("saved network needs no password", n.busy && n.joiner.written === "\\n");
        answer("connected"); second.connected = true;
        check("successful saved connection completes", !n.busy && n.message.includes("Saved"));
        n.disconnectNetwork(second);
        check("disconnect completes", second.disconnectCalls === 1 && !n.busy && !second.connected);
        n.forgetNetwork(second);
        check("forget saved profile completes", second.forgetCalls === 1 && !second.known && !n.busy);
        second.known = true; n.connectNetwork(second);
        const late = n.joiner;
        n.cancel();
        check("cancel stops the helper", !late.running && n.joiner === null);
        late.stdout.text = "auth"; late.exited(0, 0);
        check("late failure after cancel ignored", !n.busy && n.passwordNetwork === null && n.error === "");
        for (const [reason, words] of [["not-found", "não foi encontrada"], ["no-address", "endereço"], ["timeout", "não respondeu"], ["", "Não foi possível conectar"]]) {
            n.connectNetwork(second); answer(reason);
            check("reason explained: " + (reason || "crash"), !n.busy && n.error.includes(words));
        }
        n.joinHidden("Oculta", "curta");
        check("short hidden password refused", !n.busy && n.error.includes("8 a 64"));
        n.joinHidden(" Oculta ", "test-only-secret");
        check("hidden network joins by name", n.joiningHidden && n.joiner.command.slice(3).join(" ") === "Oculta wpa-psk hidden");
        answer("auth");
        check("hidden bad password explained", !n.busy && n.error.includes("Oculta"));
        n.connectNetwork(second);
        n.selectDevice("wlan1");
        check("adapter switch cancels pending connection", !n.busy && n.target === null && !wifi.scannerEnabled && backup.scannerEnabled);
        n.selectDevice("wlan0");
        first.known = true; n.connectNetwork(first);
        wifi.networks = ({values:[second]});
        check("disappearing network fails clearly", !n.busy && n.error.length > 0);
        wifi.networks = ({values:[first,second]});
        first.known = false; first.security = WifiSecurityType.WpaEap;
        n.connectNetwork(first);
        check("enterprise goes to advanced editor", !n.busy && n.joiner === null && n.error.includes("avançada"));
        first.security = WifiSecurityType.Wpa2Psk;
        backend.wifiHardwareEnabled = false;
        check("hardware block releases scanner", !wifi.scannerEnabled);
        n.setEnabled(true);
        check("hardware block visible", n.error.includes("bloqueado"));
        backend.wifiHardwareEnabled = true;
        panel.active = false;
        wifi.scannerEnabled = true;
        panel.active = true; panel.active = false;
        check("existing scanner consumer preserved", wifi.scannerEnabled);
        wifi.scannerEnabled = false;
        panel.active = true;
        wifi.connected = true; n.connectivity = 2;
        check("captive portal visible", n.connectivityMessage.includes("portal"));
        check("a warning waits for the link to settle", n.unreachable && !n.offline);
        n.connectivity = 4;
        check("full connectivity is quiet", !n.unreachable && n.connectivityMessage === "");
        n.connectivity = 0;
        check("unknown connectivity is quiet", !n.unreachable);
        n.connectNetwork(first);
    }
    function answer(result) { const j = service.joiner; j.stdout.text = result + "\\n"; j.exited(0, 0); }
    function closePrompt() { panel.active = false; }
    function requestPassword() {
        panel.active = true;
        service.connectNetwork(first);
    }
    function submitUiPassword() { panel.submitPassword(); }
    function assertUiSubmission() {
        check("UI submits password to the helper", service.joiner?.written === "test-only-secret\\n" && service.passwordNetwork === null);
        service.cancel();
    }
    function switchAdapter() { service.selectDevice("wlan1"); }
    function restoreAdapter() { service.selectDevice("wlan0"); }
    function radioOff() { service.setEnabled(false); }
    function radioOn() { service.setEnabled(true); }
    function startTimeout() { panel.active = true; service.operationTimeout = 20; second.known = true; service.connectNetwork(second); }
    function checkTimeout() { check("finite deadline cancels request", !service.busy && service.error.includes("demorou") && service.joiner === null); }
    function destroyPending(action) {
        service.operationTimeout = 45000;
        doomed = networkFactory.createObject(root, {device:wifi, known:true});
        wifi.networks = ({values:[doomed]});
        if (action === "forget") {
            // Keep forget pending until the native object is destroyed.
            service.begin(doomed, "forget");
        } else service.connectNetwork(doomed);
        doomed.destroy();
    }
    function checkDestroyed(action) {
        check("destroyed QObject clears busy " + action, !service.busy && service.target === null);
        if (action === "forget") check("destroyed forgotten network acknowledged", service.message === "Rede removida.");
        wifi.networks = ({values:[first, second]});
    }
    function crashEditor() {
        service.openAdvanced();
        for (let i = 0; i < service.data.length; i++) {
            const child = service.data[i];
            if (child.objectName === "mockEditor") child.exited(0, 1);
        }
        check("editor crash with zero code reported", service.error.includes("Não foi possível abrir"));
    }
    function removeAdapters() {
        backend.devices = ({values:[]});
        check("adapter hot unplug safe", service.device === null && !service.busy);
    }
}''')
    engine = QQmlEngine()
    engine.addImportPath(str(scratch))
    component = QQmlComponent(engine, QUrl.fromLocalFile(str(scratch / 'Harness.qml')))
    if component.isError():
        raise RuntimeError('\n'.join(e.toString() for e in component.errors()))
    root = component.create()
    if root is None:
        raise RuntimeError('\n'.join(e.toString() for e in component.errors()))
    root.setup()
    root.exercise()
    QTest.qWait(10)
    password = root.findChild(QObject, 'wifiPassword')
    assert password is not None
    password.setProperty('text', 'temporary-not-real')
    root.closePrompt()
    assert password.property('text') == '', 'password must clear on panel close'
    root.requestPassword()
    password.setProperty('text', 'test-only-secret')
    root.submitUiPassword()
    assert password.property('text') == '', 'password must clear before submission'
    root.assertUiSubmission()
    root.requestPassword()
    password.setProperty('text', 'temporary-not-real')
    root.switchAdapter()
    assert password.property('text') == '', 'password must clear on adapter switch'
    root.restoreAdapter()
    root.requestPassword()
    password.setProperty('text', 'temporary-not-real')
    root.radioOff()
    assert password.property('text') == '', 'password must clear on radio disable'
    root.radioOn()
    root.startTimeout()
    QTest.qWait(60)
    root.checkTimeout()
    root.destroyPending('connect')
    QTest.qWait(10)
    root.checkDestroyed('connect')
    root.destroyPending('forget')
    QTest.qWait(10)
    root.checkDestroyed('forget')
    root.crashEditor()
    root.removeAdapters()
    QTest.qWait(10)
    errors = root.property('errors').toVariant()
    checks = root.property('checks').toVariant()
    root.deleteLater()
    app.processEvents()
    assert not errors, errors
    relevant = [m for m in messages if any(s in m for s in ['ReferenceError', 'TypeError', 'Unable to assign', 'Binding loop', 'not defined'])]
    assert not relevant, relevant
    print(json.dumps({'checks': len(checks) + 4, 'result': 'passed', 'qml_warnings': messages}, indent=2))
