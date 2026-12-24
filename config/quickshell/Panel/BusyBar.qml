// An indeterminate hairline: something is searching. It keeps its height when
// idle so the list below never jumps as a scan starts and stops.
import QtQuick
import QtQuick.Layouts
import ".."
import "../Services"

Rectangle {
    id: root
    property bool running: false
    readonly property bool moving: running && visible && Motion.duration(1000) > 0

    Layout.fillWidth: true
    implicitHeight: 2
    radius: 1
    clip: true
    color: running ? Qt.alpha(Accent.accent, 0.20) : "transparent"

    Rectangle {
        id: runner
        visible: root.running
        width: root.moving ? parent.width * 0.3 : parent.width
        height: parent.height
        radius: 1
        color: Accent.accent
        opacity: root.moving ? 1 : 0.5
        NumberAnimation on x {
            running: root.moving
            loops: Animation.Infinite
            from: -root.width * 0.3
            to: root.width
            duration: 1400
            easing.type: Easing.InOutQuad
            onStopped: runner.x = 0
        }
    }
}
