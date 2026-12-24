// What a list says when it has nothing to list.
import QtQuick
import QtQuick.Layouts
import ".."

ColumnLayout {
    id: root
    property string glyph: ""
    property string text: ""

    Layout.fillWidth: true
    Layout.topMargin: Tokens.spacing6
    Layout.bottomMargin: Tokens.spacing6
    spacing: Tokens.spacing3

    Rectangle {
        Layout.alignment: Qt.AlignHCenter
        implicitWidth: 48
        implicitHeight: 48
        radius: Tokens.radiusPill
        color: Tokens.card
        Glyph {
            anchors.centerIn: parent
            text: root.glyph
            color: Tokens.muted
            size: Tokens.iconLg
        }
    }
    Text {
        renderType: Text.CurveRendering
        Layout.fillWidth: true
        Layout.leftMargin: Tokens.spacing8
        Layout.rightMargin: Tokens.spacing8
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        text: root.text
        color: Tokens.muted
        font.family: Tokens.fontUi
        font.pixelSize: Tokens.textSm
    }
}
