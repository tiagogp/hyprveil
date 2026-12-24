// The moving veil on the desktop, one per monitor. It sits right over the still
// picture that hyprpaper or swaybg shows: if this shell stops, or there is no GPU,
// the still one is simply what is left.
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import ".."
import "../Services"

Scope {
    id: root

    property var saved: ({})
    // The lock covers the desktop and draws its own.
    property bool covered: false

    FileView {
        path: (Quickshell.env("HYPRVEIL_STATE_HOME")
            || (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/hyprveil")
            + "/wallpapers.json"
        watchChanges: true
        // Known before the first frame: a new accent reloads the whole shell, and the
        // veil must not start over every time.
        blockLoading: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: { try { root.saved = JSON.parse(text()); } catch (_) {} }
    }

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: win
            required property var modelData
            readonly property var chosen: root.saved.monitors?.[modelData.name] ?? root.saved.fallback ?? null
            readonly property var veil: Veils.at(chosen?.path ?? "")
            readonly property var monitor: Hyprland.monitorFor(modelData)
            // The last one stays while it dissolves.
            property var shown: null
            onVeilChanged: if (veil) shown = veil

            screen: modelData
            visible: veil !== null || cloth.reveal > 0
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            WlrLayershell.namespace: "hyprveil-veil"
            WlrLayershell.layer: WlrLayer.Bottom
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            Veil {
                id: cloth
                anchors.fill: parent
                accent: win.shown?.accent ?? "#e7a08f"
                deep: win.shown?.deep ?? "#4d2a2e"
                running: Veils.moving && !root.covered && !(win.monitor?.activeWorkspace?.hasFullscreen ?? false)
                pointer: hand.hovered ? hand.point.position : null
                reveal: win.veil !== null ? 1 : 0
                Behavior on reveal { enabled: cloth.settled; NumberAnimation { duration: Motion.duration(900); easing.type: Easing.InOutSine } }
                HoverHandler { id: hand }
            }
        }
    }
}
