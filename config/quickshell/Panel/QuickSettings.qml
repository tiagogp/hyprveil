// One overview and dedicated views for the controls exposed by the bar.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.Pipewire
import Quickshell.Wayland
import ".."
import "../Services"
import "../Services" as Services

Scope {
    id: root

    property bool open: false
    property real reveal: open ? 1 : 0
    property string view: "all"
    onViewChanged: {
        viewport.contentY = 0;
        if (open) switchView.restart();
    }
    onOpenChanged: if (open) viewport.contentY = 0
    readonly property bool contextual: view !== "all"
    readonly property var wifiDevice: Services.Network.device
    readonly property var wifiNetwork: Services.Network.networks.find(network => network.connected)
    readonly property bool wiredOnly: wifiDevice === null && Services.Network.wiredInterface !== ""
    readonly property var bluetoothAdapter: BluetoothService.adapter
    readonly property int bluetoothConnected: BluetoothService.devices.filter(device => device.connected).length
    readonly property var volume: Pipewire.defaultAudioSink?.audio ?? null
    readonly property bool volumeReady: Number.isFinite(volume?.volume)
    readonly property int notificationCount: notificationSection.items.length
    readonly property bool dontDisturb: notifications?.dontDisturb ?? false
    readonly property string viewTitle: {
        switch (view) {
        case "wifi": return "Rede";
        case "bluetooth": return "Bluetooth";
        case "audio": return "Som";
        case "notifications": return "Notificações";
        case "tools": return "Mais controles";
        default: return "Configurações rápidas";
        }
    }

    Behavior on reveal {
        NumberAnimation {
            duration: Motion.duration(root.open ? Tokens.dur3 : Tokens.dur2h)
            easing.type: Easing.BezierSpline
            easing.bezierCurve: root.open ? Tokens.easePanelEnter : Tokens.easePanelExit
        }
    }

    ParallelAnimation {
        id: switchView
        NumberAnimation { target: column; property: "opacity"; from: 0.74; to: 1; duration: Motion.duration(Tokens.dur2h) }
        NumberAnimation {
            target: viewOffset
            property: "y"
            from: 5
            to: 0
            duration: Motion.duration(Tokens.dur2h)
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Tokens.easeEffect
        }
    }

    function toggleSection(section: string): void {
        const valid = ["all", "notifications", "wifi", "bluetooth", "audio", "tools"];
        const next = valid.includes(section) ? section : "all";
        if (root.open && root.view === next) {
            root.open = false;
            return;
        }
        root.view = next;
        root.open = true;
    }

    // Supplied by shell.qml so the history list and the popup stack read the
    // same notification server — two servers would mean two histories.
    property var notifications: null
    // The Wallpapers scope, passed down from shell.qml.
    property var wallpapers: null
    // The Cheatsheet scope, likewise. SUPER+slash opens it directly; this row
    // is the discoverable route for anyone who does not know that yet, which is
    // exactly the audience a cheatsheet has.
    property var cheatsheet: null
    // The capability doctor, likewise.
    property var integrations: null
    // Preferences, likewise.
    property var preferences: null
    property var appLauncher: null

    // Bar windows, one per monitor, registered by Bar.qml itself. They are
    // exempt from the outside-click dismissal below — without that, the
    // first click on any bar button while the panel was open would only
    // close the panel instead of also doing what the button does, since the
    // panel's focus grab would swallow it.
    property var barWindows: []

    PwObjectTracker {
        objects: root.open ? [Pipewire.defaultAudioSink] : []
    }

    function registerBar(bar): void {
        if (root.barWindows.indexOf(bar) === -1)
            root.barWindows = root.barWindows.concat([bar]);
    }
    function unregisterBar(bar): void {
        root.barWindows = root.barWindows.filter(w => w !== bar);
    }

    component ControlTile: Rectangle {
        id: tile
        required property string label
        required property string status
        required property string glyph
        required property string target
        property bool highlighted: false

        Layout.fillWidth: true
        Layout.minimumWidth: 0
        implicitWidth: 166
        implicitHeight: content.implicitHeight + Tokens.spacing3 * 2
        radius: Tokens.radiusLg
        antialiasing: true
        activeFocusOnTab: true
        color: Qt.tint(Tokens.elevated, highlighted
            ? Qt.rgba(Accent.accent.r, Accent.accent.g, Accent.accent.b, pointer.containsMouse ? 0.27 : 0.17)
            : Qt.rgba(1, 1, 1, pointer.containsMouse ? 0.08 : 0.025))
        border.width: 1
        border.color: activeFocus ? Accent.accent
            : highlighted ? Qt.rgba(Accent.accent.r, Accent.accent.g, Accent.accent.b, 0.32)
            : Qt.rgba(1, 1, 1, Tokens.elev0Border)
        Accessible.role: Accessible.Button
        Accessible.name: label
        Accessible.description: status
        Accessible.onPressAction: tile.activate()
        Keys.onReturnPressed: tile.activate()
        Keys.onSpacePressed: tile.activate()

        function activate(): void { root.view = target; }

        Behavior on color {
            ColorAnimation {
                duration: Motion.duration(Tokens.dur2h)
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Tokens.easeEffect
            }
        }

        RowLayout {
            id: content
            anchors.fill: parent
            anchors.margins: Tokens.spacing3
            spacing: Tokens.spacing2h

            Rectangle {
                implicitWidth: 38
                implicitHeight: implicitWidth
                radius: Tokens.radiusMd
                color: tile.highlighted ? Accent.accent : Tokens.surface
                antialiasing: true
                Glyph {
                    anchors.centerIn: parent
                    text: tile.glyph
                    size: Tokens.iconMd
                    color: tile.highlighted ? Accent.accentFg : Tokens.muted
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: Tokens.spacingHair
                Text {
                    Layout.fillWidth: true
                    renderType: Text.NativeRendering
                    text: tile.label
                    elide: Text.ElideRight
                    font.family: Tokens.fontUi
                    font.pixelSize: Tokens.textMd
                    font.weight: Tokens.weightSemibold
                    color: Tokens.text
                }
                Text {
                    Layout.fillWidth: true
                    renderType: Text.NativeRendering
                    text: tile.status
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    font.family: Tokens.fontUi
                    font.pixelSize: Tokens.text2xs
                    color: Tokens.muted
                }
            }
        }

        MouseArea {
            id: pointer
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: tile.activate()
        }
    }

    PanelWindow {
        id: win
        visible: root.open || root.reveal > 0
        screen: Displays.popupScreen
        anchors { top: true; right: true }
        // Own the offsets explicitly: a transient panel must neither reserve
        // workarea nor inherit a different offset from each layer-shell backend.
        exclusionMode: ExclusionMode.Ignore
        readonly property var activeBar: root.barWindows.find(
            bar => bar.screen?.name === win.screen?.name) ?? null
        readonly property real topInset: activeBar
            ? activeBar.height + activeBar.margins.top + Tokens.spacing2
            : 44 + Tokens.spacing2h + Tokens.spacing2
        readonly property real bottomInset:
            Settings.dockAutohideFor(screen?.name ?? "")
                ? Tokens.spacing3 : 44 + Tokens.spacing5 + Tokens.spacing3
        readonly property real availableHeight: Math.max(0,
            (screen?.height ?? 900) - topInset - bottomInset - Tokens.spacing2)
        margins { top: win.topInset; right: Tokens.spacing3 }

        implicitWidth: Math.max(0, Math.min(420,
            (screen?.width ?? 420) - Tokens.spacing3 * 2))
        implicitHeight: Math.min(900, availableHeight,
            header.implicitHeight + column.implicitHeight
                + Tokens.spacing4 * 2 + panelLayout.spacing + header.Layout.bottomMargin)
        color: "transparent"
        WlrLayershell.namespace: "hyprveil-quicksettings"
        WlrLayershell.layer: WlrLayer.Top
        // OnDemand rather than Exclusive: the panel needs Escape, but must not
        // steal the keyboard from the focused window while it is merely open.
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
        Behavior on implicitHeight {
            enabled: root.open && root.reveal === 1
            NumberAnimation {
                duration: Motion.duration(Tokens.dur3)
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Tokens.easePanelResize
            }
        }

        // Grabs pointer/keyboard input at the compositor so a click anywhere
        // outside the panel — and outside the bar it was opened from — closes
        // it, the way any other popover does. Layer-shell has no such
        // primitive of its own; this is the Hyprland-specific stand-in for it.
        HyprlandFocusGrab {
            windows: [win].concat(root.barWindows)
            active: root.open
            onCleared: root.open = false
        }

        Surface {
            anchors.fill: parent
            elevation: 2
            radius: Tokens.spacing5
            tint: Tokens.base
            alphaOverride: 0.96
            opacity: root.reveal
            clip: true
            enabled: root.open
            transform: Translate { y: Math.round(-9 * (1 - root.reveal)) }

            focus: true
            Keys.onEscapePressed: root.open = false

            ColumnLayout {
                id: panelLayout
                anchors.fill: parent
                anchors.margins: Tokens.spacing4
                spacing: Tokens.spacing2

                RowLayout {
                    id: header
                    Layout.fillWidth: true
                    Layout.minimumHeight: Tokens.spacing6
                    Layout.bottomMargin: Tokens.spacing1

                    Button {
                        visible: root.contextual
                        text: "‹"
                        accessibleName: "Voltar às configurações rápidas"
                        onClicked: root.view = "all"
                    }

                    Text {
                        renderType: Text.NativeRendering
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        text: root.viewTitle
                        elide: Text.ElideRight
                        font.family: Tokens.fontUi
                        font.pixelSize: Tokens.textXl
                        font.weight: Tokens.weightBold
                        color: Tokens.text
                    }

                    Rectangle {
                        implicitWidth: Tokens.spacing6
                        implicitHeight: Tokens.spacing6
                        radius: Tokens.radiusPill
                        activeFocusOnTab: true
                        color: closeMouse.containsMouse
                            ? Accent.accentSoft : Qt.rgba(1, 1, 1, 0.08)
                        border.width: activeFocus ? 1 : 0
                        border.color: Accent.accent
                        Accessible.role: Accessible.Button
                        Accessible.name: "Fechar configurações rápidas"
                        Accessible.onPressAction: root.open = false

                        Keys.onReturnPressed: root.open = false
                        Keys.onSpacePressed: root.open = false

                        Glyph {
                            anchors.centerIn: parent
                            text: "\u{f0156}"
                            size: Tokens.iconSm
                            color: closeMouse.containsMouse ? Accent.accent : Tokens.muted
                        }

                        MouseArea {
                            id: closeMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.open = false
                        }
                    }
                }

                Flickable {
                    id: viewport
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.minimumHeight: 0
                    contentWidth: width
                    contentHeight: column.implicitHeight
                    flickableDirection: Flickable.VerticalFlick
                    boundsBehavior: Flickable.StopAtBounds
                    clip: true

                    // Keyboard scroll keys bubble here from section controls;
                    // sliders consume their own Home/End before this handler.
                    Keys.onPressed: function (event) {
                        let next = contentY;
                        if (event.key === Qt.Key_PageDown) next += height * 0.8;
                        else if (event.key === Qt.Key_PageUp) next -= height * 0.8;
                        else return;
                        contentY = Math.max(0, Math.min(
                            Math.max(0, contentHeight - height), next));
                        event.accepted = true;
                    }

                    ColumnLayout {
                        id: column
                        width: viewport.width
                        spacing: Tokens.spacing2
                        transform: Translate { id: viewOffset }

                        GridLayout {
                            Layout.fillWidth: true
                            visible: root.view === "all"
                            columns: win.implicitWidth >= 370 ? 2 : 1
                            rowSpacing: Tokens.spacing2
                            columnSpacing: Tokens.spacing2

                            ControlTile {
                                label: root.wiredOnly ? "Rede" : "Wi-Fi"
                                status: root.wiredOnly ? "Ethernet conectada"
                                    : !root.wifiDevice ? "Sem adaptador"
                                    : !Services.Network.hardwareEnabled ? "Bloqueado"
                                    : !Services.Network.enabled ? "Desativado"
                                    : root.wifiNetwork?.name ?? "Desconectado"
                                glyph: root.wiredOnly ? "\u{f0200}" : highlighted ? "\u{f05a9}" : "\u{f05aa}"
                                target: "wifi"
                                highlighted: root.wiredOnly || (root.wifiDevice !== null
                                    && Services.Network.enabled && Services.Network.hardwareEnabled)
                            }
                            ControlTile {
                                label: "Bluetooth"
                                status: !root.bluetoothAdapter ? "Sem adaptador"
                                    : !root.bluetoothAdapter.enabled ? "Desativado"
                                    : root.bluetoothConnected === 0 ? "Sem conexão"
                                    : root.bluetoothConnected === 1 ? "1 conectado"
                                    : root.bluetoothConnected + " conectados"
                                glyph: "\u{f00af}"
                                target: "bluetooth"
                                highlighted: root.bluetoothAdapter?.enabled ?? false
                            }
                            ControlTile {
                                label: "Som"
                                status: !root.volume ? "Sem saída de áudio"
                                    : root.volume.muted ? "Silenciado"
                                    : Number.isFinite(root.volume.volume)
                                        ? Math.round(root.volume.volume * 100) + "% de volume"
                                        : "Volume indisponível"
                                glyph: highlighted ? "\u{f057e}" : "\u{f075f}"
                                target: "audio"
                                highlighted: root.volume !== null && !root.volume.muted
                            }
                            ControlTile {
                                label: "Notificações"
                                status: root.dontDisturb ? "Não perturbe"
                                    : root.notificationCount === 0 ? "Sem notificações"
                                    : root.notificationCount === 1 ? "1 notificação"
                                    : root.notificationCount + " notificações"
                                glyph: root.dontDisturb ? "\u{f009b}" : "\u{f009a}"
                                target: "notifications"
                                highlighted: root.dontDisturb || root.notificationCount > 0
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            visible: root.view === "all" && root.volumeReady
                            implicitHeight: Tokens.spacing8 + Tokens.spacing2
                            color: Tokens.surface
                            radius: Tokens.radiusMd
                            antialiasing: true

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: Tokens.spacing2
                                anchors.rightMargin: Tokens.spacing3
                                spacing: Tokens.spacing2

                                Button {
                                    glyph: root.volume?.muted ? "\u{f075f}" : "\u{f057e}"
                                    implicitWidth: Tokens.spacing8
                                    accessibleName: root.volume?.muted ? "Restaurar som" : "Silenciar"
                                    onClicked: if (root.volume) root.volume.muted = !root.volume.muted
                                }
                                AudioSlider {
                                    Layout.fillWidth: true
                                    accessibleName: "Volume de saída"
                                    maximum: 1.0
                                    node: Pipewire.defaultAudioSink
                                }
                                Text {
                                    text: root.volumeReady ? Math.round(root.volume.volume * 100) + "%" : ""
                                    color: Tokens.muted
                                    font.family: Tokens.fontUi
                                    font.pixelSize: Tokens.textXs
                                }
                            }
                        }

                        WifiSection {
                            active: root.open && root.view === "wifi"
                            Layout.fillWidth: true
                            visible: root.view === "wifi"
                            showHeader: false
                        }
                        BluetoothSection {
                            active: root.open && root.view === "bluetooth"
                            Layout.fillWidth: true
                            visible: root.view === "bluetooth"
                            showHeader: false
                        }
                        AudioSection {
                            active: root.open && root.view === "audio"
                            Layout.fillWidth: true
                            visible: root.view === "audio"
                            showHeader: false
                        }
                        BrightnessSection {
                            Layout.fillWidth: true
                            visible: root.view === "tools"
                        }
                        NightLightSection {
                            Layout.fillWidth: true
                            visible: root.view === "tools"
                        }
                        PowerProfileSection {
                            Layout.fillWidth: true
                            visible: root.view === "tools"
                        }
                        ClipboardSection {
                            Layout.fillWidth: true
                            visible: root.view === "tools"
                        }
                        NotificationSection {
                            id: notificationSection
                            Layout.fillWidth: true
                            notifications: root.notifications
                            visible: root.view === "notifications"
                            showHeader: false
                        }
                        AccentSection {
                            Layout.fillWidth: true
                            visible: root.view === "tools"
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            visible: root.view === "all"
                            spacing: Tokens.spacing2

                            Button {
                                Layout.fillWidth: true
                                glyph: "\u{f02e9}"
                                text: "Papéis de parede"
                                onClicked: {
                                    root.open = false;
                                    root.wallpapers.open = true;
                                }
                            }
                            Button {
                                Layout.fillWidth: true
                                glyph: "\u{f024b}"
                                text: "Arquivos"
                                onClicked: {
                                    root.open = false;
                                    root.appLauncher?.openFiles();
                                }
                            }
                            Button {
                                Layout.fillWidth: true
                                glyph: "\u{f0493}"
                                text: "Preferências"
                                onClicked: {
                                    root.open = false;
                                    root.preferences.open = true;
                                }
                            }
                        }

                        LinkRow {
                            Layout.fillWidth: true
                            visible: root.view === "all"
                            text: "Mais controles"
                            onClicked: root.view = "tools"
                        }

                        LinkRow {
                            Layout.fillWidth: true
                            visible: root.view === "tools"
                            text: "Atalhos de teclado…"
                            onClicked: {
                                root.open = false;
                                root.cheatsheet.open = true;
                            }
                        }

                        LinkRow {
                            Layout.fillWidth: true
                            visible: root.view === "tools"
                            text: "Integrações…"
                            onClicked: {
                                root.open = false;
                                root.integrations.open = true;
                            }
                        }
                    }
                }

            }
        }
    }

    // notification-daemon.sh toggle routes here, the way it routed to
    // `ags request toggle-quicksettings` before. The SUPER+N keybind is
    // unchanged: it has always gone through the helper script.
    IpcHandler {
        target: "quicksettings"

        // The IPC target is the full panel. A toggle that inherited whatever
        // view the bar's bell left behind would make SUPER+N's result depend on
        // what was clicked last.
        function toggle(): string {
            root.open = !root.open;
            root.view = "all";
            return root.open ? "open" : "closed";
        }

        function open(): string { root.view = "all"; root.open = true; return "open"; }
        function show(section: string): string {
            if (!root.open || root.view !== section)
                root.toggleSection(section);
            return root.view;
        }
        function close(): string { root.open = false; return "closed"; }
    }
}
