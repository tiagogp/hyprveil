// Items arriving one after the other instead of all at once.
//
// One clock for the whole group: each item asks at(position) how far along it is
// (0 hidden, 1 in place) and offset(position) how far it still has to travel.
// Bindings on those two are all an item needs. Resting state is "in place", so a
// group nobody plays is simply visible, and reduced motion skips straight to it.
import QtQuick
import "Services"

Item {
    id: root

    // From rest instead of at once, for the lock and the login.
    property bool soft: false
    property int stagger: 34
    property int length: 480
    property real travel: Tokens.spacing6
    // Later items arrive together, so a long list never keeps anyone waiting.
    property int last: 8
    readonly property int total: length + stagger * last
    property real clock: total

    visible: false

    function at(position: int): real {
        const t = Math.max(0, Math.min(1, (clock - Math.min(position, last) * stagger) / length));
        if (!soft) return 1 - Math.pow(1 - t, 4);
        // The same path as Glide's spring: from rest, no hard stop.
        return (1 - (1 + 8 * t) * Math.exp(-8 * t)) / (1 - 9 * Math.exp(-8));
    }
    function offset(position: int): real { return (1 - at(position)) * travel; }

    function hide(): void { run.stop(); if (Motion.duration(1) > 0) clock = 0; }
    function play(): void {
        if (Motion.duration(1) === 0) { clock = total; return; }
        run.restart();
    }

    NumberAnimation { id: run; target: root; property: "clock"; from: 0; to: root.total; duration: root.total }
}
