pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Networking

// NetworkManager owns the radio, credentials and connection lifecycle. The UI
// only owns a scanner while visible and a finite request; no background polling.
Singleton {
    id: root
    property var backend: Networking
    property bool active: false
    property string selectedDeviceName: ""
    property int operationTimeout: 45000
    property var target: null
    property var passwordNetwork: null
    property string operation: ""
    property string error: ""
    property string message: ""
    property var ownedScanner: null
    readonly property bool busy: operation !== ""

    // The quick panel and the Settings window can both show this section.
    // Scanning stops when the last one closes, not when the first one does.
    property var viewers: []
    function hold(viewer, on) {
        viewers = viewers.filter(v => v !== viewer).concat(on ? [viewer] : []);
        active = viewers.length > 0;
    }

    // Active links with address, gateway, DNS and speed; see network-tools.py.
    property var details: []
    // NMConnectivityState: 1 none, 2 portal, 3 limited, 4 full.
    property int connectivity: 0
    // Settled for a few seconds, so a link coming up never flashes a warning.
    property bool offline: false
    readonly property bool unreachable: connectivity >= 1 && connectivity <= 3
    readonly property string offlineReason: connectivity === 2 ? "A rede pede login no navegador"
        : "Sem internet"
    onUnreachableChanged: {
        if (unreachable) offlineSettle.restart();
        else { offlineSettle.stop(); offline = false; }
    }
    Timer { id: offlineSettle; interval: 3000; onTriggered: root.offline = root.unreachable }
    function refreshDetails() { detailsReader.running = true; }
    readonly property bool joiningHidden: operation === "hidden"
    function joinHidden(ssid, secret) {
        const name = ssid.trim();
        if (!name || !device || busy) return;
        clearResult();
        if (secret && (secret.length < 8 || secret.length > 64)) {
            error = "A senha do Wi-Fi precisa ter de 8 a 64 caracteres."; return;
        }
        passwordNetwork = null; operation = "hidden"; deadline.restart();
        startJoin(name, secret ? "wpa-psk" : "open", secret, true);
    }

    // Quickshell can start a connection but cannot send a password or report
    // why it failed, so joining goes through NetworkManager's own D-Bus API.
    property var joiner: null
    function startJoin(ssid, keyMgmt, secret, hidden) {
        joiner = joinFactory.createObject(root, {
            ssid: ssid,
            command: [Quickshell.env("HOME") + "/.config/hypr/scripts/network-tools.py",
                "join", device.name, ssid, keyMgmt].concat(hidden ? ["hidden"] : [])
        });
        joiner.running = true;
        // stdin, so the password never shows up in a process list.
        joiner.write(secret + "\n");
    }
    function stopJoin() {
        const process = joiner;
        joiner = null;
        if (process) process.running = false; // SIGTERM: the helper undoes the attempt
    }
    function keyManagement(network) {
        if (network.security === WifiSecurityType.Open) return "open";
        if (network.security === WifiSecurityType.Owe) return "owe";
        return network.security === WifiSecurityType.Sae ? "sae" : "wpa-psk";
    }
    readonly property bool enabled: backend.wifiEnabled
    readonly property bool hardwareEnabled: backend.wifiHardwareEnabled
    readonly property int wiredType: DeviceType.Wired ?? DeviceType.Ethernet ?? -1
    property string _wiredInterface: ""
    readonly property string wiredInterface: backend.devices.values.find(d => d.type === wiredType && d.connected)?.name
        ?? _wiredInterface
    readonly property var devices: backend.devices.values.filter(d => d.type === DeviceType.Wifi)
    readonly property var device: devices.find(d => d.name === selectedDeviceName)
        ?? devices.find(d => d.connected) ?? devices[0] ?? null
    readonly property var networks: !device ? [] : device.networks.values
        .filter(n => n && n.name && n.name.length > 0).slice().sort((a, b) =>
            Number(b.connected) - Number(a.connected) || Number(b.known) - Number(a.known)
            || b.signalStrength - a.signalStrength || a.name.localeCompare(b.name))
    readonly property bool scanning: ownedScanner !== null
    readonly property string connectivityMessage: {
        const wired = wiredInterface !== "";
        if (!wired && (!enabled || !device?.connected)) return "";
        switch (connectivity) {
        case 2: return "Esta rede exige entrar em um portal no navegador.";
        case 3: return "Conectado à rede, mas o acesso à internet está limitado.";
        case 1: return wired ? "O cabo está conectado, mas sem acesso à internet." : "Conectado ao Wi-Fi, sem acesso à internet.";
        default: return "";
        }
    }

    function supportsPassword(network) {
        return [WifiSecurityType.WpaPsk, WifiSecurityType.Wpa2Psk, WifiSecurityType.Sae].includes(network.security);
    }
    function contains(network) { return networks.includes(network); }
    function syncScanner() {
        const wanted = active && enabled && hardwareEnabled && device;
        if (ownedScanner && (!wanted || ownedScanner !== device)) {
            ownedScanner.scannerEnabled = false;
            ownedScanner = null;
        }
        if (wanted && !device.scannerEnabled) {
            device.scannerEnabled = true;
            ownedScanner = device;
        }
    }
    function clearResult() { error = ""; message = ""; }
    function finish(text) {
        deadline.stop(); operation = ""; target = null; message = text; detailsDelay.restart();
    }
    function fail(text) {
        stopJoin(); deadline.stop(); operation = ""; target = null; error = text;
    }
    function cancelPassword() { passwordNetwork = null; }
    function cancel() {
        deadline.stop(); operation = ""; target = null; cancelPassword(); stopJoin();
        message = "Operação cancelada.";
    }
    function selectDevice(name) {
        if (busy) cancel();
        cancelPassword(); selectedDeviceName = name; clearResult();
    }
    function setEnabled(value) {
        clearResult();
        if (value && !hardwareEnabled) { error = "O Wi-Fi está bloqueado pelo hardware ou modo avião."; return; }
        if (!value) { if (busy) cancel(); cancelPassword(); }
        backend.wifiEnabled = value;
    }
    function begin(network, action) {
        if (busy || !enabled || !hardwareEnabled || !contains(network)) return false;
        clearResult(); passwordNetwork = null; target = network; operation = action;
        deadline.restart(); return true;
    }
    function connectNetwork(network) {
        if (!network || network.connected) return;
        if (!network.known && !supportsPassword(network)
                && network.security !== WifiSecurityType.Open && network.security !== WifiSecurityType.Owe) {
            error = "Esta rede exige configuração avançada. Use Conexões avançadas."; return;
        }
        // A new protected network can only fail without its password: ask first.
        if (!network.known && supportsPassword(network)) {
            if (busy || !enabled || !hardwareEnabled || !contains(network)) return;
            clearResult(); passwordNetwork = network; return;
        }
        if (!begin(network, "connect")) return;
        startJoin(network.name, keyManagement(network), "", false);
    }
    function submitPassword(secret) {
        const network = passwordNetwork;
        if (!active || !secret || !contains(network) || !supportsPassword(network)) {
            error = "Selecione a rede novamente e informe a senha."; return;
        }
        if (!begin(network, "connect")) return;
        // The secret is never kept in service state.
        startJoin(network.name, keyManagement(network), secret, false);
    }
    function disconnectNetwork(network) {
        if (!begin(network, "disconnect")) return;
        try {
            network.disconnect();
            if (!network.connected && !network.stateChanging) finish("Wi-Fi desconectado.");
        } catch (_) { fail("Não foi possível desconectar esta rede."); }
    }
    function forgetNetwork(network) {
        if (!network?.known || !begin(network, "forget")) return;
        try { network.forget(); if (!network.known) finish("Rede removida."); }
        catch (_) { fail("Não foi possível remover a rede salva."); }
    }
    function finishJoin(ssid, result) {
        joiner = null;
        if (operation !== "connect" && operation !== "hidden") return;
        const network = target;
        if (result === "connected") finish("Conectado a " + ssid + ".");
        else if (result === "auth" && network && supportsPassword(network)) {
            deadline.stop(); operation = ""; target = null;
            if (active && contains(network)) {
                passwordNetwork = network;
                error = "A senha não foi aceita. Confira e tente de novo.";
            } else error = "Reabra o Wi-Fi para informar a senha.";
        } else if (result === "auth" || result === "invalid-password") fail("A senha de " + ssid + " não foi aceita.");
        else if (result === "not-found") fail("A rede " + ssid + " não foi encontrada. Aproxime-se ou confira o nome.");
        else if (result === "no-address") fail("O roteador de " + ssid + " não entregou um endereço. Reinicie-o e tente de novo.");
        else if (result === "timeout") fail("A rede " + ssid + " não respondeu.");
        else fail("Não foi possível conectar a " + ssid + ".");
    }
    function openAdvanced() {
        if (editor.running) return;
        clearResult(); editor.running = true;
    }

    onTargetChanged: {
        if (busy && !target && operation !== "hidden") {
            if (operation === "forget") finish("Rede removida.");
            else fail("A rede não está mais disponível.");
        }
    }
    onActiveChanged: {
        syncScanner();
        if (active) { wiredStatus.running = true; refreshDetails(); }
        else { cancelPassword(); if (!busy) clearResult(); }
    }
    onEnabledChanged: {
        syncScanner();
        if (!enabled) { if (busy) cancel(); cancelPassword(); }
    }
    onHardwareEnabledChanged: {
        syncScanner();
        if (!hardwareEnabled) { if (busy) cancel(); cancelPassword(); }
    }
    onDeviceChanged: {
        syncScanner();
        if (target && target.device !== device) fail("O adaptador mudou ou foi desconectado.");
        if (passwordNetwork && passwordNetwork.device !== device) cancelPassword();
    }
    onNetworksChanged: {
        if (target && !contains(target)) {
            if (operation === "forget") finish("Rede removida.");
            else fail("A rede não está mais disponível.");
        }
        if (passwordNetwork && !contains(passwordNetwork)) cancelPassword();
    }
    Connections {
        target: root.target
        ignoreUnknownSignals: true
        function onConnectedChanged() {
            if (!root.target) return;
            if (root.operation === "disconnect" && !root.target.connected) root.finish("Wi-Fi desconectado.");
        }
        function onKnownChanged() {
            if (root.operation === "forget" && root.target && !root.target.known) root.finish("Rede removida.");
        }
    }
    // Quickshell has no signal for a cable going in or out; nmcli prints a line.
    Process {
        objectName: "linkMonitor"
        running: true
        command: ["nmcli", "monitor"]
        stdout: SplitParser { onRead: linkSettle.restart() }
    }
    Timer {
        id: linkSettle
        interval: 300
        onTriggered: { wiredStatus.running = true; detailsDelay.restart(); }
    }
    Process {
        id: wiredStatus
        objectName: "wiredStatus"
        running: true
        command: ["nmcli", "--terse", "--escape", "no", "--fields", "TYPE,DEVICE,STATE", "device", "status"]
        environment: ({ LC_ALL: "C" })
        stdout: StdioCollector {
            onStreamFinished: {
                // Older Quickshell builds expose Wi-Fi devices only.
                const rows = text.split("\n").map(line => line.split(":"));
                root._wiredInterface = rows.find(row => row[0] === "ethernet" && row[2] === "connected")?.[1] ?? "";
            }
        }
    }
    // Addresses arrive a moment after the link itself.
    Timer { id: detailsDelay; interval: 1200; onTriggered: root.refreshDetails() }
    Process {
        id: detailsReader
        running: true
        command: [Quickshell.env("HOME") + "/.config/hypr/scripts/network-tools.py", "details"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const reply = JSON.parse(text);
                    root.details = reply.links;
                    root.connectivity = reply.connectivity;
                } catch (_) { root.details = []; root.connectivity = 0; }
            }
        }
    }
    function checkConnectivity() { connectivityCheck.running = true; }
    Process {
        id: connectivityCheck
        command: ["nmcli", "networking", "connectivity", "check"]
        onExited: root.refreshDetails()
    }
    Component {
        id: joinFactory
        Process {
            id: join
            objectName: "wifiJoin"
            property string ssid: ""
            stdinEnabled: true
            stdout: StdioCollector { id: reply }
            onExited: {
                if (root.joiner === join) root.finishJoin(ssid, reply.text.trim());
                join.destroy();
            }
        }
    }
    Timer {
        id: deadline
        interval: root.operationTimeout
        repeat: false
        onTriggered: root.fail("A operação demorou demais. Tente novamente.")
    }
    Process {
        id: editor
        command: ["sh", "-c", "command -v nm-connection-editor >/dev/null 2>&1 || exit 127; exec nm-connection-editor"]
        onExited: (code, status) => {
            if (code !== 0 || status !== 0) root.error = code === 127 && status === 0
                ? "Instale nm-connection-editor para configurar redes ocultas e corporativas."
                : "Não foi possível abrir o editor de conexões.";
        }
    }
}
