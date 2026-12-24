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

    radius: Tokens.radiusMd
    antialiasing: true
    color: checked ? Qt.alpha(Accent.accent, 0.17) : Tokens.card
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
            radius: Tokens.radiusSm
            color: control.checked ? Accent.accent : Tokens.control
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
                renderType: Text.CurveRendering
                Layout.fillWidth: true
                text: control.label
                color: Tokens.text
                font.family: Tokens.fontUi
                font.pixelSize: Tokens.textMd
                font.weight: Tokens.weightSemibold
                elide: Text.ElideRight
            }
            Text {
                renderType: Text.CurveRendering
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
