// The dither choice kept by glass.sh, for the screens that draw their own
// backdrop: the lock, the resting screen and the login.
pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property string blur: "medium"
    property string dither: "default" // off | default | custom
    property int strength: 55         // percent
    property int dot: 3
    property int barDot: 3

    readonly property bool dotted: dither !== "off"
    readonly property int activeStrength: dither === "custom" ? strength : 55
    readonly property int activeDot: dither === "custom" ? dot : 3

    // The login runs as another user and reads what login-sync.sh shared.
    readonly property bool login: (Quickshell.env("HYPRVEIL_LOGIN_READY") ?? "") !== ""

    function load(text: string): void {
        const [blur, dither, strength, dot, bar] = text.trim().split(/\s+/);
        if (["none", "light", "medium", "strong"].includes(blur)) root.blur = blur;
        if (["off", "default", "custom"].includes(dither)) root.dither = dither;
        const number = (value, low, high, fallback) => /^\d{1,3}$/.test(value ?? "")
            ? Math.max(low, Math.min(high, Number(value))) : fallback;
        root.strength = number(strength, 5, 100, root.strength);
        root.dot = number(dot, 1, 8, root.dot);
        root.barDot = number(bar, 0, 8, root.barDot);
    }

    FileView {
        id: file
        path: root.login ? "/var/lib/hyprveil-login/glass"
            : (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/hyprveil/glass"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.load(text())
    }
}
