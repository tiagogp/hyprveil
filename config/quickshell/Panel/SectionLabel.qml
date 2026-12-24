// The heading of a list inside a section.
import QtQuick
import QtQuick.Layouts
import ".."

Text {
    Layout.fillWidth: true
    Layout.topMargin: Tokens.spacing2
    renderType: Text.CurveRendering
    textFormat: Text.PlainText
    elide: Text.ElideRight
    color: Tokens.muted
    font.family: Tokens.fontTitle
    font.pixelSize: Tokens.textMd
    font.weight: Tokens.weightSemibold
}
