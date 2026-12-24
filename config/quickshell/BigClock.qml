// The large clock and date shared by the lock, the login and the screensaver.
import QtQuick
import QtQuick.Layouts

ColumnLayout {
    id: root
    property real size: Tokens.textClock
    // The line box is much taller than the digits.
    spacing: -Math.round(size * 0.08)

    Text {
        renderType: Text.CurveRendering
        Layout.alignment: Qt.AlignHCenter
        text: Time.clock
        font.family: Tokens.fontTitle
        font.pixelSize: root.size
        font.weight: Tokens.weightMedium
        font.letterSpacing: -0.035 * root.size
        color: Tokens.text
    }
    Text {
        renderType: Text.CurveRendering
        Layout.alignment: Qt.AlignHCenter
        text: Time.date
        font.family: Tokens.fontUi
        font.pixelSize: Tokens.textLg
        font.weight: Tokens.weightMedium
        color: Tokens.muted
    }
}
