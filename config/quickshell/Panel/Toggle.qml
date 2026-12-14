// A switch.
//
// The track and knob hold a fixed ratio so it reads as a switch, which is why
// these dimensions are deliberately off the spacing grid — see the same note in
// swaync/style.css.in. Sizes that describe a control's shape are not layout.
import QtQuick
import ".."
import "../Services"

Rectangle {
    id: root

    property bool checked: false
    property string accessibleName: "Toggle"
    signal toggled(bool value)

    implicitWidth: 40
    implicitHeight: 24
    radius: Tokens.radiusPill
    antialiasing: true
    activeFocusOnTab: true
    opacity: enabled ? 1 : 0.45
    color: checked ? Accent.accent : Qt.rgba(1, 1, 1, 0.1)
    border.width: activeFocus ? 2 : 1
    border.color: activeFocus ? Tokens.text
        : checked ? Accent.accent : Qt.rgba(1, 1, 1, Tokens.elev0Border)
    Accessible.role: Accessible.CheckBox
    Accessible.name: accessibleName
    Accessible.checkable: true
    Accessible.checked: root.checked
    Accessible.onPressAction: if (root.enabled) root.toggled(!root.checked)
    Accessible.onToggleAction: if (root.enabled) root.toggled(!root.checked)

    Keys.onReturnPressed: root.toggled(!root.checked)
    Keys.onSpacePressed: root.toggled(!root.checked)

    Behavior on color {
        ColorAnimation {
            duration: Motion.duration(Tokens.dur2)
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Tokens.easeStandard
        }
    }

    Rectangle {
        width: parent.height - 4
        height: width
        radius: Tokens.radiusPill
        antialiasing: true
        color: root.checked ? Accent.accentFg : Tokens.muted
        anchors.verticalCenter: parent.verticalCenter
        x: root.checked ? parent.width - width - 2 : 2

        Behavior on x {
            NumberAnimation {
                duration: Motion.duration(Tokens.dur2)
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Tokens.easeStandard
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            root.forceActiveFocus();
            root.toggled(!root.checked);
        }
    }
}
