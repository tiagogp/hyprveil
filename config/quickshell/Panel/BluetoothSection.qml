import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Bluetooth
import ".."
import "../Services"

Section {
    id: root
    glyph: "\u{f00af}"
    title: "Bluetooth"
    property bool active: false
    property var detailsDevice: null
    property var forgetTarget: null
    readonly property var bt: BluetoothService
    readonly property bool powered: bt.adapter?.enabled ?? false
    readonly property var known: powered ? bt.devices.filter(d => d.paired || d.connected) : []
    // Unnamed devices are mostly beacons; they go last instead of drowning the
    // headset someone just put in pairing mode.
    readonly property var nearby: !powered ? [] : bt.devices.filter(d => !d.paired && !d.connected)
        // Array.sort is not stable in QML, so ties need the name again.
        .sort((a, b) => Number(unnamed(a)) - Number(unnamed(b)) || bt.label(a).localeCompare(bt.label(b)))

    function unnamed(device) {
        return !device?.name || /^([0-9A-F]{2}[-:]){5}[0-9A-F]{2}$/i.test(device.name);
    }
    function deviceGlyph(device) {
        const icon = device?.icon ?? "";
        if (/head|audio-card|speaker/.test(icon)) return /card|speaker/.test(icon) ? "\u{f04c3}" : "\u{f02cb}";
        if (/keyboard/.test(icon)) return "\u{f030c}";
        if (/mouse|tablet/.test(icon)) return "\u{f037d}";
        if (/gaming|joystick/.test(icon)) return "\u{f0297}";
        if (/phone/.test(icon)) return "\u{f011c}";
        if (/computer/.test(icon)) return "\u{f0322}";
        if (/watch/.test(icon)) return "\u{f0589}";
        if (/printer/.test(icon)) return "\u{f042a}";
        return "\u{f00af}";
    }
    function autoScan() {
        if (active && powered && !bt.scanOwner && !bt.busy && !bt.adapter.discovering) bt.scan();
    }

    onActiveChanged: {
        bt.hold(root, active);
        if (active) autoScan();
        else { detailsDevice = null; forgetTarget = null; }
    }
    onPoweredChanged: Qt.callLater(root.autoScan)
    Component.onCompleted: if (active) { bt.hold(root, true); autoScan(); }
    Component.onDestruction: bt.hold(root, false)

    component Note: Text {
        renderType: Text.CurveRendering
        Layout.fillWidth: true
        wrapMode: Text.Wrap
        textFormat: Text.PlainText
        font.family: Tokens.fontUi
        font.pixelSize: Tokens.textXs
        color: Tokens.muted
    }

    component DeviceRow: Rectangle {
        id: row
        required property var modelData
        readonly property bool pending: root.bt.pendingDevice === modelData && root.bt.busy
        readonly property bool transitional: modelData?.state === BluetoothDeviceState.Connecting
            || modelData?.state === BluetoothDeviceState.Disconnecting || (modelData?.pairing ?? false)
        readonly property bool expanded: root.detailsDevice === modelData
        readonly property bool linked: modelData?.connected ?? false
        readonly property bool paired: modelData?.paired ?? false
        readonly property string name: root.bt.label(modelData)

        function toggleDetails() {
            root.forgetTarget = null;
            root.detailsDevice = expanded ? null : modelData;
        }
        function act() {
            if (pending) root.bt.cancelConnection();
            else if (linked) root.bt.begin(modelData, "disconnect");
            else if (paired) root.bt.begin(modelData, "connect");
            else root.bt.pair(modelData);
        }

        Layout.fillWidth: true
        implicitHeight: content.implicitHeight + Tokens.spacing2 * 2
        radius: Tokens.radiusMd
        antialiasing: true
        color: linked ? Qt.alpha(Accent.accent, 0.17)
            : hover.hovered || expanded ? Tokens.control : Tokens.card
        Behavior on color { ColorAnimation { duration: Motion.duration(Tokens.dur1) } }
        HoverHandler { id: hover }

        ColumnLayout {
            id: content
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: Tokens.spacing2 }
            spacing: Tokens.spacing2

            RowLayout {
                Layout.fillWidth: true
                spacing: Tokens.spacing2

                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 40
                    radius: Tokens.radiusSm
                    color: "transparent"
                    activeFocusOnTab: true
                    border.width: activeFocus ? 2 : 0
                    border.color: Tokens.text
                    Accessible.role: Accessible.Button
                    Accessible.name: "Opções de " + row.name
                    Accessible.onPressAction: row.toggleDetails()
                    Keys.onReturnPressed: row.toggleDetails()
                    Keys.onSpacePressed: row.toggleDetails()
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: row.toggleDetails()
                    }
                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: Tokens.spacing1
                        spacing: Tokens.spacing3
                        Glyph {
                            Layout.preferredWidth: Tokens.spacing5
                            text: root.deviceGlyph(row.modelData)
                            size: Tokens.iconMd
                            color: row.linked ? Accent.accentOnChrome : Tokens.muted
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0
                            Text {
                                renderType: Text.CurveRendering
                                Layout.fillWidth: true
                                text: row.name
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                                font.family: Tokens.fontUi
                                font.pixelSize: Tokens.textSm
                                font.weight: Tokens.weightSemibold
                                color: Tokens.text
                            }
                            Text {
                                renderType: Text.CurveRendering
                                Layout.fillWidth: true
                                text: {
                                    const device = row.modelData;
                                    if (!device) return "";
                                    if (device.blocked) return "Bloqueado";
                                    if (row.pending && root.bt.pendingAction === "pair") return "Emparelhando…";
                                    if (device.state === BluetoothDeviceState.Connecting
                                        || (row.pending && root.bt.pendingAction === "connect")) return "Conectando…";
                                    if (device.state === BluetoothDeviceState.Disconnecting) return "Desconectando…";
                                    const battery = device.batteryAvailable ? " · " + Math.round(device.battery * 100) + "%" : "";
                                    return (row.linked ? "Conectado" : row.paired ? "Emparelhado" : "Disponível") + battery;
                                }
                                elide: Text.ElideRight
                                font.family: Tokens.fontUi
                                font.pixelSize: Tokens.textXs
                                color: Tokens.muted
                            }
                        }
                    }
                }

                Button {
                    quiet: row.linked
                    text: row.pending ? "Cancelar" : row.linked ? "Desconectar" : row.paired ? "Conectar" : "Emparelhar"
                    accessibleName: text + " " + row.name
                    enabled: !(row.modelData?.blocked ?? false) && (row.pending
                        ? root.bt.pendingAction === "connect" || root.bt.pendingAction === "pair"
                        : !root.bt.busy && !row.transitional)
                    onClicked: row.act()
                }
            }

            // What BlueZ is asking, on the device it is asking about.
            ColumnLayout {
                Layout.fillWidth: true
                Layout.leftMargin: Tokens.spacing1
                visible: row.pending && root.bt.prompt !== ""
                spacing: Tokens.spacing2
                readonly property bool typing: root.bt.prompt === "pin" || root.bt.prompt === "passkey"
                Note {
                    text: root.bt.prompt === "confirm" ? "O mesmo código aparece no dispositivo?"
                        : root.bt.prompt === "display" ? "Digite este código no dispositivo e aperte Enter:"
                        : root.bt.prompt === "authorize" ? "Permitir que este dispositivo se conecte?"
                        : root.bt.promptRetry ? "Código inválido. Digite novamente:"
                        : "Digite o código mostrado no dispositivo ou no manual (muitas vezes 0000):"
                }
                Text {
                    renderType: Text.CurveRendering
                    objectName: "pairingCode"
                    visible: root.bt.promptCode !== "" && !parent.typing
                    text: root.bt.promptCode.replace(/^(\d{3})(\d{3})$/, "$1 $2")
                    font.family: Tokens.fontMono
                    font.pixelSize: Tokens.textXl
                    font.weight: Tokens.weightSemibold
                    color: Tokens.text
                }
                TextBox {
                    id: codeField
                    Layout.fillWidth: true
                    visible: parent.typing
                    accessibleName: "Código de emparelhamento"
                    maximumLength: root.bt.prompt === "passkey" ? 6 : 16
                    onVisibleChanged: if (visible) { text = ""; focusInput(); }
                    onAccepted: if (text !== "") root.bt.answerPrompt(true, text)
                }
                RowLayout {
                    visible: root.bt.prompt !== "display"
                    Item { Layout.fillWidth: true }
                    Button { quiet: true; text: "Recusar"; onClicked: root.bt.answerPrompt(false) }
                    Button {
                        primary: true
                        text: root.bt.prompt === "confirm" ? "É o mesmo" : root.bt.prompt === "authorize" ? "Permitir" : "Enviar"
                        enabled: !codeField.visible || codeField.text !== ""
                        onClicked: root.bt.answerPrompt(true, codeField.visible ? codeField.text : "")
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.leftMargin: Tokens.spacing1
                visible: row.expanded
                spacing: Tokens.spacing2
                Note { text: "Endereço " + (row.modelData?.address || "indisponível") }
                RowLayout {
                    Layout.fillWidth: true
                    visible: row.paired
                    Text {
                        renderType: Text.CurveRendering
                        Layout.fillWidth: true
                        text: "Reconectar automaticamente"
                        elide: Text.ElideRight
                        font.family: Tokens.fontUi
                        font.pixelSize: Tokens.textXs
                        color: Tokens.text
                    }
                    Toggle {
                        accessibleName: "Reconectar " + row.name + " automaticamente"
                        checked: row.modelData?.trusted ?? false
                        onToggled: value => row.modelData.trusted = value
                    }
                }
                Button {
                    Layout.alignment: Qt.AlignRight
                    visible: row.paired && root.forgetTarget !== row.modelData
                    quiet: true
                    text: "Esquecer dispositivo"
                    enabled: !root.bt.busy && !row.transitional
                    onClicked: root.forgetTarget = row.modelData
                }
                Note {
                    visible: root.forgetTarget === row.modelData
                    text: "Para usar de novo será preciso emparelhar outra vez."
                }
                RowLayout {
                    visible: root.forgetTarget === row.modelData
                    Item { Layout.fillWidth: true }
                    Button { quiet: true; text: "Cancelar"; onClicked: root.forgetTarget = null }
                    Button {
                        text: "Esquecer"
                        enabled: !root.bt.busy
                        onClicked: { root.forgetTarget = null; root.bt.begin(row.modelData, "forget"); }
                    }
                }
            }
        }
    }

    ToggleRow {
        visible: root.bt.adapter !== null
        label: "Bluetooth"
        status: !checked ? "Desligado" : root.bt.adapter?.name || root.bt.adapter?.adapterId || "Ligado"
        glyph: "\u{f00af}"
        interactive: !root.bt.busy
        checked: root.powered
        onToggled: value => root.bt.setEnabled(value)
    }
    // A vertical choice list also fits machines with several USB adapters.
    Repeater {
        model: root.bt.adapters.length > 1 ? root.bt.adapters : []
        Button {
            required property var modelData
            Layout.fillWidth: true
            text: (modelData.name || "Bluetooth").slice(0, 12) + " · " + modelData.adapterId
            accessibleName: (modelData.name || "Bluetooth") + " · " + modelData.adapterId
            primary: modelData === root.bt.adapter
            enabled: !root.bt.busy
            onClicked: {
                root.detailsDevice = null;
                root.forgetTarget = null;
                root.bt.selectedAdapterId = modelData.adapterId;
            }
        }
    }
    Note {
        visible: text !== ""
        text: root.bt.error || root.bt.notice
        color: root.bt.error ? Tokens.warning : Tokens.muted
    }
    EmptyState {
        visible: !root.bt.adapter
        glyph: "\u{f00b2}"
        text: "Nenhum adaptador Bluetooth neste computador. Um adaptador USB aparece aqui assim que for conectado."
    }

    SectionLabel { visible: root.known.length > 0; text: "Meus dispositivos" }
    Repeater {
        model: ScriptModel { values: root.known }
        DeviceRow {}
    }

    RowLayout {
        Layout.fillWidth: true
        visible: root.powered
        SectionLabel { text: "Disponíveis por perto" }
        Button {
            quiet: true
            glyph: "\u{f0450}"
            text: root.bt.scanOwner ? "Parar" : root.bt.adapter?.discovering ? "Procurando…" : "Procurar"
            accessibleName: root.bt.scanOwner ? "Parar busca" : "Procurar dispositivos"
            enabled: !root.bt.busy && (!!root.bt.scanOwner || !root.bt.adapter?.discovering)
            onClicked: root.bt.scan()
        }
    }
    BusyBar { running: root.powered && (root.bt.adapter?.discovering ?? false) }
    Repeater {
        model: ScriptModel { values: root.nearby }
        DeviceRow {}
    }
    Note {
        visible: root.powered && root.nearby.length === 0
        text: root.bt.adapter?.discovering ? "Coloque o dispositivo em modo de emparelhamento para ele aparecer aqui."
            : "Nenhum dispositivo novo encontrado."
    }
    Button {
        Layout.alignment: Qt.AlignRight
        visible: root.powered
        quiet: true
        text: "Opções avançadas (Blueman)"
        enabled: !root.bt.managerRunning && !root.bt.busy
        onClicked: root.bt.openManager()
    }
}
