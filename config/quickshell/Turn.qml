// Changing what a window shows: the new page forms in dots from the side it came
// from. Give the page `layer.enabled: turn.active` and a Dissolve that follows
// `value` and `origin`.
import QtQuick
import "Services"

Item {
    id: root
    visible: false

    property real value: 1
    property point origin: Qt.point(0, 0)
    readonly property bool active: run.running && GraphicsInfo.api !== GraphicsInfo.Software

    function play(direction: int): void {
        origin = Qt.point(0, direction < 0 ? 1 : 0);
        if (Motion.duration(1) > 0) run.restart();
    }
    NumberAnimation {
        id: run
        target: root
        property: "value"
        from: 0
        to: 1
        duration: Motion.duration(Tokens.durArrive)
        easing.type: Easing.BezierSpline
        easing.bezierCurve: Tokens.easeSoft
    }
}
