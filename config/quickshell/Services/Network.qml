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
        if (!enabled || !device?.connected) return "";
        switch (backend.connectivity) {
        case NetworkConnectivity.Portal: return "Esta rede exige entrar em um portal no navegador.";
        case NetworkConnectivity.Limited: return "Conectado à rede, mas o acesso à internet está limitado.";
        case NetworkConnectivity.None: return "Conectado ao Wi-Fi, sem acesso à internet.";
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
        deadline.stop(); operation = ""; target = null; message = text;
    }
    function fail(text) {
        deadline.stop(); operation = ""; target = null; error = text;
    }
    function cancelPassword() { passwordNetwork = null; }
    function cancel() {
        const network = target, connecting = operation === "connect";
        deadline.stop(); operation = ""; target = null; cancelPassword();
        if (network && connecting && !network.connected) {
            try { network.disconnect(); } catch (_) {}
        }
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
        if (!begin(network, "connect")) return;
        try { network.connect(); } catch (_) { fail("Não foi possível iniciar a conexão."); }
    }
    function submitPassword(secret) {
        const network = passwordNetwork;
        if (!active || !secret || !contains(network) || !supportsPassword(network)) {
            error = "Selecione a rede novamente e informe a senha."; return;
        }
        if (!begin(network, "connect")) return;
        // Never retain the secret in service state or send it to a subprocess.
        try { network.connectWithPsk(secret); } catch (_) { fail("Não foi possível enviar a senha ao NetworkManager."); }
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
    function handleFailure(reason) {
        if (operation !== "connect" || !target) return;
        const network = target;
        if (reason === ConnectionFailReason.NoSecrets && supportsPassword(network)) {
            deadline.stop(); operation = ""; target = null;
            if (active && contains(network)) {
                passwordNetwork = network;
                error = "A senha é necessária ou não foi aceita. Tente novamente.";
            } else error = "Reabra o Wi-Fi para informar a senha.";
        } else if (reason === ConnectionFailReason.WifiAuthTimeout) {
            fail("A autenticação demorou demais. Verifique a senha e tente novamente.");
        } else if (reason === ConnectionFailReason.WifiNetworkLost) {
            fail("A rede saiu de alcance. Aproxime-se e tente novamente.");
        } else if (reason === ConnectionFailReason.NoSecrets) {
            fail("Esta rede exige credenciais. Use Conexões avançadas.");
        } else fail("Não foi possível conectar. Verifique a rede e tente novamente.");
    }
    function openAdvanced() {
        if (editor.running) return;
        clearResult(); editor.running = true;
    }

    onTargetChanged: {
        if (busy && !target) {
            if (operation === "forget") finish("Rede removida.");
            else fail("A rede não está mais disponível.");
        }
    }
    onActiveChanged: {
        syncScanner();
        if (active) wiredStatus.running = true;
        else cancelPassword();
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
        function onConnectionFailed(reason) { root.handleFailure(reason); }
        function onConnectedChanged() {
            if (!root.target) return;
            if (root.operation === "connect" && root.target.connected) root.finish("Conectado a " + root.target.name + ".");
            else if (root.operation === "disconnect" && !root.target.connected) root.finish("Wi-Fi desconectado.");
        }
        function onKnownChanged() {
            if (root.operation === "forget" && root.target && !root.target.known) root.finish("Rede removida.");
        }
    }
    Connections {
        target: root.backend
        function onConnectivityChanged() { wiredStatus.running = true; }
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
    Timer {
        id: deadline
        interval: root.operationTimeout
        repeat: false
        onTriggered: {
            const network = root.target, connecting = root.operation === "connect";
            root.fail("A operação demorou demais. Tente novamente.");
            if (connecting && network && !network.connected) {
                try { network.disconnect(); } catch (_) {}
            }
        }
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
