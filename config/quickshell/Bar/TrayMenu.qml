// An application's own tray menu, drawn in the shell's glass instead of the
// toolkit's grey box. Submenus open in place, with a way back.
import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."
import "../Services"

PopupWindow {
    id: root

    property var menu: null
    property Item anchorItem: null
    // Menus we walked through to reach the current one.
    property var trail: []
    readonly property var current: trail.length > 0 ? trail[trail.length - 1] : menu

    function toggle(): void { visible = !visible; }

    anchor.item: anchorItem
    anchor.edges: Edges.Bottom
    anchor.gravity: Edges.Bottom
    anchor.adjustment: PopupAdjustment.All
    anchor.margins.bottom: -Tokens.spacing2
    implicitWidth: Math.max(190, Math.min(320, column.implicitWidth + Tokens.spacing1 * 2))
    implicitHeight: Math.max(1, Math.min(620, column.implicitHeight + Tokens.spacing1 * 2))
    color: "transparent"
    grabFocus: true
    onVisibleChanged: if (!visible) trail = []

    QsMenuOpener {
        id: opener
        menu: root.visible ? root.current : null
    }

    component Row: Rectangle {
        id: row
        property string text: ""
        property string icon: ""
        property string mark: ""
        property bool submenu: false
        property bool strong: false
        signal picked()
        Layout.fillWidth: true
        implicitWidth: line.implicitWidth + Tokens.spacing2 * 2
        implicitHeight: 30
        radius: Tokens.inner(Tokens.radiusLg, Tokens.spacing1)
        color: rowMouse.containsMouse ? Tokens.controlHover : "transparent"
        opacity: enabled ? 1 : 0.4
        Accessible.role: Accessible.MenuItem
        Accessible.name: text
        RowLayout {
            id: line
            anchors.fill: parent
            anchors.leftMargin: Tokens.spacing2
            anchors.rightMargin: Tokens.spacing2
            spacing: Tokens.spacing2
            Glyph { visible: row.mark !== ""; text: row.mark; size: Tokens.iconSm; color: Accent.accentOnChrome }
            Image {
                visible: row.icon !== "" && status === Image.Ready
                source: row.icon
                sourceSize: Qt.size(16, 16)
            }
            Text {
                Layout.fillWidth: true
                Layout.maximumWidth: 260
                renderType: Text.CurveRendering
                textFormat: Text.PlainText
                text: row.text
                elide: Text.ElideRight
                font.family: Tokens.fontUi
                font.pixelSize: Tokens.textSm
                font.weight: row.strong ? Tokens.weightSemibold : Tokens.weightRegular
                color: Tokens.text
            }
            Glyph { visible: row.submenu; text: "\u{f0142}"; size: Tokens.iconSm; color: Tokens.dim }
        }
        MouseArea {
            id: rowMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: row.picked()
        }
    }

    Surface {
        anchors.fill: parent
        elevation: 2
        glass: true
        radius: Tokens.radiusLg
        focus: true
        Keys.onEscapePressed: root.visible = false

        Flickable {
            anchors.fill: parent
            anchors.margins: Tokens.spacing1
            contentHeight: column.implicitHeight
            boundsBehavior: Flickable.StopAtBounds
            interactive: contentHeight > height
            clip: true

            ColumnLayout {
                id: column
                width: parent.width
                spacing: 0

                Row {
                    visible: root.trail.length > 0
                    text: root.current?.text ?? "Voltar"
                    strong: true
                    mark: "\u{f0141}"
                    onPicked: root.trail = root.trail.slice(0, -1)
                }
                Repeater {
                    model: opener.children
                    ColumnLayout {
                        id: entry
                        required property var modelData
                        Layout.fillWidth: true
                        spacing: 0
                        Rectangle {
                            visible: entry.modelData.isSeparator
                            Layout.fillWidth: true
                            Layout.margins: Tokens.spacing1
                            implicitHeight: 1
                            color: Qt.alpha(Tokens.text, 0.1)
                        }
                        Row {
                            visible: !entry.modelData.isSeparator
                            enabled: entry.modelData.enabled
                            // "_Abrir": the underscore marks a mnemonic, not text.
                            text: (entry.modelData.text ?? "").replace(/_(?=\S)/, "")
                            icon: entry.modelData.icon ?? ""
                            mark: entry.modelData.checkState === Qt.Unchecked ? ""
                                : entry.modelData.buttonType === QsMenuButtonType.RadioButton ? "\u{f0765}"
                                : entry.modelData.buttonType === QsMenuButtonType.CheckBox ? "\u{f012c}" : ""
                            submenu: entry.modelData.hasChildren
                            onPicked: {
                                if (entry.modelData.hasChildren) {
                                    root.trail = root.trail.concat([entry.modelData]);
                                } else {
                                    entry.modelData.triggered();
                                    root.visible = false;
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
