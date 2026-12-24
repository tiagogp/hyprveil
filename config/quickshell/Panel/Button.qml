// A push button for panel footers: one action, one click.
//
// `primary` is the confirming action of the surface it sits on — filled with
// the accent so the eye lands on it. Everything else is the quiet variant, a
// hairline that only fills on hover, because two competing filled buttons make
// neither of them the answer.
import QtQuick
import QtQuick.Layouts
import ".."
import "../Services"

Rectangle {
    id: root

    property string text: ""
    property string glyph: ""
    property string accessibleName: text
    property bool primary: false
    property bool quiet: false
    signal clicked()

    readonly property bool iconOnly: glyph !== "" && text === ""
    implicitWidth: iconOnly ? Tokens.controlHeight : content.implicitWidth + Tokens.spacing3 * 2
    implicitHeight: Math.max(Tokens.controlHeight, content.implicitHeight + Tokens.spacing2 * 2)
    radius: Tokens.radiusSm
    antialiasing: true
    activeFocusOnTab: true
    border.width: activeFocus ? 2 : 0
    border.color: Tokens.text
    Accessible.role: Accessible.Button
    Accessible.name: accessibleName
    Accessible.onPressAction: if (root.enabled) root.clicked()

    // Disabled is drawn, not hidden: an Apply that vanishes until something is
    // picked leaves no clue that picking is what the dialog wants.
    opacity: root.enabled ? 1.0 : 0.4

    color: root.primary
        ? (mouse.pressed ? Accent.accentSoft : Accent.accent)
        : mouse.pressed || mouse.containsMouse ? Tokens.controlHover
            : quiet ? "transparent" : Tokens.control
    scale: mouse.pressed ? 0.97 : 1
    Behavior on scale { NumberAnimation { duration: Motion.duration(Tokens.dur1); easing.type: Easing.OutCubic } }
    Behavior on color { ColorAnimation { duration: Motion.duration(Tokens.dur1) } }

    Keys.onReturnPressed: if (root.enabled) root.clicked()
    Keys.onSpacePressed: if (root.enabled) root.clicked()

    RowLayout {
        id: content
        anchors.centerIn: parent
        width: Math.max(0, Math.min(implicitWidth, parent.width - Tokens.spacing2 * 2))
        spacing: Tokens.spacing1h

        Glyph {
            visible: root.glyph !== ""
            text: root.glyph
            color: label.color
            size: Tokens.iconSm
        }
        Text {
            id: label
            Layout.fillWidth: true
            visible: root.text !== ""
            renderType: Text.CurveRendering
            textFormat: Text.PlainText
            text: root.text
            elide: Text.ElideRight
            font.family: Tokens.fontUi
            font.pixelSize: Tokens.textXs
            font.weight: root.primary ? Tokens.weightSemibold : Tokens.weightMedium
            color: root.primary && !mouse.pressed ? Accent.accentFg : Tokens.text
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            root.forceActiveFocus();
            root.clicked();
        }
    }
}
