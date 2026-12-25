import QtQuick
import QtQuick.Layouts
import Quickshell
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
    property bool hiddenOpen: false
    // The Settings window has room for addresses and hidden networks; the
    // quick panel only links there.
    property bool expanded: false
    signal moreRequested()

    function signalGlyph(network) {
        const level = Math.max(1, Math.min(4, Math.ceil((network?.signalStrength ?? 0) * 4)));
        const secured = network?.security !== WifiSecurityType.Open && !network?.connected;
        return String.fromCodePoint(0xf091f + (level - 1) * 3 + (secured ? 2 : 0));
    }

    function clearPassword() { if (passwordBox) passwordBox.text = ""; revealPassword = false; }
    function submitPassword() {
        const secret = passwordBox.text;
        clearPassword();
        Services.Network.submitPassword(secret);
    }
    onActiveChanged: {
        clearPassword(); forgetCandidate = null; hiddenOpen = false;
        Services.Network.hold(root, active);
    }
    Component.onCompleted: if (active) Services.Network.hold(root, true)
    Component.onDestruction: Services.Network.hold(root, false)
    Connections {
        target: Services.Network
        function onPasswordNetworkChanged() {
            root.clearPassword();
            if (Services.Network.passwordNetwork && root.active)
                passwordBox.focusInput();
        }
        function onDeviceChanged() { root.clearPassword(); root.forgetCandidate = null; }
    }

    Rectangle {
        Layout.fillWidth: true
        visible: Services.Network.wiredInterface !== ""
        implicitHeight: 48
        radius: Tokens.radiusMd
        antialiasing: true
        color: Tokens.card

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: Tokens.spacing3
            anchors.rightMargin: Tokens.spacing3
            spacing: Tokens.spacing3
            Glyph {
                text: Services.Network.offline ? "\u{f0a8e}" : "\u{f059f}"
                size: Tokens.iconSm
                color: Services.Network.offline ? Tokens.warning : Accent.accent
            }
            Text {
                renderType: Text.CurveRendering
                Layout.fillWidth: true
                text: Services.Network.offline ? Services.Network.offlineReason : "Conectado por cabo"
                font.family: Tokens.fontUi
                font.pixelSize: Tokens.textSm
                color: Tokens.text
            }
            Text {
                renderType: Text.CurveRendering
                text: Services.Network.wiredInterface
                font.family: Tokens.fontUi
                font.pixelSize: Tokens.textXs
                color: Tokens.muted
            }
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
        renderType: Text.CurveRendering
        Layout.fillWidth: true
        visible: !Services.Network.device
        text: "Nenhum adaptador Wi-Fi disponível."
        wrapMode: Text.WordWrap
        font.family: Tokens.fontUi
        font.pixelSize: Tokens.textXs
        color: Tokens.muted
    }
    Text {
        renderType: Text.CurveRendering
        Layout.fillWidth: true
        visible: text.length > 0
        text: Services.Network.error || Services.Network.message
        textFormat: Text.PlainText
        wrapMode: Text.WordWrap
        font.family: Tokens.fontUi
        font.pixelSize: Tokens.textXs
        color: Services.Network.error ? Tokens.warning : Tokens.muted
    }
    // While a password is being typed the list steps aside: a rescan reorders
    // it, and a field that moves under the cursor loses what was typed.
    Rectangle {
        Layout.fillWidth: true
        visible: Services.Network.passwordNetwork !== null
        implicitHeight: passwordForm.implicitHeight + Tokens.spacing3 * 2
        radius: Tokens.radiusMd
        color: Tokens.card
        ColumnLayout {
            id: passwordForm
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: Tokens.spacing3 }
            spacing: Tokens.spacing3
            RowLayout {
                Layout.fillWidth: true
                spacing: Tokens.spacing3
                Glyph {
                    text: root.signalGlyph(Services.Network.passwordNetwork)
                    size: Tokens.iconMd
                    color: Accent.accentOnChrome
                }
                Text {
                    renderType: Text.CurveRendering
                    Layout.fillWidth: true
                    text: Services.Network.passwordNetwork?.name ?? ""
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    font.family: Tokens.fontUi
                    font.pixelSize: Tokens.textMd
                    font.weight: Tokens.weightSemibold
                    color: Tokens.text
                }
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: Tokens.spacing2
                TextBox {
                    id: passwordBox
                    Layout.fillWidth: true
                    secret: !root.revealPassword
                    placeholder: "Senha"
                    accessibleName: "Senha da rede Wi-Fi"
                    input.objectName: "wifiPassword"
                    onAccepted: if (text.length > 0) root.submitPassword()
                    onCancelled: { root.clearPassword(); Services.Network.cancelPassword(); }
                }
                Button {
                    glyph: root.revealPassword ? "\u{f0209}" : "\u{f0208}"
                    accessibleName: root.revealPassword ? "Ocultar senha" : "Mostrar senha"
                    onClicked: root.revealPassword = !root.revealPassword
                }
            }
            RowLayout {
                Layout.fillWidth: true
                Item { Layout.fillWidth: true }
                Button {
                    quiet: true
                    text: "Cancelar"
                    onClicked: { root.clearPassword(); Services.Network.cancelPassword(); }
                }
                Button {
                    text: "Conectar"
                    primary: true
                    enabled: passwordBox.text.length > 0 && !Services.Network.busy
                    onClicked: root.submitPassword()
                }
            }
        }
    }
    ColumnLayout {
        Layout.fillWidth: true
        visible: Services.Network.enabled && Services.Network.hardwareEnabled
            && Services.Network.passwordNetwork === null && Services.Network.device !== null
        spacing: Tokens.spacing1
        SectionLabel { text: "Redes por perto" }
        BusyBar { running: root.active && (Services.Network.scanning || Services.Network.busy) }
        Repeater {
            model: ScriptModel { values: Services.Network.networks }
            Rectangle {
                id: row
                required property var modelData
                readonly property bool pending: Services.Network.busy && Services.Network.target === modelData
                Layout.fillWidth: true
                implicitHeight: 52
                radius: Tokens.radiusMd
                antialiasing: true
                activeFocusOnTab: true
                color: mouse.containsMouse ? Tokens.control
                    : modelData?.connected ? Qt.alpha(Accent.accent, 0.17) : Tokens.card
                border.width: activeFocus ? 2 : 0
                border.color: Tokens.text
                opacity: Services.Network.busy && !pending ? 0.55 : 1
                Accessible.role: Accessible.Button
                Accessible.name: (modelData?.name ?? "") + (modelData?.connected ? ", conectada" : ", conectar")
                Accessible.onPressAction: activate()
                function activate() {
                    if (!modelData) return;
                    root.clearPassword(); root.forgetCandidate = null;
                    if (pending && Services.Network.operation === "connect") Services.Network.cancel();
                    else if (!Services.Network.busy) {
                        // A stray click on the active network must not drop it.
                        if (!modelData.connected) Services.Network.connectNetwork(modelData);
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
                        text: root.signalGlyph(modelData)
                        size: Tokens.iconMd
                        color: modelData?.connected ? Accent.accentOnChrome : Tokens.muted
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        Text {
                            renderType: Text.CurveRendering
                            Layout.fillWidth: true
                            text: modelData?.name ?? ""
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            font.family: Tokens.fontUi
                            font.pixelSize: Tokens.textSm
                            font.weight: modelData?.connected ? Tokens.weightSemibold : Tokens.weightMedium
                            color: Tokens.text
                        }
                        Text {
                            renderType: Text.CurveRendering
                            Layout.fillWidth: true
                            text: row.pending ? (Services.Network.operation === "connect"
                                    ? "Conectando · clique para cancelar"
                                    : Services.Network.operation === "disconnect" ? "Desconectando…" : "Removendo rede…")
                                : modelData?.connected ? "Conectado"
                                : modelData?.known ? "Rede salva"
                                : modelData?.security === WifiSecurityType.Open ? "Rede aberta" : "Rede protegida"
                            elide: Text.ElideRight
                            font.family: Tokens.fontUi
                            font.pixelSize: Tokens.textXs
                            color: Tokens.muted
                        }
                    }
                    Button {
                        visible: (modelData?.connected ?? false) && !Services.Network.busy
                        quiet: true
                        text: "Desconectar"
                        accessibleName: "Desconectar de " + (modelData?.name ?? "")
                        onClicked: Services.Network.disconnectNetwork(modelData)
                    }
                    Button {
                        visible: (modelData?.known ?? false) && !Services.Network.busy
                        quiet: true
                        text: "Esquecer"
                        accessibleName: "Esquecer rede " + (modelData?.name ?? "")
                        onClicked: root.forgetCandidate = modelData
                    }
                }
            }
        }
    }
    Text {
        renderType: Text.CurveRendering
        Layout.fillWidth: true
        visible: Services.Network.device !== null && Services.Network.enabled
            && Services.Network.hardwareEnabled && Services.Network.networks.length === 0
        text: root.active ? "Procurando redes próximas… "
            : "Abra o painel para procurar redes."
        wrapMode: Text.WordWrap
        font.family: Tokens.fontUi
        font.pixelSize: Tokens.textXs
        color: Tokens.muted
    }
    ColumnLayout {
        Layout.fillWidth: true
        visible: root.forgetCandidate !== null
        Text {
            renderType: Text.CurveRendering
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
        renderType: Text.CurveRendering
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
            onClicked: Services.Network.checkConnectivity()
        }
    }

    // --- Hidden network ------------------------------------------------------
    Button {
        Layout.fillWidth: true
        visible: root.expanded && !root.hiddenOpen && Services.Network.device !== null
            && Services.Network.enabled && Services.Network.passwordNetwork === null
        glyph: "\u{f0415}"
        text: Services.Network.joiningHidden ? "Conectando à rede oculta…" : "Conectar a uma rede oculta"
        enabled: !Services.Network.joiningHidden && !Services.Network.busy
        onClicked: { root.hiddenOpen = true; hiddenName.focusInput(); }
    }
    Rectangle {
        Layout.fillWidth: true
        visible: root.expanded && root.hiddenOpen
        implicitHeight: hiddenForm.implicitHeight + Tokens.spacing3 * 2
        radius: Tokens.radiusMd
        color: Tokens.card
        function submit() {
            if (hiddenName.text.trim() === "") return;
            Services.Network.joinHidden(hiddenName.text, hiddenPassword.text);
            hiddenPassword.text = "";
            if (Services.Network.error === "") { hiddenName.text = ""; root.hiddenOpen = false; }
        }
        id: hiddenCard
        onVisibleChanged: if (!visible) hiddenPassword.text = ""
        ColumnLayout {
            id: hiddenForm
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: Tokens.spacing3 }
            spacing: Tokens.spacing2
            TextBox {
                id: hiddenName
                Layout.fillWidth: true
                placeholder: "Nome da rede (SSID)"
                maximumLength: 32
                onAccepted: hiddenPassword.focusInput()
            }
            TextBox {
                id: hiddenPassword
                Layout.fillWidth: true
                secret: true
                placeholder: "Senha (vazio se for aberta)"
                accessibleName: "Senha da rede oculta"
                onAccepted: hiddenCard.submit()
            }
            RowLayout {
                Item { Layout.fillWidth: true }
                Button { quiet: true; text: "Cancelar"; onClicked: root.hiddenOpen = false }
                Button {
                    primary: true
                    text: "Conectar"
                    enabled: hiddenName.text.trim() !== ""
                    onClicked: hiddenCard.submit()
                }
            }
        }
    }

    // --- Connection details --------------------------------------------------
    Repeater {
        model: root.expanded ? Services.Network.details : []
        ColumnLayout {
            id: link
            required property var modelData
            Layout.fillWidth: true
            spacing: Tokens.spacing1
            SectionLabel { text: "Detalhes · " + link.modelData.name }
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: facts.implicitHeight + Tokens.spacing3 * 2
                radius: Tokens.radiusMd
                color: Tokens.card
                ColumnLayout {
                    id: facts
                    anchors { left: parent.left; right: parent.right; top: parent.top; margins: Tokens.spacing3 }
                    spacing: Tokens.spacing2
                    Repeater {
                        model: [
                            ["Endereço IPv4", link.modelData.ipv4.join(", ")],
                            ["Endereço IPv6", link.modelData.ipv6.join(", ")],
                            ["Roteador", link.modelData.gateway],
                            ["DNS", link.modelData.dns.join(", ")],
                            ["Velocidade", link.modelData.speed > 0 ? link.modelData.speed + " Mb/s" : ""],
                            ["Endereço físico", link.modelData.mac],
                            ["Interface", link.modelData.device]
                        ].filter(fact => fact[1])
                        RowLayout {
                            required property var modelData
                            Layout.fillWidth: true
                            spacing: Tokens.spacing3
                            Text {
                                renderType: Text.CurveRendering
                                Layout.preferredWidth: 120
                                text: parent.modelData[0]
                                font.family: Tokens.fontUi
                                font.pixelSize: Tokens.textXs
                                color: Tokens.muted
                            }
                            TextEdit {
                                Layout.fillWidth: true
                                text: parent.modelData[1]
                                readOnly: true
                                selectByMouse: true
                                horizontalAlignment: Text.AlignRight
                                wrapMode: Text.WrapAnywhere
                                selectionColor: Accent.accent
                                font.family: Tokens.fontUi
                                font.pixelSize: Tokens.textXs
                                color: Tokens.text
                            }
                        }
                    }
                }
            }
        }
    }
    LinkRow {
        Layout.fillWidth: true
        visible: root.expanded
        text: "VPN e redes corporativas"
        onClicked: Services.Network.openAdvanced()
    }
}
