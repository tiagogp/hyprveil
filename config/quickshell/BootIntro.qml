// The boot animation carried into the login screen: the last second of its loop, then
// the mark comes apart over the wallpaper. The pictures are the boot theme's own, in
// the same place and size, and also work without a graphics card.
import QtQuick
import QtQuick.Window

Item {
    id: root

    readonly property int loopFirst: 90
    readonly property int loopFrames: 30
    readonly property int leaveFrames: 48
    property bool active: false
    property bool started: false
    // -1 before the first picture.
    property int loopFrame: -1
    property int leaveFrame: -1
    property real since: 0
    property int loopLoaded: 0
    property int leaveLoaded: 0
    signal leaving()

    function skip(): void {
        if (!root.active || root.leaveFrame >= 0) return;
        root.leaveFrame = 0;
        root.since = Date.now();
        root.leaving();
    }

    visible: active || ground.opacity > 0

    Rectangle {
        id: ground
        anchors.fill: parent
        // The boot theme's background, so the change of screens does not flash.
        color: "#151619"
        opacity: root.active && root.leaveFrame < 0 ? 1 : 0
        Behavior on opacity {
            enabled: root.leaveFrame >= 0
            NumberAnimation { duration: 800; easing.type: Easing.InOutSine }
        }
    }

    // Loaded ahead and only shown in turn: decoding on time would stutter.
    component Frame: Image {
        asynchronous: true
        anchors.centerIn: parent
        // Half size on 1080 lines, like the boot theme, and scaled while decoding:
        // smoother than shrinking it on every frame.
        readonly property real fit: Math.min(1, root.height * Screen.devicePixelRatio / 2160)
        sourceSize.width: Math.floor(natural * fit)
        width: Math.floor(natural * fit) / Screen.devicePixelRatio
        fillMode: Image.PreserveAspectFit
        property int natural: 452
        readonly property bool settled: status === Image.Ready || status === Image.Error
    }

    Item {
        anchors.fill: parent
        opacity: root.loopFrame < 0 && root.leaveFrame < 0 ? 0 : 1
        Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutSine } }
        Repeater {
            model: root.active ? root.loopFrames : 0
            Frame {
                required property int index
                source: Qt.resolvedUrl("intro/loop-" + (root.loopFirst + index) + ".png")
                onSettledChanged: if (settled) root.loopLoaded++
                visible: root.leaveFrame < 0 && index === Math.max(0, root.loopFrame)
            }
        }
        Repeater {
            model: root.active && (root.started || root.leaveFrame >= 0) ? root.leaveFrames : 0
            Frame {
                required property int index
                natural: 488
                source: Qt.resolvedUrl("intro/leave-" + index + ".png")
                onSettledChanged: if (settled) root.leaveLoaded++
                visible: index === root.leaveFrame
            }
        }
    }

    // Starts with its pictures loaded, or after a while regardless: nothing here may
    // keep the login away. The ending loads while the loop plays.
    readonly property bool ready: active && loopLoaded >= loopFrames
    onReadyChanged: if (ready) begin()
    Timer { interval: 1500; running: root.active; onTriggered: root.begin() }
    function begin(): void {
        if (root.started) return;
        root.started = true;
        root.since = Date.now();
    }

    Timer {
        interval: 16
        repeat: true
        running: root.active && (root.started || root.leaveFrame >= 0)
        onTriggered: {
            const passed = Date.now() - root.since;
            if (root.leaveFrame < 0) {
                const next = Math.floor(passed * 30 / 1000);
                if (next < root.loopFrames) root.loopFrame = next;
                else if (root.leaveLoaded >= root.leaveFrames || next >= root.loopFrames + 20) root.skip();
                else root.loopFrame = root.loopFrames - 1;
            } else {
                const next = Math.floor(passed * 60 / 1000);
                root.leaveFrame = Math.min(next, root.leaveFrames - 1);
                if (next >= root.leaveFrames && ground.opacity === 0) root.active = false;
            }
        }
    }
}
