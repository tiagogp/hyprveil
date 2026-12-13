import QtQuick
import QtQuick.Layouts
import ".."
import "../Services"

Rectangle {
    id: control

    required property string label
    required property string status
    required property string glyph
    property bool checked: false
    property bool interactive: true
    signal toggled(bool value)

    radius: Tokens.radiusLg
    antialiasing: true
    color: checked ? Qt.tint(Tokens.surface, Qt.alpha(Accent.accent, 0.17)) : Tokens.surface
    Behavior on color { ColorAnimation { duration: Motion.duration(Tokens.dur2) } }
    Layout.fillWidth: true
    implicitHeight: row.implicitHeight + Tokens.spacing3 * 2

    RowLayout {
        id: row
        anchors.fill: parent
        anchors.margins: Tokens.spacing3
        spacing: Tokens.spacing3

        Rectangle {
            implicitWidth: 40
            implicitHeight: 40
            radius: control.checked ? Tokens.radiusMd : Tokens.radiusPill
            color: control.checked ? Accent.accent : Tokens.elevated
            antialiasing: true

            Glyph {
                anchors.centerIn: parent
                text: control.glyph
                size: Tokens.iconMd
                color: control.checked ? Accent.accentFg : Tokens.text
            }
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: Tokens.spacingHair
            Text {
                renderType: Text.NativeRendering
                Layout.fillWidth: true
                text: control.label
                color: Tokens.text
                font.family: Tokens.fontUi
                font.pixelSize: Tokens.textMd
                font.weight: Tokens.weightSemibold
                elide: Text.ElideRight
            }
            Text {
                renderType: Text.NativeRendering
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
