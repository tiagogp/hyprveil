// The login screen's Accent. The shell's own is generated in the user's
// configuration, and the login must never run code a user can write, so this
// one only reads colors and ignores anything else.
pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root
    property color accent: "#d86a04"
    readonly property color accentHover: Qt.lighter(accent, 1.12)
    readonly property color accentSoft: Qt.rgba(accent.r, accent.g, accent.b, 0.18)
    readonly property color accentFg: "#f5f5f7"
    readonly property real chromeAlpha: 0.80
    property color accentOnChrome: accent
    readonly property color dimOnChrome: "#a9a6a1"

    FileView {
        path: "/var/lib/hyprveil-login/accent"
        blockLoading: true // the first frame already has the right color
        Component.onCompleted: text()
        onLoaded: {
            const [base, chrome] = text().trim().split(/\s+/);
            if (/^#[0-9a-fA-F]{6}$/.test(base ?? "")) root.accent = base;
            if (/^#[0-9a-fA-F]{6}$/.test(chrome ?? "")) root.accentOnChrome = chrome;
        }
    }
}
