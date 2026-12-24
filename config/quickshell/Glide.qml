// A number that follows its target like something with weight.
//
// A NumberAnimation has to forget how fast it was going whenever the target changes
// half way, which is what makes an interface feel stiff under quick hands. This is a
// spring: it starts from rest, carries its speed into every new target and settles
// without a hard stop. Bind `to`, draw from `value`.
//
// The spring is solved exactly for the time that passed, so it looks the same at 60
// and 144 frames per second and a late frame never makes it jump past its place.
import QtQuick
import "Services"

FrameAnimation {
    id: root

    property real to: 0
    property real value: 0
    // How long the move feels, in ms. The last bit of settling comes on top.
    property int response: 500
    // 0 never passes the target; 0.2 is a hint of life for something touched.
    property real bounce: 0
    // While false the value simply is the target: first layout, a hand dragging.
    property bool enabled: true
    // How close counts as arrived. Pixels by default, smaller for 0..1 values.
    property real rest: 0.05
    property real velocity: 0
    property bool ready: false

    // A push from outside, for things that answer without going anywhere.
    function kick(speed: real): void {
        if (Motion.duration(1) === 0) return;
        velocity += speed;
        running = true;
    }
    function snap(): void { running = false; velocity = 0; value = to; }
    function follow(): void {
        if (!ready || !enabled || Motion.duration(1) === 0) snap();
        else if (value !== to) running = true;
    }

    running: false
    onToChanged: follow()
    onEnabledChanged: if (!enabled) snap()
    Component.onCompleted: { snap(); ready = true; }

    onTriggered: {
        const t = Math.min(0.05, Math.max(0.001, frameTime));
        const w = 2 * Math.PI / (Math.max(40, response) / 1000);
        const z = 1 - Math.min(0.9, Math.max(0, bounce));
        const x = value - to, v = velocity, fade = Math.exp(-z * w * t);
        let next, speed;
        if (z === 1) {
            const c = v + w * x;
            next = (x + c * t) * fade;
            speed = (v - w * c * t) * fade;
        } else {
            const d = w * Math.sqrt(1 - z * z), c = (v + z * w * x) / d;
            const cos = Math.cos(d * t), sin = Math.sin(d * t);
            next = (x * cos + c * sin) * fade;
            speed = (c * d - z * w * x) * cos * fade - (x * d + z * w * c) * sin * fade;
        }
        velocity = speed;
        if (Math.abs(next) < rest && Math.abs(speed) < rest * w) snap();
        else value = to + next;
    }
}
