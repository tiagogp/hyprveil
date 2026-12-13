import QtQuick
import QtQuick.Layouts
import Quickshell.Networking
import ".."
import "../Services" as Services

Section {
    id: root
    glyph: "\u{f05a9}"
    title: "Wi-Fi"
    property bool active: false
    property bool revealPassword: false
    property var forgetCandidate: null

    function clearPassword() { if (password) password.text = ""; revealPassword = false; }
    function submitPassword() {
        const secret = password.text;
        clearPassword();
        Services.Network.submitPassword(secret);
    }
    onActiveChanged: {
        clearPassword(); forgetCandidate = null;
        Services.Network.active = active;
    }
    Component.onCompleted: Services.Network.active = active
    Component.onDestruction: Services.Network.active = false
    Connections {
        target: Services.Network
        function onPasswordNetworkChanged() {
            root.clearPassword();
            if (Services.Network.passwordNetwork && root.active)
                Qt.callLater(() => password.forceActiveFocus());
        }
        function onDeviceChanged() { root.clearPassword(); root.forgetCandidate = null; }
    }

    RowLayout {
        Layout.fillWidth: true
        visible: Services.Network.wiredInterface !== ""
        Layout.bottomMargin: Tokens.spacing1
        Glyph {
            text: "\u{f0200}"
            size: Tokens.iconSm
            color: Accent.accent
        }
        Text {
            Layout.fillWidth: true
            text: "Ethernet conectada"
            font.family: Tokens.fontUi
            font.pixelSize: Tokens.textSm
            color: Tokens.text
        }
        Text {
            text: Services.Network.wiredInterface
            font.family: Tokens.fontUi
            font.pixelSize: Tokens.textXs
            color: Tokens.muted
        }
    }

    ToggleRow {
        visible: Services.Network.device !== null
        label: "Wi-Fi"
        status: !Services.Network.hardwareEnabled ? "Bloqueado pelo hardware ou modo avião"
            : checked ? "Rádio ligado" : "Rádio desligado"
        glyph: checked ? "\u{f05a9}" : "\u{f05aa}"
        interactive: Services.Network.hardwareEnabled && !Services.Network.busy
        checked: Services.Network.enabled
        onToggled: value => Services.Network.setEnabled(value)
    }
    Repeater {
        model: Services.Network.devices.length > 1 ? Services.Network.devices : []
        Button {
            required property var modelData
            Layout.fillWidth: true
            text: modelData.name
            accessibleName: "Adaptador Wi-Fi " + modelData.name
            primary: Services.Network.device === modelData
            onClicked: Services.Network.selectDevice(modelData.name)
        }
    }
    Text {
        Layout.fillWidth: true
        visible: !Services.Network.device
        text: "Nenhum adaptador Wi-Fi disponível."
        wrapMode: Text.WordWrap
        font.family: Tokens.fontUi
        font.pixelSize: Tokens.textXs
        color: Tokens.dim
    }
    Text {
        Layout.fillWidth: true
        visible: text.length > 0
        text: Services.Network.error || Services.Network.message
        textFormat: Text.PlainText
        wrapMode: Text.WordWrap
        font.family: Tokens.fontUi
        font.pixelSize: Tokens.textXs
        color: Services.Network.error ? Tokens.warning : Tokens.muted
    }
    ColumnLayout {
        Layout.fillWidth: true
        visible: Services.Network.passwordNetwork !== null
        spacing: Tokens.spacing2
        Text {
            Layout.fillWidth: true
            text: "Senha de " + (Services.Network.passwordNetwork?.name ?? "")
            textFormat: Text.PlainText
            wrapMode: Text.WordWrap
            font.family: Tokens.fontUi
            font.pixelSize: Tokens.textXs
            color: Tokens.text
        }
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: Tokens.iconHit
            radius: Tokens.radiusSm
            color: Qt.rgba(1, 1, 1, 0.06)
            border.width: 1
            border.color: password.activeFocus ? Accent.accent : Qt.rgba(1, 1, 1, Tokens.elev0Border)
            TextInput {
                id: password
                objectName: "wifiPassword"
                anchors.fill: parent
                anchors.margins: Tokens.spacing2
                verticalAlignment: TextInput.AlignVCenter
                font.family: Tokens.fontUi
                font.pixelSize: Tokens.textXs
                color: Tokens.text
                echoMode: root.revealPassword ? TextInput.Normal : TextInput.Password
                passwordMaskDelay: 0
                inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
                selectByMouse: true
                clip: true
                Accessible.role: Accessible.EditableText
                Accessible.name: "Senha da rede Wi-Fi"
                Keys.onReturnPressed: if (text.length > 0) root.submitPassword()
                Keys.onEscapePressed: { root.clearPassword(); Services.Network.cancelPassword(); }
            }
        }
        RowLayout {
            Layout.fillWidth: true
            Text {
                Layout.fillWidth: true
                text: "Mostrar senha"
                font.family: Tokens.fontUi
                font.pixelSize: Tokens.textXs
                color: Tokens.muted
            }
            Toggle {
                accessibleName: "Mostrar senha Wi-Fi"
                checked: root.revealPassword
                onToggled: value => root.revealPassword = value
            }
        }
        RowLayout {
            Layout.fillWidth: true
            Button {
                Layout.fillWidth: true
                text: "Cancelar"
                onClicked: { root.clearPassword(); Services.Network.cancelPassword(); }
            }
            Button {
                Layout.fillWidth: true
                text: "Conectar"
                primary: true
                enabled: password.text.length > 0 && !Services.Network.busy
                onClicked: root.submitPassword()
            }
        }
    }
    ColumnLayout {
        Layout.fillWidth: true
        visible: Services.Network.enabled && Services.Network.hardwareEnabled
        spacing: Tokens.spacingHair
        Text {
            Layout.topMargin: Tokens.spacing2
            Layout.bottomMargin: Tokens.spacing1
            visible: Services.Network.networks.length > 0
            text: "Redes Wi-Fi"
            color: Tokens.text
            font.family: Tokens.fontUi
            font.pixelSize: Tokens.textSm
            font.weight: Tokens.weightSemibold
        }
        Repeater {
            model: Services.Network.networks
            Rectangle {
                id: row
                required property var modelData
                readonly property bool pending: Services.Network.busy && Services.Network.target === modelData
                Layout.fillWidth: true
                implicitHeight: 50
                radius: Tokens.radiusSm
                activeFocusOnTab: true
                color: mouse.containsMouse ? Tokens.stateHoverSurface
                    : modelData.connected ? Accent.accentSoft : "transparent"
                border.width: activeFocus ? 2 : 0
                border.color: Tokens.text
                opacity: Services.Network.busy && !pending ? 0.55 : 1
                Accessible.role: Accessible.Button
                Accessible.name: modelData.name + (modelData.connected ? ", desconectar" : ", conectar")
                Accessible.onPressAction: activate()
                function activate() {
                    if (!modelData) return;
                    root.clearPassword(); root.forgetCandidate = null;
                    if (pending && Services.Network.operation === "connect") Services.Network.cancel();
                    else if (!Services.Network.busy) {
                        if (modelData.connected) Services.Network.disconnectNetwork(modelData);
                        else Services.Network.connectNetwork(modelData);
                    }
                }
                Keys.onReturnPressed: activate()
                Keys.onSpacePressed: activate()
                MouseArea {
                    id: mouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: row.activate()
                }
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: Tokens.spacing3
                    anchors.rightMargin: Tokens.spacing2
                    spacing: Tokens.spacing3
                    Glyph {
                        text: modelData.signalStrength >= 0.6 ? "\u{f0928}" : "\u{f0922}"
                        size: Tokens.iconSm
                        color: modelData.connected ? Accent.accent : Tokens.muted
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        Text {
                            Layout.fillWidth: true
                            text: modelData.name
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            font.family: Tokens.fontUi
                            font.pixelSize: Tokens.textSm
                            font.weight: modelData.connected ? Tokens.weightSemibold : Tokens.weightMedium
                            color: Tokens.text
                        }
                        Text {
                            Layout.fillWidth: true
                            text: row.pending ? (Services.Network.operation === "connect"
                                    ? "Conectando · clique para cancelar"
                                    : Services.Network.operation === "disconnect" ? "Desconectando…" : "Removendo rede…")
                                : modelData.connected ? "Conectado"
                                : modelData.known ? "Rede salva"
                                : modelData.security === WifiSecurityType.Open ? "Rede aberta" : "Rede protegida"
                            elide: Text.ElideRight
                            font.family: Tokens.fontUi
                            font.pixelSize: Tokens.textXs
                            color: Tokens.muted
                        }
                    }
                    Button {
                        visible: (modelData.known ?? false) && !Services.Network.busy
                        quiet: true
                        text: "Esquecer"
                        accessibleName: "Esquecer rede " + modelData.name
                        onClicked: root.forgetCandidate = modelData
                    }
                }
            }
        }
    }
    Text {
        Layout.fillWidth: true
        visible: Services.Network.device !== null && Services.Network.enabled
            && Services.Network.hardwareEnabled && Services.Network.networks.length === 0
        text: root.active ? "Procurando redes próximas… Redes ocultas: use Conexões avançadas."
            : "Abra o painel para procurar redes."
        wrapMode: Text.WordWrap
        font.family: Tokens.fontUi
        font.pixelSize: Tokens.textXs
        color: Tokens.dim
    }
    ColumnLayout {
        Layout.fillWidth: true
        visible: root.forgetCandidate !== null
        Text {
            Layout.fillWidth: true
            text: "Remover a rede salva " + (root.forgetCandidate?.name ?? "") + "?"
            textFormat: Text.PlainText
            wrapMode: Text.WordWrap
            font.family: Tokens.fontUi
            font.pixelSize: Tokens.textXs
            color: Tokens.muted
        }
        RowLayout {
            Layout.fillWidth: true
            Button { Layout.fillWidth: true; text: "Cancelar"; onClicked: root.forgetCandidate = null }
            Button {
                Layout.fillWidth: true
                text: "Esquecer"
                enabled: !Services.Network.busy
                onClicked: {
                    const network = root.forgetCandidate;
                    root.forgetCandidate = null;
                    Services.Network.forgetNetwork(network);
                }
            }
        }
    }
    Text {
        Layout.fillWidth: true
        visible: text.length > 0
        text: Services.Network.connectivityMessage
        wrapMode: Text.WordWrap
        font.family: Tokens.fontUi
        font.pixelSize: Tokens.textXs
        color: Tokens.warning
    }
    RowLayout {
        Layout.fillWidth: true
        Button {
            visible: Services.Network.connectivityMessage.length > 0
            Layout.fillWidth: true
            text: "Verificar internet"
            onClicked: Services.Network.backend.checkConnectivity()
        }
        Button {
            Layout.fillWidth: true
            quiet: true
            text: "Conexões avançadas"
            onClicked: Services.Network.openAdvanced()
        }
    }
}
