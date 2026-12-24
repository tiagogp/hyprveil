// One overview and dedicated views for the controls exposed by the bar.
import QtQuick
import QtQuick.Controls.Basic as Controls
import QtQuick.Layouts
import QtQuick.Window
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
    property string view: "all"
    onViewChanged: {
        viewport.contentY = 0;
        if (open) turn.play(contextual ? 1 : -1);
    }
    onOpenChanged: if (open) { viewport.contentY = 0; nightLight.refresh(); }
    readonly property bool contextual: view !== "all"
    readonly property var wifiDevice: Services.Network.device
    readonly property var wifiNetwork: Services.Network.networks.find(network => network.connected)
    readonly property bool wiredOnly: wifiDevice === null && Services.Network.wiredInterface !== ""
    readonly property var bluetoothAdapter: BluetoothService.adapter
    readonly property int bluetoothConnected: BluetoothService.devices.filter(device => device.connected).length
    readonly property var volume: Pipewire.defaultAudioSink?.audio ?? null
    readonly property bool volumeReady: Number.isFinite(volume?.volume)
    readonly property string viewTitle: {
        switch (view) {
        case "wifi": return wiredOnly ? "Rede" : "Wi-Fi";
        case "bluetooth": return "Bluetooth";
        case "audio": return "Som";
        case "notifications": return "Notificações";
        case "tools": return "Mais controles";
        default: return "Configurações rápidas";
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

    function openSettings(page: string): void {
        root.open = false;
        if (page !== "") root.preferences.openPage(page);
        else root.preferences.open = true;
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
    // The session dialog, for the header's power button.
    property var session: null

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

    PanelWindow {
        id: win
        visible: motion.shown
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

        implicitWidth: Math.max(0, Math.min(448,
            (screen?.width ?? 448) - Tokens.spacing3 * 2))
        // The window keeps one size and only the panel inside it grows: resizing a
        // layer surface every frame makes its content and blur shake.
        implicitHeight: Math.min(900, availableHeight)
        readonly property real contentHeight: header.implicitHeight + column.implicitHeight
            + Tokens.spacing4 * 2 + panelLayout.spacing + header.Layout.bottomMargin
        readonly property bool overflowing: contentHeight > implicitHeight
        mask: Region { item: panel }
        color: "transparent"
        WlrLayershell.namespace: "hyprveil-quicksettings"
        WlrLayershell.layer: WlrLayer.Top
        // OnDemand rather than Exclusive: the panel needs Escape, but must not
        // steal the keyboard from the focused window while it is merely open.
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
        // Grabs pointer/keyboard input at the compositor so a click anywhere
        // outside the panel — and outside the bar it was opened from — closes
        // it, the way any other popover does. Layer-shell has no such
        // primitive of its own; this is the Hyprland-specific stand-in for it.
        HyprlandFocusGrab {
            windows: [win].concat(root.barWindows)
            active: root.open
            onCleared: root.open = false
        }

        Reveal {
            id: motion
            anchors.fill: parent
            open: root.open
        }

        Surface {
            id: panel
            anchors { top: parent.top; left: parent.left; right: parent.right }
            height: Math.min(win.implicitHeight, win.contentHeight)
            Behavior on height {
                enabled: root.open && motion.value === 1
                NumberAnimation {
                    duration: Motion.duration(Tokens.dur3)
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Tokens.easePanelResize
                }
            }
            elevation: 2
            radius: Tokens.radiusLg
            glass: true
            arrival: motion.value
            origin: Qt.point(1, 0)
            clip: true
            enabled: root.open
            transform: Translate { y: -Math.round(Tokens.spacing4 * (1 - motion.value)) }

            focus: true
            Keys.onEscapePressed: root.open = false

            ColumnLayout {
                id: panelLayout
                anchors.fill: parent
                anchors.margins: Tokens.spacing4
                spacing: Tokens.spacing3

                RowLayout {
                    id: header
                    Layout.fillWidth: true
                    Layout.minimumHeight: Tokens.spacing6
                    Layout.bottomMargin: Tokens.spacing2

                    Button {
                        // Notifications are their own menu, opened by the bell.
                        visible: root.contextual && root.view !== "notifications"
                        glyph: "\u{f0141}"
                        quiet: true
                        accessibleName: "Voltar às configurações rápidas"
                        onClicked: root.view = "all"
                    }

                    Text {
                        visible: root.contextual
                        renderType: Text.CurveRendering
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        text: root.viewTitle
                        elide: Text.ElideRight
                        font.family: Tokens.fontTitle
                        font.pixelSize: Tokens.text2xl
                        font.weight: Tokens.weightMedium
                        font.letterSpacing: -0.8
                        color: Tokens.text
                    }

                    // The overview opens on the person, not on a title.
                    Avatar {
                        visible: !root.contextual
                        size: 44
                        photo: User.photo
                        name: User.name
                        revision: User.revision
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.openSettings("about")
                        }
                    }
                    ColumnLayout {
                        visible: !root.contextual
                        Layout.fillWidth: true
                        Layout.leftMargin: Tokens.spacing1h
                        spacing: 1
                        Text {
                            Layout.fillWidth: true
                            renderType: Text.CurveRendering
                            textFormat: Text.PlainText
                            text: User.name
                            elide: Text.ElideRight
                            font.family: Tokens.fontTitle
                            font.pixelSize: Tokens.textXl
                            font.weight: Tokens.weightMedium
                            font.letterSpacing: -0.4
                            color: Tokens.text
                        }
                        Text {
                            Layout.fillWidth: true
                            renderType: Text.CurveRendering
                            textFormat: Text.PlainText
                            text: SysInfo.uptime === "" ? User.host : "Ligado há " + SysInfo.uptime
                            elide: Text.ElideRight
                            font.family: Tokens.fontUi
                            font.pixelSize: Tokens.textXs
                            color: Tokens.muted
                        }
                    }
                    Button {
                        visible: !root.contextual
                        quiet: true
                        glyph: "\u{f033e}"
                        accessibleName: "Bloquear a tela"
                        onClicked: { root.open = false; root.session?.runAction("lock"); }
                    }
                    Button {
                        visible: !root.contextual
                        quiet: true
                        glyph: "\u{f04b2}"
                        accessibleName: "Suspender"
                        onClicked: { root.open = false; root.session?.runAction("suspend"); }
                    }
                    Button {
                        visible: !root.contextual
                        glyph: "\u{f0425}"
                        accessibleName: "Desligar, reiniciar ou sair"
                        onClicked: { root.open = false; if (root.session) root.session.open = true; }
                    }

                    Button {
                        visible: root.contextual
                        quiet: true
                        glyph: "\u{f0493}"
                        accessibleName: "Abrir " + root.viewTitle + " nas configurações"
                        onClicked: root.openSettings(["wifi", "bluetooth", "audio", "notifications"].includes(root.view)
                            ? root.view : "")
                    }
                    Button {
                        visible: root.contextual
                        quiet: true
                        glyph: "\u{f0156}"
                        accessibleName: "Fechar"
                        onClicked: root.open = false
                    }
                }

                Turn { id: turn }
                Flickable {
                    id: viewport
                    layer.enabled: turn.active
                    layer.effect: Dissolve { reveal: turn.value; from: turn.origin }
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.minimumHeight: 0
                    contentWidth: width
                    contentHeight: column.implicitHeight
                    flickableDirection: Flickable.VerticalFlick
                    boundsBehavior: Flickable.StopAtBounds
                    clip: true

                    Controls.ScrollBar.vertical: Controls.ScrollBar {
                        id: scrollBar
                        policy: win.overflowing ? Controls.ScrollBar.AlwaysOn
                            : Controls.ScrollBar.AlwaysOff
                        width: 6
                        padding: 1
                        background: Item {}
                        contentItem: Rectangle {
                            radius: 2
                            color: Qt.alpha(Tokens.text, scrollBar.active ? 0.55 : 0.30)
                        }
                    }

                    Connections {
                        target: viewport.Window.window
                        function onActiveFocusItemChanged() {
                            if (!root.open) return;
                            const item = target?.activeFocusItem;
                            for (let ancestor = item; ancestor; ancestor = ancestor.parent) {
                                if (ancestor !== column) continue;
                                const top = item.mapToItem(column, 0, 0).y;
                                const bottom = top + item.height;
                                const next = Math.min(top, Math.max(viewport.contentY, bottom - viewport.height));
                                viewport.contentY = Math.max(0, Math.min(next, viewport.contentHeight - viewport.height));
                                break;
                            }
                        }
                    }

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
                        spacing: Tokens.spacing3

                        GridLayout {
                            Layout.fillWidth: true
                            visible: root.view === "all"
                            columns: win.implicitWidth >= 390 ? 2 : 1
                            rowSpacing: Tokens.spacing3
                            columnSpacing: Tokens.spacing3

                            QuickControl {
                                opacity: motion.cascade.at(0)
                                transform: Translate { y: motion.cascade.offset(0) }
                                Layout.preferredHeight: win.implicitWidth < 390 ? 56 : implicitHeight
                                label: root.wiredOnly ? "Internet" : "Wi-Fi"
                                status: root.wiredOnly ? (Services.Network.offline ? Services.Network.offlineReason : "Por cabo")
                                    : !root.wifiDevice ? "Sem adaptador"
                                    : !Services.Network.hardwareEnabled ? "Bloqueado"
                                    : !Services.Network.enabled ? "Desativado"
                                    : root.wifiNetwork?.name ?? "Disponível"
                                glyph: root.wiredOnly ? (Services.Network.offline ? "\u{f0a8e}" : "\u{f059f}") : selected ? "\u{f05a9}" : "\u{f05aa}"
                                selected: (root.wiredOnly && !Services.Network.offline) || (!!root.wifiDevice
                                    && Services.Network.enabled && Services.Network.hardwareEnabled)
                                canToggle: !!root.wifiDevice && Services.Network.hardwareEnabled
                                    && !Services.Network.busy
                                onToggled: Services.Network.setEnabled(!Services.Network.enabled)
                                onDetailsRequested: root.view = "wifi"
                            }

                            QuickControl {
                                opacity: motion.cascade.at(1)
                                transform: Translate { y: motion.cascade.offset(1) }
                                Layout.preferredHeight: win.implicitWidth < 390 ? 56 : implicitHeight
                                label: "Bluetooth"
                                status: !root.bluetoothAdapter ? "Sem adaptador"
                                    : !selected ? "Desativado"
                                    : root.bluetoothConnected === 0 ? "Disponível"
                                    : root.bluetoothConnected === 1 ? "1 dispositivo"
                                    : root.bluetoothConnected + " dispositivos"
                                glyph: "\u{f00af}"
                                selected: root.bluetoothAdapter?.enabled ?? false
                                canToggle: !!root.bluetoothAdapter && !BluetoothService.busy
                                onToggled: BluetoothService.setEnabled(!selected)
                                onDetailsRequested: root.view = "bluetooth"
                            }

                            QuickControl {
                                opacity: motion.cascade.at(2)
                                transform: Translate { y: motion.cascade.offset(2) }
                                Layout.preferredHeight: win.implicitWidth < 390 ? 56 : implicitHeight
                                visible: nightLight.available
                                label: "Luz noturna"
                                status: selected ? "Ligada" : "Desligada"
                                glyph: "\u{f0594}"
                                selected: nightLight.state === "on"
                                canToggle: true
                                onToggled: nightLight.toggle(!selected)
                                onDetailsRequested: root.openSettings("appearance")
                            }

                            QuickControl {
                                opacity: motion.cascade.at(3)
                                transform: Translate { y: motion.cascade.offset(3) }
                                Layout.preferredHeight: win.implicitWidth < 390 ? 56 : implicitHeight
                                // An odd tile takes the row instead of leaving a hole.
                                Layout.columnSpan: nightLight.available || win.implicitWidth < 390 ? 1 : 2
                                label: "Modo calmo"
                                status: CalmMode.reason === "battery" ? "Bateria baixa" : selected ? "Ligado" : "Desligado"
                                glyph: "\u{f032a}"
                                selected: CalmMode.active
                                canToggle: true
                                onToggled: CalmMode.toggleManual()
                                onDetailsRequested: root.openSettings("notifications")
                            }
                        }

                        Text {
                            opacity: motion.cascade.at(4)
                            transform: Translate { y: motion.cascade.offset(4) }
                            renderType: Text.CurveRendering
                            Layout.fillWidth: true
                            visible: root.view === "all" && text !== ""
                            text: Services.Network.error || BluetoothService.error
                            textFormat: Text.PlainText
                            wrapMode: Text.WordWrap
                            color: Tokens.warning
                            font.family: Tokens.fontUi
                            font.pixelSize: Tokens.textXs
                        }

                        Rectangle {
                            opacity: motion.cascade.at(5)
                            transform: Translate { y: motion.cascade.offset(5) }
                            Layout.fillWidth: true
                            Layout.topMargin: Tokens.spacing1
                            visible: root.view === "all"
                            implicitHeight: audioControls.implicitHeight + Tokens.spacing2
                            radius: Tokens.radiusMd
                            color: Tokens.card

                            ColumnLayout {
                                id: audioControls
                                anchors.fill: parent
                                anchors.bottomMargin: root.volumeReady ? Tokens.spacing2 : 0
                                spacing: 0

                                QuickControl {
                                    embedded: true
                                    label: "Som"
                                    status: root.volume?.muted ? "Silenciado"
                                        : Pipewire.defaultAudioSink?.description
                                            || Pipewire.defaultAudioSink?.nickname || "Sem saída disponível"
                                    glyph: root.volume?.muted ? "\u{f075f}" : "\u{f057e}"
                                    selected: root.volumeReady && !root.volume.muted
                                    toggleName: "Silenciar saída de áudio"
                                    canToggle: root.volumeReady
                                    onToggled: root.volume.muted = !root.volume.muted
                                    onDetailsRequested: root.view = "audio"
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    Layout.leftMargin: Tokens.spacing3
                                    Layout.rightMargin: Tokens.spacing3
                                    visible: root.volumeReady
                                    spacing: Tokens.spacing3

                                    AudioSlider {
                                        id: mainVolume
                                        Layout.fillWidth: true
                                        accessibleName: "Volume de saída"
                                        maximum: 1.0
                                        node: Pipewire.defaultAudioSink
                                    }
                                    Text {
                                        renderType: Text.CurveRendering
                                        Layout.preferredWidth: 44
                                        horizontalAlignment: Text.AlignRight
                                        text: root.volumeReady ? Math.round(mainVolume.value) + "%" : ""
                                        color: Tokens.text
                                        font.family: Tokens.fontUi
                                        font.pixelSize: Tokens.textSm
                                        font.weight: Tokens.weightSemibold
                                    }
                                }
                            }
                        }

                        BrightnessSection {
                            opacity: motion.cascade.at(6)
                            transform: Translate { y: motion.cascade.offset(6) }
                            Layout.fillWidth: true
                            visible: root.view === "all" && (Brightness.available || Brightness.ddcAvailable)
                        }

                        WifiSection {
                            opacity: motion.cascade.at(0)
                            transform: Translate { y: motion.cascade.offset(0) }
                            active: root.open && root.view === "wifi"
                            Layout.fillWidth: true
                            visible: root.view === "wifi"
                            showHeader: false
                        }
                        BluetoothSection {
                            opacity: motion.cascade.at(0)
                            transform: Translate { y: motion.cascade.offset(0) }
                            active: root.open && root.view === "bluetooth"
                            Layout.fillWidth: true
                            visible: root.view === "bluetooth"
                            showHeader: false
                        }
                        AudioSection {
                            opacity: motion.cascade.at(0)
                            transform: Translate { y: motion.cascade.offset(0) }
                            active: root.open
                            Layout.fillWidth: true
                            visible: root.view === "audio"
                            showHeader: false
                        }
                        NightLightSection {
                            opacity: motion.cascade.at(1)
                            transform: Translate { y: motion.cascade.offset(1) }
                            id: nightLight
                            Layout.fillWidth: true
                            visible: root.view === "tools"
                        }
                        PowerProfileSection {
                            opacity: motion.cascade.at(1)
                            transform: Translate { y: motion.cascade.offset(1) }
                            Layout.fillWidth: true
                            visible: root.view === "tools"
                        }
                        ClipboardSection {
                            opacity: motion.cascade.at(1)
                            transform: Translate { y: motion.cascade.offset(1) }
                            Layout.fillWidth: true
                            visible: root.view === "tools"
                        }
                        NotificationSection {
                            opacity: motion.cascade.at(0)
                            transform: Translate { y: motion.cascade.offset(0) }
                            Layout.fillWidth: true
                            notifications: root.notifications
                            visible: root.view === "notifications"
                            showHeader: false
                        }
                        AccentSection {
                            opacity: motion.cascade.at(1)
                            transform: Translate { y: motion.cascade.offset(1) }
                            Layout.fillWidth: true
                            visible: root.view === "tools"
                        }

                        BatteryCard {
                            opacity: motion.cascade.at(7)
                            transform: Translate { y: motion.cascade.offset(7) }
                            Layout.fillWidth: true
                            visible: root.view === "all" && (battery?.isLaptopBattery ?? false)
                        }
                        SystemCard {
                            opacity: motion.cascade.at(8)
                            transform: Translate { y: motion.cascade.offset(8) }
                            Layout.fillWidth: true
                            visible: root.view === "all"
                            watching: root.open && root.view === "all"
                        }
                        Rectangle {
                            opacity: motion.cascade.at(9)
                            transform: Translate { y: motion.cascade.offset(9) }
                            Layout.fillWidth: true
                            visible: root.view === "all" && Players.current !== null
                            implicitHeight: nowPlaying.implicitHeight + Tokens.spacing3 * 2
                            radius: Tokens.radiusMd
                            color: Tokens.card
                            NowPlaying {
                                id: nowPlaying
                                anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
                                anchors.margins: Tokens.spacing3
                                watching: root.open && root.view === "all"
                                onRaised: root.open = false
                            }
                        }

                        Rectangle {
                            opacity: motion.cascade.at(10)
                            transform: Translate { y: motion.cascade.offset(10) }
                            Layout.fillWidth: true
                            Layout.topMargin: Tokens.spacing1
                            visible: root.view === "all"
                            implicitHeight: 1
                            color: Qt.alpha(Tokens.text, 0.10)
                        }

                        GridLayout {
                            opacity: motion.cascade.at(11)
                            transform: Translate { y: motion.cascade.offset(11) }
                            Layout.fillWidth: true
                            visible: root.view === "all"
                            columns: win.implicitWidth >= 440 ? 4 : 2
                            uniformCellWidths: true
                            rowSpacing: Tokens.spacing1
                            columnSpacing: Tokens.spacing1

                            Button {
                                Layout.fillWidth: true
                                quiet: true
                                glyph: "\u{f02e9}"
                                text: "Wallpaper"
                                accessibleName: "Papéis de parede"
                                onClicked: {
                                    root.open = false;
                                    root.wallpapers.open = true;
                                }
                            }
                            Button {
                                Layout.fillWidth: true
                                quiet: true
                                glyph: "\u{f024b}"
                                text: "Arquivos"
                                onClicked: {
                                    root.open = false;
                                    root.appLauncher?.openFiles();
                                }
                            }
                            Button {
                                Layout.fillWidth: true
                                quiet: true
                                glyph: "\u{f0493}"
                                text: "Ajustes"
                                accessibleName: "Abrir configurações"
                                onClicked: root.openSettings("")
                            }
                            Button {
                                Layout.fillWidth: true
                                quiet: true
                                glyph: "\u{f01d8}"
                                text: "Mais"
                                accessibleName: "Mais controles"
                                onClicked: root.view = "tools"
                            }
                        }

                        LinkRow {
                            opacity: motion.cascade.at(1)
                            transform: Translate { y: motion.cascade.offset(1) }
                            Layout.fillWidth: true
                            visible: root.view === "tools"
                            text: "Atalhos de teclado…"
                            onClicked: {
                                root.open = false;
                                root.cheatsheet.open = true;
                            }
                        }

                        LinkRow {
                            opacity: motion.cascade.at(1)
                            transform: Translate { y: motion.cascade.offset(1) }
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
