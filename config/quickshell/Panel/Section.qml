// Shared chrome for a quick-settings section: icon, title, optional trailing
// control, then arbitrary content.
//
// Extracted because the three sections were near-identical in the AGS panel and
// drifted anyway — one used a 9px header button radius, another 10px. Chrome
// that exists once cannot disagree with itself.
import QtQuick
import QtQuick.Layouts
import ".."

Surface {
    id: root

    property string glyph
    property string title
    // The panel titles itself when it is showing a single section, and the
    // section header then repeats that title verbatim.
    property bool showHeader: true
    property bool framed: true
    default property alias content: body.data
    // Sections sit on the panel, so they are one elevation tier above it.
    elevation: 1
    radius: Tokens.radiusMd
    // The parent panel owns the glass. A faint tint groups controls without
    // stacking another nearly opaque surface over the frosted background.
    alphaOverride: 0.18

    // A section is a labelled group to assistive tech: the title names it, so a
    // screen reader reads "Power, group" before the controls inside rather than
    // announcing four unrelated toggles. A headerless section carries no title
    // and no chrome, so it stays an anonymous container.
    Accessible.role: showHeader ? Accessible.Grouping : Accessible.NoRole
    Accessible.name: showHeader ? title : ""

    // A headerless section is not a visual section: nothing names it, the panel
    // header already does, and its chrome then reads as a stray box drawn
    // around content that carries its own border. Drop fill, hairline and
    // shadow together — Surface only tiers them as a set.
    color: showHeader && framed ? Qt.rgba(tint.r, tint.g, tint.b, _alpha) : "transparent"
    border.width: showHeader && framed ? 1 : 0
    // Internal groups share the panel's compositor blur. Surface keeps
    // elevation 1 unlayered so every section does not allocate a shadow texture.

    readonly property int _pad: showHeader && framed ? Tokens.spacing3 : 0

    implicitHeight: layout.implicitHeight + _pad * 2

    ColumnLayout {
        id: layout
        anchors.fill: parent
        anchors.margins: root._pad
        spacing: Tokens.spacing2

        RowLayout {
            Layout.fillWidth: true
            visible: root.showHeader
            spacing: Tokens.spacing2

            Glyph {
                Layout.alignment: Qt.AlignVCenter
                text: root.glyph
                size: Tokens.iconSm
                color: Tokens.muted
            }

            Text {
                renderType: Text.CurveRendering
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                text: root.title
                elide: Text.ElideRight
                font.family: Tokens.fontTitle
                font.pixelSize: Tokens.textMd
                font.weight: Tokens.weightSemibold
                color: Tokens.text
            }
        }

        ColumnLayout {
            id: body
            Layout.fillWidth: true
            spacing: root.framed ? Tokens.spacing1 : Tokens.spacing2
        }
    }
}
