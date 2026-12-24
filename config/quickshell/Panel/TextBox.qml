// A single-line text field.
import QtQuick
import ".."

Rectangle {
    id: root

    property alias text: input.text
    property alias maximumLength: input.maximumLength
    property alias input: input
    property bool secret: false
    property string placeholder: ""
    property string glyph: ""
    property string accessibleName: placeholder
    signal accepted()
    signal cancelled()

    function focusInput() { Qt.callLater(() => input.forceActiveFocus()); }

    implicitWidth: 180
    implicitHeight: Tokens.controlHeight
    radius: Tokens.radiusSm
    antialiasing: true
    opacity: enabled ? 1 : 0.45
    color: Tokens.control
    border.width: input.activeFocus ? 2 : 1
    border.color: input.activeFocus ? Accent.accent : Qt.rgba(1, 1, 1, Tokens.elev0Border)

    Glyph {
        id: icon
        visible: root.glyph !== ""
        anchors { left: parent.left; leftMargin: Tokens.spacing3; verticalCenter: parent.verticalCenter }
        text: root.glyph
        size: Tokens.iconSm
        color: Tokens.muted
    }
    TextInput {
        id: input
        anchors.fill: parent
        anchors.leftMargin: icon.visible ? Tokens.spacing3 + Tokens.iconSm + Tokens.spacing2 : Tokens.spacing3
        anchors.rightMargin: Tokens.spacing3
        verticalAlignment: TextInput.AlignVCenter
        renderType: Text.CurveRendering
        font.family: Tokens.fontUi
        font.pixelSize: Tokens.textSm
        color: Tokens.text
        selectionColor: Accent.accent
        selectedTextColor: Accent.accentFg
        echoMode: root.secret ? TextInput.Password : TextInput.Normal
        passwordMaskDelay: 0
        inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
        selectByMouse: true
        clip: true
        activeFocusOnTab: true
        Accessible.role: Accessible.EditableText
        Accessible.name: root.accessibleName
        onAccepted: root.accepted()
        Keys.onEscapePressed: event => {
            // An empty field lets Escape through, so it still closes the window.
            if (text === "" && !root.secret) { event.accepted = false; return; }
            text = "";
            root.cancelled();
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            visible: input.text === "" && root.placeholder !== ""
            text: root.placeholder
            renderType: Text.CurveRendering
            font: input.font
            color: Tokens.muted
        }
    }
}
