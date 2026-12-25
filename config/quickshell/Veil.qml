// The living veil. Every copy follows the clock on the wall rather than a counter
// of its own, so the desktop and the lock over it show the same fold.
import QtQuick
import Quickshell
import "Services" as Services

Item {
    id: root

    property color accent: "#e7a08f"
    property color deep: "#4d2a2e"
    property bool running: true
    property real reveal: 1
    // Near-white reads as light on the desktop, and as gray once darkened.
    property real shine: 1
    property int dot: Services.Glass.dotted ? Services.Glass.activeDot : 3
    // Where the pointer is, in this item; null when it is somewhere else.
    property var pointer: null
    readonly property bool gpu: GraphicsInfo.api !== GraphicsInfo.Software

    // The first color is simply there; later ones flow in.
    property bool settled: false
    Component.onCompleted: Qt.callLater(() => root.settled = true)
    Behavior on accent { enabled: root.settled; ColorAnimation { duration: Services.Motion.duration(900); easing.type: Easing.InOutSine } }
    Behavior on deep { enabled: root.settled; ColorAnimation { duration: Services.Motion.duration(900); easing.type: Easing.InOutSine } }

    function clock(): real {
        const now = new Date();
        return now.getHours() * 3600 + now.getMinutes() * 60 + now.getSeconds() + now.getMilliseconds() / 1000;
    }

    clip: true
    ShaderEffect {
        id: cloth
        visible: root.gpu
        width: grid.width * root.dot
        height: grid.height * root.dot
        property real time: root.clock()
        property real glow: 0
        property alias reveal: root.reveal
        property alias shine: root.shine
        property real dotted: Services.Glass.dotted ? 1 : 0
        property size grid: Qt.size(Math.max(1, Math.ceil(root.width / root.dot)), Math.max(1, Math.ceil(root.height / root.dot)))
        property point pointer: Qt.point(0.7, 0.6)
        property alias accent: root.accent
        property alias deep: root.deep
        fragmentShader: Qt.resolvedUrl("shaders/veil.frag.qsb")
        layer.enabled: true
        layer.textureSize: Qt.size(grid.width, grid.height)
        layer.smooth: !Services.Glass.dotted
    }
    // Thirty times a second is plenty for something this slow; fewer where the
    // processor does the drawing.
    Timer {
        interval: Quickshell.env("LIBGL_ALWAYS_SOFTWARE") ? 60 : 33
        repeat: true
        running: root.running && root.visible && root.gpu && root.reveal > 0
        onTriggered: {
            cloth.time = root.clock();
            cloth.glow += ((root.pointer ? 1 : 0) - cloth.glow) * 0.06;
            if (root.pointer) cloth.pointer = Qt.point(
                cloth.pointer.x + (root.pointer.x / root.width - cloth.pointer.x) * 0.08,
                cloth.pointer.y + (1 - root.pointer.y / root.height - cloth.pointer.y) * 0.08);
        }
    }
}
