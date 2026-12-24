pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Bluetooth

// BlueZ owns device state. No polling or idle process: the pairing agent only
// runs while a pairing started here is in progress (see bluetooth-pair.py).
Item {
    id: root
    property var adaptersModel: Bluetooth.adapters
    property var preferredAdapter: Bluetooth.defaultAdapter
    property bool active: false
    property string selectedAdapterId: ""
    property string error: ""
    property string notice: ""
    property var scanOwner: null
    property var pendingDevice: null
    property string pendingAction: ""
    property string pendingPath: ""
    readonly property var adapters: adaptersModel?.values ?? []
    readonly property var adapter: {
        const selected = adapters.find(a => a.adapterId === selectedAdapterId);
        return selected ?? (adapters.indexOf(preferredAdapter) >= 0 ? preferredAdapter : adapters[0]) ?? null;
    }
    readonly property var devices: {
        const values = adapter?.devices?.values ?? [];
        return values.slice().sort((a, b) => Number(b.connected) - Number(a.connected)
            || Number(b.paired) - Number(a.paired) || label(a).localeCompare(label(b)));
    }
    readonly property bool busy: pendingAction.length > 0
    readonly property bool managerRunning: manager.running
    // What BlueZ is asking during a pairing: "" | confirm | display | pin |
    // passkey | authorize, and the code to compare or type on the device.
    property string prompt: ""
    property string promptCode: ""
    property bool promptRetry: false

    // The quick panel and the Settings window can both show this section.
    // Scanning stops when the last one closes, not when the first one does.
    property var viewers: []
    function hold(viewer, on) {
        viewers = viewers.filter(v => v !== viewer).concat(on ? [viewer] : []);
        active = viewers.length > 0;
    }

    function label(device) { return device?.name || device?.deviceName || device?.address || "Dispositivo sem nome"; }
    function available(device) { return device && devices.indexOf(device) >= 0 && adapter?.enabled; }
    function clearMessages() { error = ""; notice = ""; }
    function stopScan() {
        scanLimit.stop();
        scanStart.stop();
        const owned = scanOwner;
        scanOwner = null;
        // Never release another client's discovery session.
        if (owned && adapters.indexOf(owned) >= 0) owned.discovering = false;
    }
    function scan() {
        clearMessages();
        if (!active || !adapter?.enabled) return;
        if (scanOwner) { stopScan(); return; }
        if (adapter.discovering) {
            notice = "Outro aplicativo já está procurando dispositivos.";
            return;
        }
        scanOwner = adapter;
        adapter.discovering = true;
        scanStart.restart();
        scanLimit.restart();
    }
    function setEnabled(value) {
        clearMessages();
        if (!adapter || busy) return;
        if (!value) stopScan();
        powerLimit.requested = value;
        adapter.enabled = value;
        powerLimit.restart();
    }
    function begin(device, action) {
        clearMessages();
        if (busy || !available(device)) return;
        if (device.blocked) { error = "Dispositivo bloqueado. Desbloqueie nas opções avançadas do Blueman."; return; }
        if (!device.paired && action === "connect") {
            error = "Emparelhe este dispositivo antes de conectar.";
            return;
        }
        pendingDevice = device;
        pendingPath = device.dbusPath;
        pendingAction = action;
        operationLimit.restart();
        if (action === "connect") device.connect();
        else if (action === "disconnect") device.disconnect();
        else if (action === "forget") device.forget();
    }
    function pair(device) {
        clearMessages();
        if (busy || pairer.running || !available(device)) return;
        if (device.blocked) { error = "Dispositivo bloqueado."; return; }
        if (device.paired) { begin(device, "connect"); return; }
        // Inquiry and pairing compete for the same radio.
        stopScan();
        pendingDevice = device;
        pendingPath = device.dbusPath;
        pendingAction = "pair";
        operationLimit.restart();
        pairer.settled = false;
        pairer.command = [Quickshell.env("HOME") + "/.config/hypr/scripts/bluetooth-pair.py", device.dbusPath];
        pairer.running = true;
    }
    function answerPrompt(accepted, code) {
        if (!pairer.running || !prompt) return;
        const text = !accepted ? "no" : code ? "code " + code : "yes";
        clearPrompt();
        pairer.write(text + "\n");
    }
    function clearPrompt() { prompt = ""; promptCode = ""; promptRetry = false; }
    function handlePairing(line) {
        let reply;
        try { reply = JSON.parse(line); } catch (_) { return; }
        if (pendingAction !== "pair") return;
        if (reply.event === "paired") {
            pairer.settled = true;
            finish(reply.connected ? "Emparelhado e conectado." : "Emparelhado. Conecte quando quiser usar.");
        } else if (reply.event === "error") {
            pairer.settled = true;
            finish("");
            error = ({
                AuthenticationFailed: "O código não confere ou foi recusado. Tente novamente.",
                AuthenticationRejected: "O dispositivo recusou o emparelhamento.",
                AuthenticationCanceled: "Emparelhamento cancelado.",
                AuthenticationTimeout: "O dispositivo demorou para responder. Coloque-o em modo de emparelhamento.",
                ConnectionAttemptFailed: "Não foi possível alcançar o dispositivo. Aproxime-o e tente novamente.",
                UnknownObject: "O dispositivo saiu de alcance. Procure novamente.",
                DoesNotExist: "O dispositivo saiu de alcance. Procure novamente."
            })[reply.reason] ?? "Não foi possível emparelhar. Verifique se o dispositivo está em modo de emparelhamento.";
        } else {
            prompt = reply.event;
            if (reply.code) promptCode = reply.code;
            promptRetry = reply.retry ?? false;
        }
    }
    function cancelConnection() {
        if (pendingAction === "pair") {
            pairer.settled = true;
            finish("Emparelhamento cancelado.");
            // Closing stdin makes the helper cancel with BlueZ before it exits.
            pairer.stdinEnabled = false;
            return;
        }
        if (pendingAction !== "connect" || !pendingDevice) return;
        const device = pendingDevice;
        finish("");
        begin(device, "disconnect");
    }
    function finish(message) {
        operationLimit.stop();
        clearPrompt();
        pendingAction = "";
        pendingDevice = null;
        pendingPath = "";
        notice = message;
    }
    function checkPending() {
        if (!busy) return;
        const present = devices.some(d => d.dbusPath === pendingPath);
        if (!present) {
            if (pendingAction === "forget") finish("Dispositivo removido.");
            else { stopPairing(); finish(""); error = "O dispositivo ou adaptador ficou indisponível."; }
            return;
        }
        if (pendingAction === "forget" && !pendingDevice?.paired) finish("Emparelhamento removido.");
        else if (pendingAction === "connect" && pendingDevice?.connected) finish("Conectado.");
        else if (pendingAction === "disconnect" && !pendingDevice?.connected
                 && pendingDevice?.state === BluetoothDeviceState.Disconnected) finish("Desconectado.");
    }
    function stopPairing() {
        if (!pairer.running) return;
        pairer.settled = true;
        pairer.stdinEnabled = false;
    }
    function openManager() {
        clearMessages();
        if (manager.running) { notice = "O Blueman já está aberto."; return; }
        stopScan();
        // Modern Blueman has no --device/--adapter manager flags or assistant.
        // It D-Bus-activates its mature PIN agent and releases it on exit when
        // it started that agent. User selects the target in its own window.
        notice = "No Blueman, escolha o adaptador e o dispositivo para emparelhar. Confirme o PIN na janela ou notificação de autenticação.";
        manager.running = true;
    }
    onPendingDeviceChanged: {
        if (busy && !pendingDevice) {
            if (pendingAction === "forget") finish("Dispositivo removido.");
            else { finish(""); error = "O dispositivo Bluetooth ficou indisponível."; }
        }
    }
    onActiveChanged: if (!active) stopScan()
    onAdapterChanged: { stopScan(); powerLimit.stop(); checkPending(); }
    onDevicesChanged: checkPending()
    onAdaptersChanged: {
        if (scanOwner && adapters.indexOf(scanOwner) < 0) stopScan();
        checkPending();
    }
    Connections {
        target: root.pendingDevice
        ignoreUnknownSignals: true
        function onPairedChanged() { root.checkPending(); }
        function onConnectedChanged() { root.checkPending(); }
        function onStateChanged() { root.checkPending(); }
    }
    Connections {
        target: root.adapter
        ignoreUnknownSignals: true
        function onEnabledChanged() {
            if (!root.adapter.enabled) {
                root.stopScan();
                if (root.busy) {
                    root.stopPairing();
                    root.finish("");
                    root.error = "O adaptador Bluetooth foi desligado durante a operação.";
                }
            }
        }
    }
    Timer {
        id: scanStart
        interval: 3000
        onTriggered: {
            if (root.scanOwner && !root.scanOwner.discovering) {
                root.stopScan();
                root.error = "Não foi possível iniciar a busca. Verifique o adaptador ou tente pelo Blueman.";
            }
        }
    }
    Timer {
        id: scanLimit
        interval: 20000
        onTriggered: {
            const wasScanning = root.scanOwner?.discovering ?? false;
            root.stopScan();
            if (wasScanning) root.notice = "Busca concluída. Procure novamente para atualizar.";
            else root.error = "A busca Bluetooth foi interrompida. Verifique o adaptador e tente novamente.";
        }
    }
    Timer {
        id: powerLimit
        interval: 6000
        property bool requested: false
        onTriggered: {
            if (root.adapter && root.adapter.enabled !== requested)
                root.error = requested ? "Não foi possível ligar o Bluetooth. Verifique bloqueio por tecla física ou rfkill."
                    : "Não foi possível desligar o Bluetooth. Verifique o adaptador e tente novamente.";
        }
    }
    Timer {
        id: operationLimit
        // Reading a code and typing it on a keyboard takes a person a while.
        interval: root.pendingAction === "pair" ? 95000 : 25000
        onTriggered: {
            const device = root.pendingDevice;
            const connecting = root.pendingAction === "connect";
            root.stopPairing();
            root.finish("");
            if (connecting && device && !device.connected) device.disconnect();
            root.error = "O Bluetooth não confirmou a operação. Verifique o dispositivo e tente novamente ou abra o Blueman.";
        }
    }
    Process {
        id: pairer
        property bool settled: false
        stdinEnabled: true
        stdout: SplitParser { onRead: line => root.handlePairing(line) }
        onExited: (exitCode, exitStatus) => {
            stdinEnabled = true;
            if (settled || root.pendingAction !== "pair") return;
            root.finish("");
            root.error = "O emparelhamento foi interrompido. Verifique o serviço Bluetooth e o pacote python3-gobject.";
        }
    }
    Process {
        id: manager
        command: [Quickshell.env("HOME") + "/.config/hypr/scripts/bluetooth-tools.sh", "manager"]
        onExited: (exitCode, exitStatus) => {
            if (exitCode !== 0 || exitStatus !== 0)
                root.error = exitCode === 127 ? "Blueman indisponível. Instale o pacote blueman para emparelhar com PIN." : "Não foi possível abrir o Blueman. Verifique o serviço Bluetooth e tente novamente.";
            // Exit 0 says nothing about Paired; state always comes from BlueZ.
        }
    }
}
