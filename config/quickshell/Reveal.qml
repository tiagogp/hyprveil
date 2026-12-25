// The one timeline every transient surface opens and closes with.
//
// Put it first inside a PanelWindow. It is the scrim, the click-outside target
// and the progress value (0 closed, 1 open) that ModalCard and the popovers
// draw from. The window stays mapped while `shown`, so closing is drawn
// instead of cut.
//
// The entrance waits for the window's first frame: mapping a layer surface and
// building its content can take longer than the animation itself, which is what
// made panels arrive already half way there.
import QtQuick
import QtQuick.Shapes
import QtQuick.Window
import "Services"

Rectangle {
    id: root

    property bool open: false
    // How dark the desktop gets behind a dialog. 0 for popovers.
    property real dim: 0
    // A glass card over the scrim. The dim is drawn around it, not under it.
    property Item card: null
    property int enterDuration: Tokens.durArrive
    property int exitDuration: Tokens.durLeave
    property real value: 0
    readonly property bool shown: open || value > 0
    signal dismissed()
    // For the content: plays with every entrance.
    readonly property alias cascade: cascade
    Cascade { id: cascade }

    readonly property color shade: Qt.rgba(0, 0, 0, dim * value)
    color: card ? "transparent" : shade

    Shape {
        id: around
        anchors.fill: parent
        visible: root.card !== null && root.dim > 0
        preferredRendererType: Shape.CurveRenderer
        // One pixel under the card's border, so no bright seam shows.
        readonly property rect hole: root.card?.frame ?? Qt.rect(0, 0, 0, 0)
        readonly property real corner: Math.max(0, (root.card?.radius ?? 1) - 1)
        ShapePath {
            fillRule: ShapePath.OddEvenFill
            fillColor: root.shade
            strokeWidth: -1
            PathRectangle { width: around.width; height: around.height }
            PathRectangle {
                x: around.hole.x + 1
                y: around.hole.y + 1
                width: Math.max(0, around.hole.width - 2)
                height: Math.max(0, around.hole.height - 2)
                radius: around.corner
            }
        }
    }

    onOpenChanged: {
        run.stop();
        if (!open) root.play(0, root.exitDuration, Tokens.easeSoft);
        else if (root.value > 0) root.play(1, root.enterDuration, Tokens.easeSoft);
        else { cascade.hide(); firstFrame.start(); }
    }

    function play(to, ms, curve) {
        firstFrame.stop();
        const duration = Motion.duration(ms);
        if (duration === 0) { root.value = to; return; }
        run.to = to;
        run.duration = duration;
        run.easing.bezierCurve = curve;
        run.start();
    }
    function begin() {
        if (!root.open || !firstFrame.running) return;
        root.play(1, root.enterDuration, Tokens.easeSoft);
        cascade.play();
    }

    NumberAnimation {
        id: run
        target: root
        property: "value"
        easing.type: Easing.BezierSpline
    }
    Connections {
        target: root.Window.window
        function onFrameSwapped() { root.begin(); }
    }
    // Never leave a window invisible because no frame was reported.
    Timer { id: firstFrame; interval: 120; onTriggered: { start(); root.begin(); } }

    MouseArea {
        anchors.fill: parent
        enabled: root.dim > 0 && root.open
        onClicked: root.dismissed()
    }
}
