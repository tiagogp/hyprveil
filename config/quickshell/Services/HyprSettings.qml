// Displays, input and idle timers, read and written through hypr-settings.sh.
//
// The script owns the files because `hyprveil setup` shares them; this only
// mirrors its state. Display changes are a preview until confirmed: a mode the
// monitor cannot show would otherwise leave nobody able to click "undo".
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

Singleton {
    id: root

    readonly property string script: Quickshell.env("HOME") + "/.config/hypr/scripts/hypr-settings.sh"
    readonly property int confirmSeconds: 15

    property var values: ({})
    property var monitors: []
    property string error: ""
    // Seconds left to keep a display preview; 0 when nothing is pending.
    property int countdown: 0
    property var queue: []

    function refresh(): void { reader.running = true; refreshMonitors(); }
    function refreshMonitors(): void { monitorReader.running = true; }

    function run(args: var): void {
        root.queue = root.queue.concat([args]);
        root.next();
    }
    function next(): void {
        if (writer.running || root.queue.length === 0) return;
        writer.command = [root.script].concat(root.queue[0]);
        root.queue = root.queue.slice(1);
        writer.running = true;
    }

    function set(key: string, value: var): void {
        root.error = "";
        // Optimistic, so a stepper does not wait for Hyprland's reload.
        root.values = Object.assign({}, root.values, { [key]: value });
        root.run(["set", key, String(value)]);
    }

    // Keys that only make sense together (layout and variant) in one reload.
    function setMany(patch: var): void {
        root.error = "";
        root.values = Object.assign({}, root.values, patch);
        root.run(["set"].concat(...Object.keys(patch).map(key => [key, String(patch[key])])));
    }

    function apply(name: string, patch: var): void {
        const monitor = root.monitors.find(m => m.name === name);
        if (!monitor) return;
        root.error = "";
        const next = Object.assign({}, monitor, patch);
        if (next.disabled) root.run(["monitor", name, "disable"]);
        else root.run(["monitor", name, next.mode || "preferred",
            monitor.disabled ? "auto" : Math.round(next.x) + "x" + Math.round(next.y),
            String(next.scale || 1), String(next.transform)]);
        root.countdown = root.confirmSeconds;
    }
    function keep(): void { root.countdown = 0; root.run(["monitors-save"]); }
    function revert(): void { root.countdown = 0; root.run(["monitors-revert"]); }

    Timer {
        interval: 1000
        repeat: true
        running: root.countdown > 0
        onTriggered: if (--root.countdown === 0) root.revert()
    }

    Timer { id: settle; interval: 400; onTriggered: root.refreshMonitors() }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name.startsWith("monitoradded") || event.name.startsWith("monitorremoved")) settle.restart();
        }
    }

    Process {
        id: reader
        command: [root.script, "get"]
        stdout: StdioCollector {
            onStreamFinished: { try { root.values = JSON.parse(text); } catch (_) {} }
        }
    }

    Process {
        id: monitorReader
        command: ["hyprctl", "monitors", "all", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                let list;
                try { list = JSON.parse(text); } catch (_) { return; }
                root.monitors = list.map(m => ({
                    name: m.name,
                    label: [m.make, m.model].filter(t => t).join(" ") || m.name,
                    disabled: m.disabled ?? false,
                    width: m.width, height: m.height, x: m.x, y: m.y,
                    scale: m.scale, transform: m.transform,
                    mode: m.width > 0 ? m.width + "x" + m.height + "@" + m.refreshRate.toFixed(2) : "",
                    // "1920x1080@60.00Hz", largest and fastest first, no repeats.
                    modes: Array.from(new Set((m.availableModes ?? []).map(t => t.replace(/Hz$/, ""))))
                        .sort((a, b) => {
                            const [aw, ah, ar] = a.split(/[x@]/).map(Number), [bw, bh, br] = b.split(/[x@]/).map(Number);
                            return bw * bh - aw * ah || br - ar;
                        })
                })).sort((a, b) => a.x - b.x || a.name.localeCompare(b.name));
            }
        }
    }

    Process {
        id: writer
        stderr: StdioCollector { id: failure }
        onExited: (code, status) => {
            if (code !== 0 || status !== 0) {
                root.error = "O Hyprland não aceitou esta mudança." + (failure.text.trim() ? " " + failure.text.trim() : "");
                if (writer.command[1] === "monitor") root.countdown = 0;
                reader.running = true;
            }
            if (writer.command[1].startsWith("monitor")) settle.restart();
            Qt.callLater(root.next);
        }
    }
}
