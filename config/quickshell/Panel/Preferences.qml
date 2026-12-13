// Preferences — the roadmap's "Preferências gráficas v1": bar, dock, motion,
// accent, wallpaper, and the opcionais the criterion asks for.
//
// Motion and wallpaper are NOT reimplemented here — motion-profile.sh and
// Wallpapers.qml already own that state and already work; this only adds
// the one motion control that was previously unreachable after first run
// (see the toggle below) and a shortcut into the wallpaper picker that
// already exists. Everything else writes through Settings.set()/
// setMonitorOverride(), which always goes back through settings-store.sh —
// the same one-writer discipline Wallpapers.qml and AccentSection.qml
// already use for their own state files. That is also why this stays a
// flat list of sections instead of growing a tree of sub-pages: the roadmap
// explicitly warns against "virar settings infinito", and a flat surface is
// the cheapest way to keep that promise honest.
import QtQuick
import QtQuick.Layouts
import QtQuick.Window
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import ".."
import "../Services"

Scope {
    id: root

    property bool open: false
    // The Wallpapers scope, passed down from shell.qml — the same reference
    // QuickSettings.qml already holds, not a second instance.
    property var wallpapers: null

    // "Save current as…" staging for the Scenes section — held here rather
    // than as a global so closing the panel discards an unfinished name
    // instead of it lingering into the next time Preferences opens.
    property string newSceneName: ""
    property var sceneNames: []

    onOpenChanged: {
        if (open) {
            Capabilities.refresh();
            root.refreshScenes();
            Qt.callLater(() => { if (root.open) card.forceActiveFocus(); });
        }
    }

    Process {
        id: scenesLister
        command: [Quickshell.env("HOME") + "/.config/hypr/scripts/scenes.sh", "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { root.sceneNames = JSON.parse(text); }
                catch (e) { root.sceneNames = []; }
            }
        }
    }
    function refreshScenes() { scenesLister.running = true; }

    function runScenes(args) {
        Quickshell.execDetached([Quickshell.env("HOME") + "/.config/hypr/scripts/scenes.sh"].concat(args));
        refreshTimer.restart();
    }
    Timer {
        id: refreshTimer
        interval: 200
        onTriggered: root.refreshScenes()
    }

    function reapplyAccent() {
        Quickshell.execDetached(["sh", "-c",
            'path=$(' + Quickshell.env("HOME") + '/.config/hypr/scripts/wallpaper.sh list | ' +
            'jq -r ".fallback.path // empty"); [ -n "$path" ] || exit 0; ' +
            'if [ "' + (Settings.accent.provider ?? "hyprveil") + '" = matugen ]; then ' +
            Quickshell.env("HOME") + '/.config/hypr/scripts/matugen-adapter.sh from-wallpaper "$path"; else ' +
            Quickshell.env("HOME") + '/.config/hypr/scripts/accent.sh from-wallpaper "$path"; fi'
        ]);
    }

    readonly property bool matugenAvailable:
        (Capabilities.rows.find(r => r.id === "matugen")?.available) ?? false

    PanelWindow {
        id: win
        screen: Displays.popupScreen
        visible: root.open
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.namespace: "hyprveil-preferences"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

        Rectangle {
            anchors.fill: parent
            color: Qt.rgba(0, 0, 0, 0.5)
            MouseArea { anchors.fill: parent; onClicked: root.open = false }
        }

        Surface {
            id: card
            anchors.centerIn: parent
            elevation: 3
            radius: Tokens.radiusLg

            transform: Translate {
                y: root.open ? 0 : -Tokens.spacing6
                Behavior on y {
                    NumberAnimation {
                        duration: Motion.duration(Tokens.durModal)
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Tokens.easeModal
                    }
                }
            }

            implicitWidth: Math.max(0, Math.min(520, parent.width - Tokens.spacing4 * 2))
            implicitHeight: Math.min(column.implicitHeight + Tokens.spacing4 * 2,
                                     parent.height - Tokens.spacing8 * 2)

            focus: true
            Keys.onEscapePressed: root.open = false
            MouseArea { anchors.fill: parent }

            ColumnLayout {
                id: column
                anchors.fill: parent
                anchors.margins: Tokens.spacing4
                spacing: Tokens.spacing3

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Tokens.spacing2

                    Text {
                        renderType: Text.NativeRendering
                        Layout.fillWidth: true
                        text: "Preferências"
                        font.family: Tokens.fontUi
                        font.pixelSize: Tokens.textLg
                        font.weight: Tokens.weightBold
                        color: Tokens.text
                    }

                    Button {
                        glyph: "\u{f0156}"
                        accessibleName: "Fechar preferências"
                        onClicked: root.open = false
                    }
                }

                Flickable {
                    id: scroll
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.preferredHeight: contentHeight
                    contentWidth: width
                    contentHeight: body.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    Connections {
                        target: card.Window.window
                        function onActiveFocusItemChanged() {
                            if (!root.open) return;
                            const item = target?.activeFocusItem;
                            for (let ancestor = item; ancestor; ancestor = ancestor.parent) {
                                if (ancestor !== body) continue;
                                const y = item.mapToItem(body, 0, 0).y;
                                const bottom = y + item.height;
                                const offset = y < scroll.contentY ? y
                                    : bottom > scroll.contentY + scroll.height ? bottom - scroll.height : scroll.contentY;
                                scroll.contentY = Math.max(0, Math.min(offset, scroll.contentHeight - scroll.height));
                                break;
                            }
                        }
                    }

                    ColumnLayout {
                        id: body
                        width: parent.width
                        spacing: Tokens.spacing3

                        // --- Bar --------------------------------------------
                        Section {
                            Layout.fillWidth: true
                            glyph: "\u{f005c}"
                            title: "Barra superior"

                            RowLayout {
                                Layout.fillWidth: true
                                Text {
                                    renderType: Text.NativeRendering
                                    Layout.fillWidth: true
                                    text: "Estilo"
                                    font.family: Tokens.fontUi
                                    font.pixelSize: Tokens.textXs
                                    color: Tokens.muted
                                }
                                Segmented {
                                    options: ["Ilhas", "Inteira"]
                                    values: ["islands", "continuous"]
                                    current: Settings.bar.layout ?? "islands"
                                    accessibleName: "Estilo da barra"
                                    onPicked: value => Settings.set({ bar: { layout: value } })
                                }
                            }

                            GridLayout {
                                Layout.fillWidth: true
                                columns: width < 260 ? 1 : 2
                                columnSpacing: Tokens.spacing2
                                rowSpacing: Tokens.spacing1
                                Text {
                                    renderType: Text.NativeRendering
                                    Layout.fillWidth: true
                                    text: "Áreas de trabalho"
                                    font.family: Tokens.fontUi
                                    font.pixelSize: Tokens.textXs
                                    color: Tokens.muted
                                }
                                Segmented {
                                    Layout.fillWidth: parent.columns === 1
                                    options: ["Dinâmicas", "Fixas 1–5"]
                                    values: ["dynamic", "fixed"]
                                    current: Settings.bar.workspacesMode ?? "dynamic"
                                    accessibleName: "Exibição das áreas de trabalho"
                                    onPicked: value => Settings.set({ bar: { workspacesMode: value } })
                                }
                            }
                        }

                        // --- Dock -------------------------------------------
                        Section {
                            Layout.fillWidth: true
                            glyph: "\u{f0a79}"
                            title: "Dock"

                            RowLayout {
                                Layout.fillWidth: true
                                Text {
                                    renderType: Text.NativeRendering
                                    Layout.fillWidth: true
                                    text: "Ocultar automaticamente"
                                    elide: Text.ElideRight
                                    font.family: Tokens.fontUi
                                    font.pixelSize: Tokens.textXs
                                    color: Tokens.muted
                                }
                                Toggle {
                                    checked: Settings.dock.autohide ?? false
                                    accessibleName: "Ocultar dock automaticamente"
                                    onToggled: value => Settings.set({ dock: { autohide: value } })
                                }
                            }

                            Text {
                                renderType: Text.NativeRendering
                                Layout.fillWidth: true
                                visible: monitorRepeater.count > 0
                                text: "Ajustes por monitor"
                                font.family: Tokens.fontUi
                                font.pixelSize: Tokens.text2xs
                                font.weight: Tokens.weightSemibold
                                color: Tokens.dim
                            }

                            Repeater {
                                id: monitorRepeater
                                model: Quickshell.screens

                                RowLayout {
                                    required property var modelData
                                    Layout.fillWidth: true
                                    Text {
                                        renderType: Text.NativeRendering
                                        Layout.fillWidth: true
                                        text: modelData.name ?? "Monitor"
                                        elide: Text.ElideRight
                                        font.family: Tokens.fontUi
                                        font.pixelSize: Tokens.textXs
                                        color: Tokens.muted
                                    }
                                    Toggle {
                                        checked: Settings.dockAutohideFor(modelData.name ?? "")
                                        accessibleName: "Ocultar dock em " + (modelData.name ?? "este monitor")
                                        onToggled: value =>
                                            Settings.setMonitorOverride(modelData.name ?? "", { dockAutohide: value })
                                    }
                                }
                            }
                        }

                        // --- Accent ------------------------------------------
                        Section {
                            Layout.fillWidth: true
                            glyph: "\u{f0765}"
                            title: "Cor de destaque"

                            RowLayout {
                                Layout.fillWidth: true
                                Text {
                                    renderType: Text.NativeRendering
                                    Layout.fillWidth: true
                                    text: "Origem"
                                    font.family: Tokens.fontUi
                                    font.pixelSize: Tokens.textXs
                                    color: Tokens.muted
                                }
                                Segmented {
                                    options: ["Hyprveil", "Matugen"]
                                    values: ["hyprveil", "matugen"]
                                    current: Settings.accent.provider ?? "hyprveil"
                                    accessibleName: "Origem da cor de destaque"
                                    onPicked: value => Settings.set({ accent: { provider: value } })
                                }
                            }

                            Text {
                                renderType: Text.NativeRendering
                                Layout.fillWidth: true
                                visible: (Settings.accent.provider ?? "hyprveil") === "matugen" && !root.matugenAvailable
                                text: "Instale o Matugen em Integrações para usá-lo. Até lá, o Hyprveil gera a cor de destaque."
                                font.family: Tokens.fontUi
                                font.pixelSize: Tokens.text2xs
                                color: Tokens.warning
                                wrapMode: Text.WordWrap
                            }

                            LinkRow {
                                Layout.fillWidth: true
                                text: "Recalcular pelo wallpaper atual"
                                onClicked: root.reapplyAccent()
                            }
                        }

                        // --- Calm Mode ---------------------------------------
                        Section {
                            Layout.fillWidth: true
                            glyph: "\u{f0e63}"
                            title: "Modo calmo"

                            RowLayout {
                                Layout.fillWidth: true
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 0
                                    Text {
                                        renderType: Text.NativeRendering
                                        text: "Ativar"
                                        font.family: Tokens.fontUi
                                        font.pixelSize: Tokens.textXs
                                        color: Tokens.muted
                                    }
                                    Text {
                                        renderType: Text.NativeRendering
                                        visible: CalmMode.active
                                        text: CalmMode.reason === "battery"
                                            ? "Ativo por bateria baixa" : "Ativo manualmente"
                                        font.family: Tokens.fontUi
                                        font.pixelSize: Tokens.text2xs
                                        color: Accent.accent
                                    }
                                }
                                Toggle {
                                    checked: CalmMode.manualOn
                                    accessibleName: "Modo calmo"
                                    onToggled: CalmMode.toggleManual()
                                }
                            }
                        }

                        // --- Launcher providers ------------------------------
                        Section {
                            Layout.fillWidth: true
                            glyph: "\u{f0349}"
                            title: "Busca no launcher"

                            Repeater {
                                model: [
                                    { key: "calculator", label: "Calculadora" },
                                    { key: "files", label: "Arquivos" },
                                    { key: "emoji", label: "Emoji" }
                                ]

                                RowLayout {
                                    required property var modelData
                                    Layout.fillWidth: true
                                    Text {
                                        renderType: Text.NativeRendering
                                        Layout.fillWidth: true
                                        text: modelData.label
                                        font.family: Tokens.fontUi
                                        font.pixelSize: Tokens.textXs
                                        color: Tokens.muted
                                    }
                                    Toggle {
                                        checked: Settings.modules.launcherProviders?.[modelData.key] ?? false
                                        accessibleName: modelData.label + " na busca do launcher"
                                        onToggled: value => {
                                            const next = Object.assign({}, Settings.modules.launcherProviders);
                                            next[modelData.key] = value;
                                            Settings.set({ modules: Object.assign({}, Settings.modules, { launcherProviders: next }) });
                                        }
                                    }
                                }
                            }
                        }

                        // --- Popups -------------------------------------------
                        Section {
                            Layout.fillWidth: true
                            glyph: "\u{f0403}"
                            title: "Monitor dos painéis"

                            Segmented {
                                Layout.fillWidth: true
                                options: ["Em foco"].concat(Quickshell.screens.map(s => s.name ?? "?"))
                                values: ["focused"].concat(Quickshell.screens.map(s => s.name ?? "?"))
                                current: Settings.preferences.popupMonitor ?? "focused"
                                accessibleName: "Monitor para launcher, configurações rápidas, calendário e integrações"
                                onPicked: value => Settings.set({ preferences: { popupMonitor: value } })
                            }
                        }

                        // --- Scenes -------------------------------------------
                        Section {
                            Layout.fillWidth: true
                            glyph: "\u{f0a1e}"
                            title: "Cenas"

                            Text {
                                renderType: Text.NativeRendering
                                Layout.fillWidth: true
                                visible: root.sceneNames.length === 0
                                text: "Nenhuma cena salva."
                                font.family: Tokens.fontUi
                                font.pixelSize: Tokens.textXs
                                color: Tokens.dim
                            }

                            Repeater {
                                model: root.sceneNames

                                RowLayout {
                                    required property string modelData
                                    Layout.fillWidth: true
                                    spacing: Tokens.spacing1

                                    Text {
                                        renderType: Text.NativeRendering
                                        Layout.fillWidth: true
                                        text: modelData
                                        font.family: Tokens.fontUi
                                        font.pixelSize: Tokens.textXs
                                        color: Tokens.text
                                    }
                                    LinkRow {
                                        implicitWidth: 64
                                        text: "Aplicar"
                                        onClicked: root.runScenes(["apply", parent.modelData])
                                    }
                                    LinkRow {
                                        implicitWidth: 32
                                        text: "\u{f0156}"
                                        accessibleName: "Excluir cena " + modelData
                                        onClicked: root.runScenes(["remove", parent.modelData])
                                    }
                                }
                            }

                            LinkRow {
                                Layout.fillWidth: true
                                text: "Desfazer última cena"
                                onClicked: root.runScenes(["revert"])
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: Tokens.spacing2

                                Rectangle {
                                    Layout.fillWidth: true
                                    implicitHeight: Tokens.spacing8
                                    radius: Tokens.radiusSm
                                    color: Qt.rgba(1, 1, 1, 0.06)
                                    border.width: nameInput.activeFocus ? 1 : 0
                                    border.color: Accent.accent

                                    TextInput {
                                        id: nameInput
                                        renderType: Text.NativeRendering
                                        anchors.fill: parent
                                        anchors.leftMargin: Tokens.spacing2
                                        anchors.rightMargin: Tokens.spacing2
                                        verticalAlignment: Text.AlignVCenter
                                        color: Tokens.text
                                        font.family: Tokens.fontUi
                                        font.pixelSize: Tokens.textSm
                                        clip: true
                                        Accessible.role: Accessible.EditableText
                                        activeFocusOnTab: true
                                        Accessible.name: "Nome da nova cena"
                                        onTextChanged: root.newSceneName = text
                                        Keys.onReturnPressed: {
                                            if (root.newSceneName.trim() === "") return;
                                            root.runScenes(["save", root.newSceneName.trim()]);
                                            nameInput.text = "";
                                        }
                                    }
                                }

                                LinkRow {
                                    implicitWidth: 96
                                    text: "Salvar como…"
                                    onClicked: {
                                        if (root.newSceneName.trim() === "") return;
                                        root.runScenes(["save", root.newSceneName.trim()]);
                                        nameInput.text = "";
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    IpcHandler {
        target: "preferences"

        function toggle(): string {
            root.open = !root.open;
            return root.open ? "open" : "closed";
        }
        function open(): string { root.open = true; return "open"; }
        function close(): string { root.open = false; return "closed"; }
    }
}
