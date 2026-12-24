// One setting: what it is, what it does, and its control on the right.
import QtQuick
import QtQuick.Layouts
import ".."

Item {
    id: root
    property string label: ""
    property string description: ""
    property string glyph: ""
    // Wide controls drop below the text instead of squeezing it.
    property bool stacked: width > 0 && width < control.implicitWidth + 190
    default property alias content: control.data

    Layout.fillWidth: true
    implicitHeight: Math.max(48, grid.implicitHeight + Tokens.spacing1h * 2)
    opacity: enabled ? 1 : 0.45

    GridLayout {
        id: grid
        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
        anchors.leftMargin: Tokens.spacing2
        anchors.rightMargin: Tokens.spacing2
        columns: root.stacked ? 1 : 2
        columnSpacing: Tokens.spacing4
        rowSpacing: Tokens.spacing1h

        RowLayout {
            Layout.fillWidth: true
            spacing: Tokens.spacing3
            Glyph {
                visible: root.glyph !== ""
                text: root.glyph
                size: Tokens.iconMd
                color: Tokens.muted
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: Tokens.spacingHair
                Text {
                    Layout.fillWidth: true
                    renderType: Text.CurveRendering
                    textFormat: Text.PlainText
                    text: root.label
                    elide: Text.ElideRight
                    font.family: Tokens.fontUi
                    font.pixelSize: Tokens.textSm
                    font.weight: Tokens.weightMedium
                    color: Tokens.text
                }
                Text {
                    Layout.fillWidth: true
                    visible: text !== ""
                    renderType: Text.CurveRendering
                    textFormat: Text.PlainText
                    text: root.description
                    wrapMode: Text.WordWrap
                    font.family: Tokens.fontUi
                    font.pixelSize: Tokens.textXs
                    color: Tokens.muted
                }
            }
        }
        RowLayout {
            id: control
            Layout.fillWidth: root.stacked
            Layout.alignment: Qt.AlignVCenter | Qt.AlignRight
            spacing: Tokens.spacing2
        }
    }
}
