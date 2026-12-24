// The veils that come with Hyprveil. Each is an ordinary picture among the
// wallpapers (assets/veil/render.py draws them from the shader), so everything
// that handles a wallpaper handles it too; where there is a GPU, the shell puts
// the moving one in its place.
pragma Singleton

import QtQuick
import Quickshell

Singleton {
    id: root

    readonly property var known: ({
        terracota: { name: "Véu Terracota", accent: "#e7a08f", deep: "#4d2a2e" },
        mare: { name: "Véu Maré", accent: "#8fb7f2", deep: "#1c2f66" },
        musgo: { name: "Véu Musgo", accent: "#b5cf8b", deep: "#2b4230" },
        orquidea: { name: "Véu Orquídea", accent: "#cfa2e8", deep: "#432a63" }
    })
    // Off for people who asked for less motion, and on battery.
    readonly property bool wanted: Settings.wallpaper.live ?? true
    readonly property bool moving: wanted && !Motion.reduced && !CalmMode.pauseAnimations && !CalmMode.onBattery

    // The veil behind a wallpaper path, or null for any other picture.
    function at(path: string): var {
        const found = /\/hypr\/wallpapers\/veu-([a-z]+)\.jpg$/.exec(path);
        return found ? root.known[found[1]] ?? null : null;
    }
}
