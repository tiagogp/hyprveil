// The password field of the lock and the login. Drawing only: the surface that
// owns the keyboard owns the text and hands over how many characters it has.
//
// Nothing in it is switched on or off. Words, dots and icons cross over, and every
// move is a spring that carries its speed, so fast typing reads as one motion.
import QtQuick
import "Services"

Rectangle {
    id: root

    property int count: 0
    property bool busy: false
    property bool live: false
    // Accepted: the arrow turns into a check while the screen leaves.
    property bool done: false
    property string failure: ""
    property string busyText: "Verificando"
    property string prompt: "Digite a senha"
    signal submitted()
    function shake(): void { if (Motion.duration(1) > 0) refusal.restart(); }

    // The owner forgets the text as soon as it is sent. The dots stay until there
    // is an answer: that is what is being checked.
    property int shown: 0
    readonly property bool waiting: busy || done
    function sync(): void { if (!waiting) shown = count; }
    onCountChanged: {
        // Every key gets an answer, so typing blind still feels connected.
        if (count > 0 && !waiting) pulse.kick(16);
        Qt.callLater(root.sync);
    }
    // Later, because the owner changes several of these in a row.
    onWaitingChanged: Qt.callLater(root.sync)

    Glide { id: pulse; to: 0; rest: 0.004; response: 340 }
    readonly property real beat: Math.min(1.4, Math.max(0, pulse.value))

    implicitWidth: 300
    implicitHeight: 46
    scale: 1 + 0.010 * beat
    radius: Tokens.radiusMd
    color: Qt.tint(Qt.alpha(Tokens.glass, 0.55 + 0.10 * beat), Qt.alpha(Tokens.error, 0.22 * refusal.glow))
    border.width: 1
    border.color: failure !== "" ? Tokens.error : live ? Accent.accent : Qt.rgba(1, 1, 1, 0.12)
    Behavior on border.color { ColorAnimation { duration: Motion.duration(380); easing.type: Easing.InOutSine } }

    // A head shake: one wave that dies out, instead of steps from side to side.
    NumberAnimation {
        id: refusal
        property real clock: 1
        readonly property real glow: clock >= 1 ? 0 : Math.min(1, clock * 7) * Math.pow(1 - clock, 1.6)
        target: refusal
        property: "clock"
        from: 0
        to: 1
        duration: 640
    }
    // A Translate, because x belongs to the layout around it.
    transform: Translate {
        x: refusal.clock >= 1 ? 0 : -13 * Math.sin(refusal.clock * 6 * Math.PI) * Math.pow(1 - refusal.clock, 2)
    }

    component Words: Text {
        property bool on: false
        // Clear of the caret.
        x: 7
        anchors.verticalCenter: parent.verticalCenter
        width: Math.min(implicitWidth, parent.width - x)
        renderType: Text.CurveRendering
        font.family: Tokens.fontUi
        font.pixelSize: Tokens.textSm
        color: Tokens.dim
        elide: Text.ElideRight
        textFormat: Text.PlainText
        opacity: on ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Motion.duration(260); easing.type: Easing.InOutSine } }
    }

    Item {
        id: line
        anchors { left: parent.left; right: go.left; top: parent.top; bottom: parent.bottom }
        anchors.leftMargin: Tokens.spacing4
        anchors.rightMargin: Tokens.spacing2
        readonly property bool empty: root.shown === 0

        Words { on: line.empty && !root.waiting && root.failure === ""; text: root.prompt }
        // Only without dots to show it, as with a fingerprint.
        Words { on: line.empty && root.waiting; text: root.busyText }
        Words {
            on: line.empty && !root.waiting && root.failure !== ""
            color: Tokens.error
            // Stays readable while it fades out.
            property string last: ""
            text: root.failure || last
            onTextChanged: if (root.failure !== "") last = root.failure
        }

        // Light passing through the dots while the password is checked, the way it
        // crosses the mark at boot.
        property real light: 0
        NumberAnimation on light {
            running: root.busy && !line.empty && Motion.duration(1) > 0
            loops: Animation.Infinite
            from: 0; to: 1
            duration: 1500
        }
        property real glow: root.busy ? 1 : 0
        Behavior on glow { NumberAnimation { duration: Motion.duration(380); easing.type: Easing.InOutSine } }

        // Eighteen at most, so the field never shows more than "long enough". All
        // exist from the start: erasing is drawn as well as typing.
        Row {
            id: dots
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            Repeater {
                model: 18
                Item {
                    id: slot
                    required property int index
                    readonly property bool filled: index < root.shown
                    Glide {
                        id: grow
                        to: slot.filled ? 1 : 0
                        rest: 0.004
                        response: slot.filled ? 300 : 240
                        bounce: slot.filled ? 0.22 : 0
                    }
                    width: (7 + Tokens.spacing1h) * Math.max(0, grow.value)
                    height: 7
                    Rectangle {
                        width: 7
                        height: 7
                        radius: width / 2
                        antialiasing: true
                        color: Tokens.text
                        scale: Math.max(0, grow.value)
                        readonly property real wave: 0.5 + 0.5 * Math.cos(2 * Math.PI * (line.light - slot.index * 0.085))
                        opacity: Math.min(1, Math.max(0, grow.value)) * (1 - 0.7 * line.glow * (1 - wave))
                        y: -1.5 * line.glow * wave
                    }
                }
            }
        }
        // Accent border: the field is live. Caret: it is waiting on you.
        Rectangle {
            id: caret
            // Carried by the dots, so it moves exactly as they do.
            x: dots.width > 0.5 ? dots.width : 0
            anchors.verticalCenter: parent.verticalCenter
            width: 2
            height: Tokens.textSm + 4
            radius: 1
            color: Accent.accent
            readonly property bool on: root.live && !root.waiting && root.failure === ""
            property real shine: on ? 1 : 0
            Behavior on shine { NumberAnimation { duration: Motion.duration(180); easing.type: Easing.InOutSine } }
            property real breath: 1
            // Full while typing, breathing when left alone.
            opacity: shine * Math.max(breath, Math.min(1, root.beat * 3))
            SequentialAnimation {
                running: caret.on && Motion.duration(1) > 0
                loops: Animation.Infinite
                onStopped: caret.breath = 1
                NumberAnimation { target: caret; property: "breath"; from: 1; to: 0.1; duration: 620; easing.type: Easing.InOutSine }
                NumberAnimation { target: caret; property: "breath"; to: 1; duration: 620; easing.type: Easing.InOutSine }
            }
        }
    }

    Rectangle {
        id: go
        readonly property bool ready: root.count > 0 && !root.busy
        anchors { right: parent.right; rightMargin: Tokens.spacing1h; verticalCenter: parent.verticalCenter }
        width: 34
        height: 34
        radius: Tokens.inner(root.radius, Tokens.spacing1h)
        color: ready || root.done ? Accent.accent : Tokens.control
        Behavior on color { ColorAnimation { duration: Motion.duration(380); easing.type: Easing.InOutSine } }
        Glide {
            id: give
            to: press.pressed ? 0.9 : 1
            rest: 0.0005
            response: press.pressed ? 160 : 360
            bounce: press.pressed ? 0 : 0.25
        }
        scale: give.value

        component Face: Item {
            id: face
            property bool on: false
            anchors.fill: parent
            Glide { id: turn; to: face.on ? 1 : 0; rest: 0.004; response: 340 }
            opacity: Math.max(0, turn.value)
            scale: 0.7 + 0.3 * turn.value
        }
        Face {
            on: !root.waiting
            Glyph { anchors.centerIn: parent; text: "\u{f0054}"; size: Tokens.iconSm; color: go.ready ? Accent.accentFg : Tokens.dim }
        }
        Face {
            on: root.done
            Glyph { anchors.centerIn: parent; text: "\u{f012c}"; size: Tokens.iconSm; color: Accent.accentFg }
        }
        Face {
            on: root.busy && !root.done
            Row {
                anchors.centerIn: parent
                spacing: 3
                Repeater {
                    model: 3
                    Rectangle {
                        required property int index
                        width: 3
                        height: 3
                        radius: height / 2
                        color: Tokens.text
                        opacity: 0.65 + 0.35 * Math.cos(2 * Math.PI * (step.clock - index * 0.16))
                    }
                }
            }
            NumberAnimation {
                id: step
                property real clock: 0
                target: step
                property: "clock"
                running: root.busy && Motion.duration(1) > 0
                loops: Animation.Infinite
                from: 0
                to: 1
                duration: 1200
            }
        }
        MouseArea {
            id: press
            anchors.fill: parent
            enabled: go.ready
            cursorShape: Qt.PointingHandCursor
            onClicked: root.submitted()
        }
    }
}
