// A full-width row in the panel that opens something else.
//
// Distinct from Button.qml, which is a footer control sized to its label and
// answers a question the surface is already asking. This one spans the panel
// and hands off to another surface — the panel closes behind it.
import QtQuick
import QtQuick.Layouts
import ".."
import "../Services"

Rectangle {
    id: root

    property string text: ""
    property string accessibleName: text

    signal clicked()

    implicitHeight: 40
    radius: Tokens.radiusSm
    antialiasing: true
    opacity: enabled ? 1 : 0.4
    activeFocusOnTab: true
    border.width: activeFocus ? 2 : 0
    border.color: Tokens.text
    Accessible.role: Accessible.Button
    Accessible.name: accessibleName
    Accessible.onPressAction: if (root.enabled) root.clicked()
    color: mouse.containsMouse || activeFocus ? Tokens.stateHoverSurface : Tokens.surface
    Behavior on color { ColorAnimation { duration: Motion.duration(Tokens.dur1) } }

    Keys.onReturnPressed: root.clicked()
    Keys.onSpacePressed: root.clicked()

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: Tokens.spacing3
        anchors.rightMargin: Tokens.spacing3
        spacing: Tokens.spacing2
        Text {
            Layout.fillWidth: true
            renderType: Text.NativeRendering
            textFormat: Text.PlainText
            text: root.text
            elide: Text.ElideRight
            font.family: Tokens.fontUi
            font.pixelSize: Tokens.textXs
            color: Tokens.text
        }
        Glyph {
            text: "\u{f0142}"
            size: Tokens.iconSm
            color: Tokens.muted
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
