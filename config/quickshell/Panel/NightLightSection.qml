// Night light, toggling the hyprsunset daemon via nightlight.sh.
//
// No separate service singleton: like PowerProfileSection, the system tool
// (hyprsunset via nightlight.sh) stays the source of truth and this just
// mirrors its running/not-running state and asks for a change on click.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import ".."

Section {
    id: root

    glyph: "\u{f0599}"
    title: "Luz noturna"

    readonly property string scriptPath: Quickshell.env("HOME") + "/.config/hypr/scripts/nightlight.sh"
    // "on" | "off" | "missing" (hyprsunset not installed)
    property string state: "off"
    readonly property bool available: root.state !== "missing"

    function refresh() {
        checker.running = true;
    }

    Process {
        id: checker
        command: [root.scriptPath, "status"]
        stdout: StdioCollector {
            onStreamFinished: root.state = text.trim()
        }
    }

    function toggle(on) {
        if (!available || setter.running) return;
        setter.nextState = on ? "on" : "off";
        setter.running = true;
    }

    Process {
        id: setter
        property string nextState: "off"
        command: [root.scriptPath, nextState]
        onRunningChanged: if (!running) root.refresh()
    }

    Component.onCompleted: root.refresh()

    showHeader: false

    SettingRow {
        label: root.title
        description: root.available ? "Cores mais quentes para descansar os olhos"
            : "Instale o hyprsunset para usar a luz noturna"
        enabled: root.available
        Toggle {
            accessibleName: root.title
            checked: root.state === "on"
            onToggled: value => root.toggle(value)
        }
    }
}
