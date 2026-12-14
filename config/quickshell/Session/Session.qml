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

    readonly property var actions: [
        { id: "lock", label: "Bloquear", glyph: "\u{f033e}", confirm: false,
          run: () => Quickshell.execDetached([Quickshell.env("HOME") + "/.config/hypr/scripts/lock.sh"]) },
        { id: "suspend", label: "Suspender", glyph: "\u{f04b2}", confirm: false,
          run: () => Quickshell.execDetached(["systemctl", "suspend"]) },
        { id: "logout", label: "Sair da sessão", glyph: "\u{f0343}", confirm: true,
          run: () => Hyprland.dispatch("exit") },
        { id: "reboot", label: "Reiniciar", glyph: "\u{f0453}", confirm: true,
          run: () => Quickshell.execDetached(["systemctl", "reboot"]) },
        { id: "shutdown", label: "Desligar", glyph: "\u{f0425}", confirm: true,
          run: () => Quickshell.execDetached(["systemctl", "poweroff"]) }
    ]

    onOpenChanged: {
        if (open) {
            root.selected = 0;
            root.confirming = -1;
            Qt.callLater(() => { if (root.open) card.forceActiveFocus(); });
        }
    }

    function choose(index) {
        const action = root.actions[index];
        if (!action) return;
        if (action.confirm) {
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
        visible: root.open
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.namespace: "hyprveil-session"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

        Rectangle {
            anchors.fill: parent
            color: Qt.rgba(0, 0, 0, 0.5)
            MouseArea { anchors.fill: parent; onClicked: root.back() }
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

            implicitWidth: Math.max(0, Math.min(496, parent.width - Tokens.spacing4 * 2))
            implicitHeight: column.implicitHeight + Tokens.spacing4 * 2

            focus: true
            Keys.onEscapePressed: root.back()
            Keys.onLeftPressed: if (root.confirming < 0) root.select(root.selected - 1)
            Keys.onRightPressed: if (root.confirming < 0) root.select(root.selected + 1)
            Keys.onUpPressed: if (root.confirming < 0) root.select(root.selected - actionGrid.columns)
            Keys.onDownPressed: if (root.confirming < 0) root.select(root.selected + actionGrid.columns)
            Keys.onReturnPressed: if (root.confirming < 0) root.choose(root.selected)
            MouseArea { anchors.fill: parent }

            ColumnLayout {
                id: column
                anchors.fill: parent
                anchors.margins: Tokens.spacing4
                spacing: Tokens.spacing3

                // --- Picker --------------------------------------------
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: Tokens.spacing3
                    visible: root.confirming < 0

                    Text {
                        renderType: Text.NativeRendering
                        Layout.fillWidth: true
                        text: "Sessão"
                        font.family: Tokens.fontUi
                        font.pixelSize: Tokens.textLg
                        font.weight: Tokens.weightBold
                        color: Tokens.text
                        horizontalAlignment: Text.AlignHCenter
                    }

                    GridLayout {
                        id: actionGrid
                        Layout.fillWidth: true
                        columns: card.width >= 465 ? 5 : card.width >= 305 ? 3 : 2
                        rowSpacing: Tokens.spacing2
                        columnSpacing: Tokens.spacing2

                        Repeater {
                            id: actionTiles
                            model: root.actions

                            Rectangle {
                                required property var modelData
                                required property int index
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                Layout.columnSpan: actionGrid.columns === 2 && index === root.actions.length - 1 ? 2 : 1
                                implicitWidth: 78
                                implicitHeight: 72
                                radius: Tokens.radiusMd
                                antialiasing: true
                                activeFocusOnTab: true
                                onActiveFocusChanged: if (activeFocus) root.selected = index
                                color: root.selected === index ? Accent.accentSoft
                                    : actionMouse.containsMouse ? Tokens.stateHoverSurface : Tokens.surface
                                border.width: activeFocus ? 2 : root.selected === index ? 1 : 0
                                border.color: activeFocus ? Tokens.text : Accent.accent

                                Accessible.role: Accessible.Button
                                Accessible.name: modelData.label
                                Accessible.onPressAction: root.choose(index)
                                Keys.onReturnPressed: root.choose(index)
                                Keys.onSpacePressed: root.choose(index)

                                ColumnLayout {
                                    anchors.centerIn: parent
                                    width: Math.max(0, parent.width - Tokens.spacing2)
                                    spacing: Tokens.spacing1

                                    Glyph {
                                        Layout.alignment: Qt.AlignHCenter
                                        text: modelData.glyph
                                        size: Tokens.iconMd
                                        color: root.selected === index ? Accent.accent : Tokens.muted
                                    }
                                    Text {
                                        renderType: Text.NativeRendering
                                        Layout.fillWidth: true
                                        text: modelData.label
                                        horizontalAlignment: Text.AlignHCenter
                                        elide: Text.ElideRight
                                        font.family: Tokens.fontUi
                                        font.pixelSize: Tokens.text2xs
                                        font.weight: Tokens.weightMedium
                                        color: Tokens.text
                                    }
                                }

                                MouseArea {
                                    id: actionMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.choose(index)
                                }
                            }
                        }
                    }

                }

                // --- Confirmation ----------------------------------------
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: Tokens.spacing3
                    visible: root.confirming >= 0

                    Text {
                        renderType: Text.NativeRendering
                        Layout.fillWidth: true
                        text: (root.actions[root.confirming]?.label ?? "") + "?"
                        font.family: Tokens.fontUi
                        font.pixelSize: Tokens.textXl
                        font.weight: Tokens.weightBold
                        color: Tokens.text
                    }
                    Text {
                        Layout.fillWidth: true
                        text: "A sessão será encerrada. Salve seus arquivos antes de continuar."
                        wrapMode: Text.WordWrap
                        font.family: Tokens.fontUi
                        font.pixelSize: Tokens.textSm
                        color: Tokens.muted
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Tokens.spacing2
                        Item { Layout.fillWidth: true }
                        Controls.Button {
                            id: cancel
                            text: "Cancelar"
                            onClicked: root.back()
                        }
                        Controls.Button {
                            text: root.actions[root.confirming]?.label ?? ""
                            primary: true
                            onClicked: root.confirm()
                        }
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
