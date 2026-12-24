import QtQuick
import QtQuick.Layouts
import ".."
import "../Services"

FocusScope {
    id: control

    required property string label
    required property string status
    required property string glyph
    property bool selected: false
    property bool embedded: false
    property bool compact: false
    property bool canToggle: false
    property string toggleName: label
    signal toggled()
    signal detailsRequested()

    implicitWidth: 178
    implicitHeight: compact ? 46 : embedded ? 52 : 76
    Layout.fillWidth: true
    Layout.minimumWidth: 0

    Rectangle {
        anchors.fill: parent
        radius: Tokens.radiusMd
        antialiasing: true
        readonly property color restingColor: control.embedded || control.compact
            ? "transparent"
            : control.selected ? Qt.alpha(Accent.accent, 0.17)
                : Tokens.card
        color: details.hovered
            ? (control.selected ? Qt.alpha(Accent.accent, 0.26) : Tokens.control)
            : restingColor
        border.width: details.activeFocus ? 2 : 0
        border.color: Tokens.text
        Behavior on color {
            ColorAnimation { duration: Motion.duration(Tokens.dur2) }
        }
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: Tokens.spacing2h
        anchors.rightMargin: Tokens.spacing3
        spacing: Tokens.spacing3

        Rectangle {
            id: action
            implicitWidth: control.compact || control.embedded ? 36 : 44
            implicitHeight: implicitWidth
            radius: Tokens.radiusSm
            antialiasing: true
            color: control.selected && !control.embedded ? Accent.accent
                : tap.pressed || hover.hovered ? Tokens.controlHover : Tokens.control
            activeFocusOnTab: control.canToggle
            border.width: activeFocus ? 2 : 0
            border.color: Tokens.text
            Accessible.role: control.canToggle ? Accessible.CheckBox : Accessible.NoRole
            Accessible.name: control.toggleName
            Accessible.checkable: control.canToggle
            Accessible.checked: control.selected
            Accessible.onToggleAction: if (control.canToggle) control.toggled()
            Accessible.onPressAction: if (control.canToggle) control.toggled()
            Keys.onSpacePressed: if (control.canToggle) control.toggled()
            Keys.onReturnPressed: if (control.canToggle) control.toggled()
            Behavior on color {
                ColorAnimation { duration: Motion.duration(Tokens.dur2) }
            }

            Glyph {
                anchors.centerIn: parent
                text: control.glyph
                size: Tokens.iconMd
                color: control.selected && !control.embedded ? Accent.accentFg : Tokens.text
            }
            HoverHandler {
                id: hover
                enabled: control.canToggle
                cursorShape: Qt.PointingHandCursor
            }
            TapHandler {
                id: tap
                enabled: control.canToggle
                onTapped: control.toggled()
            }
            TapHandler {
                enabled: !control.canToggle
                onTapped: control.detailsRequested()
            }
        }

        Item {
            id: details
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumWidth: 0
            activeFocusOnTab: true
            readonly property alias hovered: detailHover.hovered
            Accessible.role: Accessible.Button
            Accessible.name: control.label + " · Abrir detalhes"
            Accessible.description: control.status
            Accessible.onPressAction: control.detailsRequested()
            Keys.onSpacePressed: control.detailsRequested()
            Keys.onReturnPressed: control.detailsRequested()

            RowLayout {
                anchors.fill: parent
                spacing: Tokens.spacing1
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: Tokens.spacingHair
                    Text {
                        Layout.fillWidth: true
                        text: control.label
                        renderType: Text.CurveRendering
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        color: Tokens.text
                        font.family: Tokens.fontTitle
                        font.pixelSize: control.compact ? Tokens.textMd : Tokens.textLg
                        font.weight: Tokens.weightMedium
                    }
                    Text {
                        Layout.fillWidth: true
                        visible: control.status !== ""
                        text: control.status
                        renderType: Text.CurveRendering
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        color: Tokens.muted
                        font.family: Tokens.fontUi
                        font.pixelSize: Tokens.textXs
                    }
                }
                Glyph {
                    text: "\u{f0142}"
                    size: Tokens.iconSm
                    color: detailHover.hovered || details.activeFocus ? Tokens.text : Tokens.dim
                }
            }

            HoverHandler { id: detailHover; cursorShape: Qt.PointingHandCursor }
            TapHandler { onTapped: control.detailsRequested() }
        }
    }
}
