import QtQuick
import QtQuick.Layouts
import ".."

Surface {
    id: control

    required property string label
    required property string status
    required property string glyph
    property bool checked: false
    property bool interactive: true
    signal toggled(bool value)

    elevation: 1
    radius: Tokens.radiusMd
    Layout.fillWidth: true
    implicitHeight: row.implicitHeight + Tokens.spacing3 * 2

    RowLayout {
        id: row
        anchors.fill: parent
        anchors.margins: Tokens.spacing3
        spacing: Tokens.spacing3

        Glyph {
            text: control.glyph
            size: Tokens.iconMd
            color: control.checked ? Accent.accentOnChrome : Tokens.muted
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: Tokens.spacingHair
            Text {
                Layout.fillWidth: true
                text: control.label
                color: Tokens.text
                font.family: Tokens.fontUi
                font.pixelSize: Tokens.textMd
                font.weight: Tokens.weightSemibold
                elide: Text.ElideRight
            }
            Text {
                Layout.fillWidth: true
                text: control.status
                textFormat: Text.PlainText
                color: Tokens.muted
                font.family: Tokens.fontUi
                font.pixelSize: Tokens.textXs
                wrapMode: Text.WordWrap
            }
        }
        Toggle {
            accessibleName: control.label
            enabled: control.interactive
            checked: control.checked
            onToggled: value => control.toggled(value)
        }
    }
}
