import QtQuick
import QtQuick.Layouts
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
    onActiveChanged: {
        bt.active = active;
        if (!active) { detailsDevice = null; forgetTarget = null; }
    }
    Component.onCompleted: bt.active = active
    Component.onDestruction: bt.active = false

    ToggleRow {
        visible: root.bt.adapter !== null
        label: "Bluetooth"
        status: !checked ? "Rádio desligado"
            : root.bt.adapter?.name || root.bt.adapter?.adapterId || "Adaptador disponível"
        glyph: "\u{f00af}"
        interactive: !root.bt.busy
        checked: root.bt.adapter?.enabled ?? false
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
    Text {
        Layout.fillWidth: true
        visible: !!root.bt.error || !!root.bt.notice
        text: root.bt.error || root.bt.notice
        wrapMode: Text.Wrap
        textFormat: Text.PlainText
        font.family: Tokens.fontUi
        font.pixelSize: Tokens.textXs
        color: root.bt.error ? Tokens.error : Tokens.muted
    }
    Text {
        Layout.fillWidth: true
        visible: !root.bt.adapter
        text: "Nenhum adaptador Bluetooth disponível."
        wrapMode: Text.Wrap
        font.family: Tokens.fontUi
        font.pixelSize: Tokens.textXs
        color: Tokens.dim
    }
    RowLayout {
        Layout.fillWidth: true
        visible: root.bt.adapter?.enabled ?? false
        Button {
            Layout.fillWidth: true
            glyph: "\u{f0349}"
            text: root.bt.scanOwner ? "Parar busca" : root.bt.adapter?.discovering ? "Busca em andamento" : "Buscar dispositivos"
            enabled: !root.bt.busy && (!!root.bt.scanOwner || !root.bt.adapter?.discovering)
            onClicked: root.bt.scan()
        }
        Button {
            quiet: true
            text: "Emparelhar…"
            accessibleName: "Emparelhar com autenticação no Blueman"
            enabled: !root.bt.managerRunning && !root.bt.busy
            onClicked: root.bt.openManager()
        }
    }
    Text {
        Layout.fillWidth: true
        visible: (root.bt.adapter?.enabled ?? false) && root.bt.devices.length === 0
        text: root.bt.adapter?.discovering ? "Procurando dispositivos próximos…" : "Nenhum dispositivo. Inicie uma busca ou abra o Blueman."
        wrapMode: Text.Wrap
        font.family: Tokens.fontUi
        font.pixelSize: Tokens.textXs
        color: Tokens.dim
    }
    Text {
        Layout.topMargin: Tokens.spacing2
        visible: (root.bt.adapter?.enabled ?? false) && root.bt.devices.length > 0
        text: "Dispositivos"
        color: Tokens.text
        font.family: Tokens.fontUi
        font.pixelSize: Tokens.textSm
        font.weight: Tokens.weightSemibold
    }
    Repeater {
        model: root.bt.adapter?.enabled ? root.bt.devices : []
        Rectangle {
            id: deviceRow
            required property var modelData
            readonly property bool pending: root.bt.pendingDevice === modelData
            readonly property bool transitional: modelData.state === BluetoothDeviceState.Connecting
                || modelData.state === BluetoothDeviceState.Disconnecting || modelData.pairing
            Layout.fillWidth: true
            implicitHeight: deviceContent.implicitHeight + Tokens.spacing2
            radius: Tokens.radiusSm
            antialiasing: true
            color: modelData.connected ? Accent.accentSoft
                : root.detailsDevice === modelData ? Tokens.surface : "transparent"

            ColumnLayout {
                id: deviceContent
                width: Math.max(0, parent.width - Tokens.spacing3 * 2)
                anchors.centerIn: parent

                spacing: Tokens.spacing1
                RowLayout {
                    Layout.fillWidth: true
                    spacing: Tokens.spacing2
                    Glyph {
                        text: "\u{f00af}"
                        size: Tokens.iconSm
                        color: deviceRow.modelData.connected ? Accent.accent : Tokens.muted
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        Text {
                            Layout.fillWidth: true
                            text: root.bt.label(deviceRow.modelData)
                            textFormat: Text.PlainText
                            font.family: Tokens.fontUi
                            font.pixelSize: Tokens.textSm
                            font.weight: deviceRow.modelData.connected ? Tokens.weightSemibold : Tokens.weightMedium
                            color: Tokens.text
                            elide: Text.ElideRight
                        }
                        Text {
                            Layout.fillWidth: true
                            text: deviceRow.modelData.blocked ? "Bloqueado" : deviceRow.modelData.pairing ? "Emparelhando…"
                                : deviceRow.modelData.state === BluetoothDeviceState.Connecting ? "Conectando…"
                                : deviceRow.modelData.state === BluetoothDeviceState.Disconnecting ? "Desconectando…"
                                : deviceRow.modelData.connected ? "Conectado" : deviceRow.modelData.paired ? "Emparelhado" : "Não emparelhado"
                            font.family: Tokens.fontUi
                            font.pixelSize: Tokens.textXs
                            color: Tokens.muted
                            elide: Text.ElideRight
                        }
                    }
                    Text {
                        visible: deviceRow.modelData.batteryAvailable ?? false
                        text: Math.round((deviceRow.modelData.battery ?? 0) * 100) + "%"
                        font.family: Tokens.fontUi
                        font.pixelSize: Tokens.textXs
                        color: Tokens.dim
                    }
                    Button {
                        glyph: root.detailsDevice === deviceRow.modelData ? "\u{f0143}" : "\u{f0140}"
                        quiet: true
                        accessibleName: "Opções de " + root.bt.label(deviceRow.modelData)
                        onClicked: { root.forgetTarget = null; root.detailsDevice = root.detailsDevice === deviceRow.modelData ? null : deviceRow.modelData; }
                    }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    visible: root.detailsDevice === deviceRow.modelData
                    Text {
                        Layout.fillWidth: true
                        text: deviceRow.modelData.address || "Endereço indisponível"
                        font.family: Tokens.fontUi
                        font.pixelSize: Tokens.textXs
                        color: Tokens.dim
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        Button {
                            Layout.fillWidth: true
                            text: deviceRow.pending && root.bt.pendingAction === "connect" ? "Cancelar conexão"
                                : !deviceRow.modelData.paired ? "Emparelhar no Blueman"
                                : deviceRow.modelData.connected ? "Desconectar" : "Conectar"
                            enabled: !deviceRow.modelData.blocked && (!root.bt.busy || (deviceRow.pending && root.bt.pendingAction === "connect"))
                                && (!deviceRow.transitional || deviceRow.pending)
                            onClicked: {
                                if (deviceRow.pending) root.bt.cancelConnection();
                                else if (!deviceRow.modelData.paired) root.bt.openManager();
                                else root.bt.begin(deviceRow.modelData, deviceRow.modelData.connected ? "disconnect" : "connect");
                            }
                        }
                        Button {
                            visible: deviceRow.modelData.paired
                            text: "Esquecer…"
                            enabled: !root.bt.busy && !deviceRow.transitional
                            onClicked: root.forgetTarget = deviceRow.modelData
                        }
                    }
                    Text {
                        Layout.fillWidth: true
                        visible: root.forgetTarget === deviceRow.modelData
                        text: "Remover o emparelhamento? Será necessário autenticar este dispositivo novamente."
                        wrapMode: Text.Wrap
                        font.family: Tokens.fontUi
                        font.pixelSize: Tokens.textXs
                        color: Tokens.muted
                    }
                    RowLayout {
                        visible: root.forgetTarget === deviceRow.modelData
                        Button { text: "Cancelar"; onClicked: root.forgetTarget = null }
                        Button {
                            text: "Confirmar remoção"
                            enabled: !root.bt.busy
                            onClicked: { root.bt.begin(deviceRow.modelData, "forget"); root.forgetTarget = null; }
                        }
                    }
                }
            }
        }
    }
}
