import QtQuick
import ".."
import "../Services"

Item {
    id: slider

    property var node: null
    property real maximum: 1.5
    property string accessibleName: "Volume"
    readonly property real minimumValue: 0
    readonly property real maximumValue: maximum * 100
    readonly property real stepSize: 5
    readonly property real volume: Number.isFinite(node?.audio?.volume) ? node.audio.volume : 0
    readonly property real value: volume * 100
    activeFocusOnTab: true
    enabled: node?.audio !== undefined && node?.audio !== null
    Accessible.role: Accessible.Slider
    Accessible.name: accessibleName
    Accessible.description: Math.round(value) + "%"
    Accessible.focusable: true
    Accessible.onIncreaseAction: slider.adjustVolume(0.05)
    Accessible.onDecreaseAction: slider.adjustVolume(-0.05)

    function adjustVolume(delta) {
        if (slider.node?.audio)
            slider.node.audio.volume = slider.clamp(
                slider.node.audio.volume + delta);
    }

    Keys.onPressed: function (event) {
        if (!slider.node?.audio) return;
        if (event.key === Qt.Key_Left || event.key === Qt.Key_Down)
            slider.adjustVolume(-0.05);
        else if (event.key === Qt.Key_Right || event.key === Qt.Key_Up)
            slider.adjustVolume(0.05);
        else if (event.key === Qt.Key_Home) slider.node.audio.volume = 0;
        else if (event.key === Qt.Key_End) slider.node.audio.volume = slider.maximum;
        else return;
        event.accepted = true;
    }

    function clamp(value) {
        return Math.max(0, Math.min(slider.maximum, value));
    }

    function setFromX(x) {
        if (!slider.node?.audio || groove.width <= 0) return;
        slider.node.audio.volume = slider.clamp((x / groove.width) * slider.maximum);
    }

    implicitHeight: Tokens.spacing6

    Rectangle {
        anchors.fill: parent
        radius: Tokens.radiusSm
        color: "transparent"
        border.width: slider.activeFocus ? 2 : 0
        border.color: Tokens.text
    }

    Rectangle {
        id: groove
        anchors {
            left: parent.left
            right: parent.right
            verticalCenter: parent.verticalCenter
        }
        height: Tokens.spacing1h
        radius: Tokens.radiusPill
        color: Qt.rgba(1, 1, 1, 0.10)

        Rectangle {
            anchors {
                left: parent.left
                top: parent.top
                bottom: parent.bottom
            }
            width: parent.width * Math.min(slider.maximum, slider.volume) / slider.maximum
            radius: Tokens.radiusPill
            color: slider.node?.audio?.muted ? Tokens.dim : Accent.accent

            Behavior on width {
                NumberAnimation {
                    duration: Motion.duration(Tokens.dur1)
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Tokens.easeStandard
                }
            }
        }

        Rectangle {
            // Past this mark the volume is amplified, so the end of the bar is
            // not "full" but "louder than full".
            visible: slider.maximum > 1
            x: groove.width / slider.maximum - width / 2
            anchors.verticalCenter: parent.verticalCenter
            width: 2
            height: Tokens.spacing3
            radius: 1
            color: Qt.alpha(Tokens.text, 0.35)
        }

        Rectangle {
            width: Tokens.spacing4
            height: Tokens.spacing4
            radius: Tokens.radiusPill
            x: Math.max(0, Math.min(parent.width - width,
                (parent.width * Math.min(slider.maximum, slider.volume) / slider.maximum) - width / 2))
            anchors.verticalCenter: parent.verticalCenter
            color: slider.node?.audio?.muted ? Tokens.muted : Accent.accentFg
            border.width: 1
            border.color: slider.node?.audio?.muted ? Tokens.dim : Accent.accent

            Behavior on x {
                NumberAnimation {
                    duration: Motion.duration(Tokens.dur1)
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Tokens.easeStandard
                }
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onPressed: event => {
            slider.forceActiveFocus();
            slider.setFromX(event.x);
        }
        onPositionChanged: event => {
            if (pressed) slider.setFromX(event.x);
        }
    }
}
