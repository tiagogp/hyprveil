// Native session/power modal — the roadmap's "Power/session nativo".
//
// wlogout drew a themed grid but, like Rofi before the launcher got one,
// shared no state, motion, or keyboard convention with the rest of the
// shell. This is that convention applied to the same five actions
// Launcher.qml's system-action rows already expose — the difference here is
// that THIS is the deliberate, always-confirmed entry point (SUPER+Escape,
// Ctrl+Alt+Delete): every action is a two-step press, Escape at either step
// backs out one level rather than exiting blind, and nothing destructive
// fires on a single Enter. wlogout remains bound as an explicit fallback
// (`$mod SHIFT, Escape` — see keybindings.conf) for the same reason Rofi
// stayed bound after the launcher shipped.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland
import ".."
import "../Services"
import "../Panel" as Controls

Scope {
    id: root

    property bool open: false
    property int selected: 0
    // -1 = choosing an action; >= 0 = confirming the action at that index.
    property int confirming: -1

    readonly property int windows: Hyprland.toplevels.values.length
    readonly property string losses: windows === 0 ? "Nenhuma janela aberta."
        : windows === 1 ? "1 janela aberta vai fechar. Salve o que precisar antes."
        : windows + " janelas abertas vão fechar. Salve o que precisar antes."

    readonly property var actions: [
        { id: "lock", label: "Bloquear", key: Qt.Key_B, glyph: "\u{f033e}",
          run: () => Quickshell.execDetached([Quickshell.env("HOME") + "/.config/hypr/scripts/lock.sh"]) },
        { id: "suspend", label: "Suspender", key: Qt.Key_S, glyph: "\u{f04b2}",
          run: () => Quickshell.execDetached([Quickshell.env("HOME") + "/.config/hypr/scripts/suspend.sh"]) },
        { id: "logout", label: "Sair", key: Qt.Key_A, glyph: "\u{f0343}", ask: "Sair da sessão?", verb: "Sair",
          run: () => Hyprland.dispatch("exit") },
        { id: "reboot", label: "Reiniciar", key: Qt.Key_R, glyph: "\u{f0453}", ask: "Reiniciar o computador?", verb: "Reiniciar",
          run: () => Quickshell.execDetached(["systemctl", "reboot"]) },
        { id: "shutdown", label: "Desligar", key: Qt.Key_D, glyph: "\u{f0425}", ask: "Desligar o computador?", verb: "Desligar",
          run: () => Quickshell.execDetached(["systemctl", "poweroff"]) }
    ]

    // For other surfaces' buttons. Anything that closes windows still asks.
    function runAction(id: string): void {
        const index = root.actions.findIndex(a => a.id === id);
        if (index < 0) return;
        if (root.actions[index].ask) root.open = true;
        root.choose(index);
    }

    onOpenChanged: {
        open ? SysInfo.watch() : SysInfo.unwatch();
        if (open) {
            root.selected = 0;
            root.confirming = -1;
            Qt.callLater(() => { if (root.open) card.forceActiveFocus(); });
        }
    }

    function choose(index) {
        const action = root.actions[index];
        if (!action) return;
        if (action.ask) {
            root.confirming = index;
            Qt.callLater(() => { if (root.open && root.confirming === index) cancel.forceActiveFocus(); });
        } else {
            action.run();
            root.open = false;
        }
    }

    function confirm() {
        const action = root.actions[root.confirming];
        if (!action) return;
        action.run();
        root.open = false;
    }

    // Escape backs out one level: from a confirmation to the picker, from
    // the picker closed entirely — never a silent no-op on the key that
    // exists specifically to let someone bail.
    function back() {
        if (root.confirming >= 0) {
            root.confirming = -1;
            Qt.callLater(() => { if (root.open && root.confirming < 0) root.select(root.selected); });
        } else root.open = false;
    }

    function select(index) {
        root.selected = Math.max(0, Math.min(root.actions.length - 1, index));
        actionTiles.itemAt(root.selected)?.forceActiveFocus();
    }

    PanelWindow {
        screen: Displays.popupScreen
        id: win
        visible: reveal.shown
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.namespace: "hyprveil-session"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: root.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        // A window on its way out must not swallow the next click.
        mask: root.open ? null : closing
        Region { id: closing }

        Reveal {
            id: reveal
            anchors.fill: parent
            open: root.open
            dim: 0.3
            card: card
            onDismissed: root.back()
        }

        ModalCard {
            id: card
            progress: reveal.value

            implicitWidth: Math.max(0, Math.min(720, parent.width - Tokens.spacing4 * 2))
            implicitHeight: column.implicitHeight + Tokens.spacing6 * 2

            focus: true
            Keys.onEscapePressed: root.back()
            Keys.onLeftPressed: if (root.confirming < 0) root.select(root.selected - 1)
            Keys.onRightPressed: if (root.confirming < 0) root.select(root.selected + 1)
            Keys.onUpPressed: if (root.confirming < 0) root.select(root.selected - actionGrid.columns)
            Keys.onDownPressed: if (root.confirming < 0) root.select(root.selected + actionGrid.columns)
            Keys.onReturnPressed: if (root.confirming < 0) root.choose(root.selected)
            Keys.onPressed: event => {
                const index = root.actions.findIndex(a => a.key === event.key);
                if (root.confirming >= 0 || index < 0 || event.modifiers !== Qt.NoModifier) return;
                root.selected = index;
                root.choose(index);
                event.accepted = true;
            }

            ColumnLayout {
                id: column
                anchors.fill: parent
                anchors.margins: Tokens.spacing6
                spacing: Tokens.spacing6

                // The header stays put between the two steps, so confirming
                // reads as the same dialog narrowing down.
                RowLayout {
                    Layout.fillWidth: true
                    spacing: Tokens.spacing4

                    Avatar {
                        visible: root.confirming < 0
                        size: 56
                        photo: User.photo
                        name: User.name
                        revision: User.revision
                    }
                    Rectangle {
                        visible: root.confirming >= 0
                        implicitWidth: 56
                        implicitHeight: 56
                        radius: Tokens.radiusMd
                        color: Accent.accentSoft
                        Glyph {
                            anchors.centerIn: parent
                            text: root.actions[root.confirming]?.glyph ?? ""
                            size: Tokens.iconLg
                            color: Accent.accentOnChrome
                        }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: Tokens.spacingHair
                        Text {
                            renderType: Text.CurveRendering
                            Layout.fillWidth: true
                            textFormat: Text.PlainText
                            text: root.actions[root.confirming]?.ask ?? User.name
                            elide: Text.ElideRight
                            font.family: Tokens.fontTitle
                            font.pixelSize: Tokens.text2xl
                            font.weight: Tokens.weightMedium
                            font.letterSpacing: -0.8
                            color: Tokens.text
                        }
                        Text {
                            renderType: Text.CurveRendering
                            Layout.fillWidth: true
                            text: root.confirming >= 0 ? root.losses
                                : SysInfo.uptime !== "" ? "Ligado há " + SysInfo.uptime : User.host
                            wrapMode: Text.WordWrap
                            font.family: Tokens.fontUi
                            font.pixelSize: Tokens.textSm
                            color: Tokens.muted
                        }
                    }
                }

                GridLayout {
                    id: actionGrid
                    visible: root.confirming < 0
                    Layout.fillWidth: true
                    uniformCellWidths: true
                    columns: card.width >= 465 ? 5 : card.width >= 305 ? 3 : 2
                    rowSpacing: Tokens.spacing2
                    columnSpacing: Tokens.spacing2

                    Repeater {
                        id: actionTiles
                        model: root.actions

                        Rectangle {
                            id: tile
                            required property var modelData
                            required property int index
                            readonly property bool current: root.selected === index
                            Layout.fillWidth: true
                            implicitHeight: 132
                            radius: Tokens.radiusMd
                            activeFocusOnTab: true
                            onActiveFocusChanged: if (activeFocus) root.selected = index
                            color: actionMouse.pressed ? Accent.accentSoft
                                : actionMouse.containsMouse ? Tokens.controlHover
                                : current ? Tokens.control : Tokens.card
                            border.width: current ? 2 : 0
                            border.color: Accent.accent
                            opacity: reveal.cascade.at(index + 1)
                            transform: Translate { y: reveal.cascade.offset(tile.index + 1) }
                            scale: actionMouse.pressed ? 0.94 : 1
                            Behavior on scale { NumberAnimation { duration: Motion.duration(Tokens.dur1); easing.type: Easing.OutCubic } }
                            Behavior on color { ColorAnimation { duration: Motion.duration(Tokens.dur2h) } }

                            Accessible.role: Accessible.Button
                            Accessible.name: modelData.label
                            Accessible.onPressAction: root.choose(index)
                            Keys.onReturnPressed: root.choose(index)
                            Keys.onSpacePressed: root.choose(index)

                            Column {
                                anchors.centerIn: parent
                                spacing: Tokens.spacing4
                                Glyph {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: tile.modelData.glyph
                                    size: Tokens.iconXl
                                    color: tile.current ? Accent.accentOnChrome : Tokens.text
                                }
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    renderType: Text.CurveRendering
                                    // The shortcut is the underlined letter, as in any menu.
                                    textFormat: Text.StyledText
                                    text: {
                                        const letter = String.fromCharCode(tile.modelData.key).toLowerCase();
                                        const at = tile.modelData.label.toLowerCase().indexOf(letter);
                                        const l = tile.modelData.label;
                                        return l.slice(0, at) + "<u>" + l[at] + "</u>" + l.slice(at + 1);
                                    }
                                    font.family: Tokens.fontTitle
                                    font.pixelSize: Tokens.textLg
                                    font.weight: Tokens.weightMedium
                                    color: Tokens.text
                                }
                            }
                            MouseArea {
                                id: actionMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onEntered: root.selected = tile.index
                                onClicked: root.choose(tile.index)
                            }
                        }
                    }
                }

                RowLayout {
                    visible: root.confirming >= 0
                    Layout.fillWidth: true
                    spacing: Tokens.spacing2
                    Item { Layout.fillWidth: true }
                    Controls.Button {
                        id: cancel
                        text: "Cancelar"
                        KeyNavigation.right: proceed
                        onClicked: root.back()
                    }
                    Controls.Button {
                        id: proceed
                        text: root.actions[root.confirming]?.verb ?? ""
                        primary: true
                        KeyNavigation.left: cancel
                        onClicked: root.confirm()
                    }
                }
            }
        }
    }

    IpcHandler {
        target: "session"

        function toggle(): string {
            root.open = !root.open;
            return root.open ? "open" : "closed";
        }
        function open(): string { root.open = true; return "open"; }
        function close(): string { root.open = false; return "closed"; }
    }
}
