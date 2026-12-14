pragma Singleton

import Quickshell
import Quickshell.Hyprland
import "DisplayPolicy.js" as DisplayPolicy

Singleton {
    // All popup geometry is in ShellScreen logical pixels. Do not apply the
    // monitor's scale again: Qt/Wayland already does that conversion.
    readonly property var popupScreen: DisplayPolicy.resolve(
        Quickshell.screens,
        Settings.preferences.popupMonitor ?? "focused",
        Hyprland.focusedMonitor?.name
            ?? Hyprland.monitors.values.find(m => m.focused)?.name
            ?? "")
}
