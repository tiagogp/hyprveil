// "Sistema > Integrações" — the capability doctor, made visible.
//
// Every fallback this shell already has (missing backlight, missing
// hyprsunset, missing ddcutil, …) used to fail silently: the control simply
// did not appear. This is the same information, but askable — available,
// degraded, or missing, with the one command that fixes it, exactly the
// "estado de saúde visível" gap the roadmap describes.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import ".."
import "../Services"

Scope {
    id: root

    property bool open: false

    onOpenChanged: if (open) Capabilities.refresh()

    PanelWindow {
        screen: Displays.popupScreen
        id: win
        visible: reveal.shown
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.namespace: "hyprveil-integrations"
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
            card: dialog
            onDismissed: root.open = false
        }

        ModalCard {
            id: dialog
            progress: reveal.value

            implicitWidth: Math.min(460, parent.width - Tokens.spacing8 * 2)
            implicitHeight: Math.min(column.implicitHeight + Tokens.spacing4 * 2,
                                     parent.height - Tokens.spacing8 * 2)

            focus: true
            Keys.onEscapePressed: root.open = false

            ColumnLayout {
                id: column
                anchors.fill: parent
                anchors.margins: Tokens.spacing4
                spacing: Tokens.spacing3

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Tokens.spacing2

                    Text {
                        renderType: Text.CurveRendering
                        Layout.fillWidth: true
                        text: "Integrações"
                        font.family: Tokens.fontTitle
                        font.pixelSize: Tokens.textXl
                        font.weight: Tokens.weightMedium
                        font.letterSpacing: -0.4
                        color: Tokens.text
                    }

                    Text {
                        renderType: Text.CurveRendering
                        text: Capabilities.loading ? "Verificando…"
                            : `${Capabilities.availableCount} disponíveis · ${Capabilities.missingCount} ausentes`
                        font.family: Tokens.fontUi
                        font.pixelSize: Tokens.text2xs
                        color: Tokens.muted
                    }

                    Rectangle {
                        implicitWidth: Tokens.spacing6
                        implicitHeight: Tokens.spacing6
                        radius: Tokens.radiusPill
                        activeFocusOnTab: true
                        color: closeMouse.containsMouse ? Accent.accentSoft : Qt.rgba(1, 1, 1, 0.08)
                        Accessible.role: Accessible.Button
                        Accessible.name: "Fechar integrações"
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
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.min(list.implicitHeight, 420)
                    contentWidth: width
                    contentHeight: list.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    ColumnLayout {
                        id: list
                        width: parent.width
                        spacing: Tokens.spacing2

                        Repeater {
                            model: Capabilities.rows

                            ColumnLayout {
                                required property var modelData
                                Layout.fillWidth: true
                                spacing: Tokens.spacingHair

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: Tokens.spacing2

                                    Rectangle {
                                        implicitWidth: Tokens.spacing2
                                        implicitHeight: Tokens.spacing2
                                        radius: Tokens.radiusPill
                                        color: modelData.available ? Tokens.success
                                             : modelData.degraded ? Tokens.warning : Tokens.muted
                                    }

                                    Text {
                                        renderType: Text.CurveRendering
                                        Layout.fillWidth: true
                                        text: modelData.label
                                        font.family: Tokens.fontUi
                                        font.pixelSize: Tokens.textSm
                                        font.weight: Tokens.weightMedium
                                        color: Tokens.text
                                    }

                                    Text {
                                        renderType: Text.CurveRendering
                                        text: modelData.available ? "Disponível"
                                            : modelData.degraded ? "Parcial" : "Ausente"
                                        font.family: Tokens.fontUi
                                        font.pixelSize: Tokens.text2xs
                                        font.weight: Tokens.weightSemibold
                                        color: modelData.available ? Tokens.success
                                             : modelData.degraded ? Tokens.warning : Tokens.muted
                                    }
                                }

                                Text {
                                    renderType: Text.CurveRendering
                                    Layout.fillWidth: true
                                    Layout.leftMargin: Tokens.spacing4
                                    visible: modelData.hint !== ""
                                    text: modelData.hint
                                    font.family: Tokens.fontMono
                                    font.pixelSize: Tokens.text2xs
                                    color: Tokens.muted
                                    wrapMode: Text.WordWrap
                                }
                            }
                        }
                    }
                }

                LinkRow {
                    Layout.fillWidth: true
                    text: "Verificar novamente"
                    onClicked: Capabilities.refresh()
                }
            }
        }
    }

    IpcHandler {
        target: "integrations"

        function toggle(): string {
            root.open = !root.open;
            return root.open ? "open" : "closed";
        }
        function open(): string { root.open = true; return "open"; }
        function close(): string { root.open = false; return "closed"; }
    }
}
