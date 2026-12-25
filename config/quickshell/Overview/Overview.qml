// The window overview (exposé).
//
// The bar's clock replaced a Waybar module; this replaces the one thing rofi
// could only fake — a window switcher that shows the windows. rofi -show window
// is a text list of titles; this lays every open window out as a live tile you
// can point at, across every workspace at once, which is what "where did that
// window go" actually needs.
//
// A full-screen modal like the cheatsheet and the pickers: it covers the
// output, dims the desktop, and holds the keyboard so the search field has it
// from the first keystroke. The tiles are the surfaces — there is no card
// behind them — so the layout reads as the desktop spread out rather than a
// dialog listing it.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import "../Services"
import ".."

Scope {
    id: root

    property bool open: false
    property string query: ""
    property int selected: 0
    onQueryChanged: selected = 0
    onWindowsChanged: selected = Math.max(0, Math.min(selected, windows.length - 1))

    // Every open window, filtered by the search box and ordered by workspace
    // then title so the grid does not reshuffle on every keystroke for reasons
    // the eye cannot follow.
    readonly property var windows: {
        const q = root.query.trim().toLowerCase();
        const list = Hyprland.toplevels.values.filter(t => {
            if (!t) return false;
            if (q === "") return true;
            const title = (t.title ?? "").toLowerCase();
            const cls = (t.lastIpcObject?.class ?? "").toLowerCase();
            return title.indexOf(q) !== -1 || cls.indexOf(q) !== -1;
        });
        return list.slice().sort((a, b) => {
            const wa = a.workspace?.id ?? 0;
            const wb = b.workspace?.id ?? 0;
            if (wa !== wb) return wa - wb;
            return (a.title ?? "").localeCompare(b.title ?? "");
        });
    }

    function activate(toplevel): void {
        if (toplevel) Compositor.dispatchTo("focuswindow", toplevel);
        root.open = false;
    }

    onOpenChanged: {
        if (open) {
            root.query = "";
            root.selected = 0;
            // The toplevel set is a snapshot; refresh so a window opened since
            // the last event is in the grid the moment the overview appears.
            Hyprland.refreshToplevels();
        }
    }

    PanelWindow {
        id: win
        visible: reveal.shown
        anchors { top: true; bottom: true; left: true; right: true }
        // A transient modal must not push the bar and dock out of their space.
        exclusionMode: ExclusionMode.Ignore

        color: "transparent"
        WlrLayershell.namespace: "hyprveil-overview"
        WlrLayershell.layer: WlrLayer.Overlay
        // Exclusive: the search field is the primary control and must own the
        // keyboard from the moment the overview opens.
        WlrLayershell.keyboardFocus: root.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        mask: root.open ? null : closing
        Region { id: closing }

        Reveal {
            enterDuration: Tokens.dur3
            id: reveal
            anchors.fill: parent
            open: root.open
            dim: 0.6
            onDismissed: root.open = false
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: Tokens.spacing8
            spacing: Tokens.spacing4

            // Below the bar, which stays on screen behind the scrim.
            anchors.topMargin: Tokens.spacing8 * 2 + Tokens.spacing4
            opacity: reveal.value
            scale: 0.96 + 0.04 * reveal.value

            // Search pill. Same shape as the cheatsheet's so the two modals
            // share one search affordance rather than inventing a second.
            Rectangle {
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: Math.min(460, win.width - Tokens.spacing8 * 2)
                implicitHeight: 44
                radius: Tokens.radiusSm
                color: Qt.alpha(Tokens.base, 0.85)
                border.width: search.activeFocus ? 2 : 0
                border.color: Accent.accent

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: Tokens.spacing3
                    anchors.rightMargin: Tokens.spacing3
                    spacing: Tokens.spacing2

                    Glyph {
                        text: "\u{f0349}"
                        size: Tokens.iconSm
                        color: Tokens.dim
                    }

                    TextInput {
                        id: search
                        renderType: Text.CurveRendering
                        Layout.fillWidth: true
                        focus: true
                        Accessible.role: Accessible.EditableText
                        Accessible.name: "Buscar janelas"
                        color: Tokens.text
                        font.family: Tokens.fontUi
                        font.pixelSize: Tokens.textSm
                        selectionColor: Accent.accentSoft
                        selectedTextColor: Tokens.text
                        clip: true
                        onTextChanged: root.query = text
                        Keys.onEscapePressed: root.open = false
                        // Enter commits to the ringed window: the first match
                        // until the arrows say otherwise.
                        Keys.onReturnPressed:
                            if (root.windows.length > 0) root.activate(root.windows[root.selected])
                        Keys.onPressed: event => {
                            const typing = search.text !== "";
                            let next = root.selected;
                            if (event.key === Qt.Key_Down) next += flow.columns;
                            else if (event.key === Qt.Key_Up) next -= flow.columns;
                            else if (event.key === Qt.Key_Right && !typing) next += 1;
                            else if (event.key === Qt.Key_Left && !typing) next -= 1;
                            else return;
                            event.accepted = true;
                            if (next < 0 || next >= root.windows.length) return;
                            root.selected = next;
                            const top = flow.y + Math.floor(next / flow.columns) * (flow.tileHeight + flow.spacing);
                            flick.contentY = Math.max(0, Math.min(top, Math.max(flick.contentY, top + flow.tileHeight - flick.height)));
                        }

                        Connections {
                            target: root
                            function onOpenChanged() {
                                if (root.open) search.text = "";
                            }
                        }

                        Text {
                            renderType: Text.CurveRendering
                            anchors.fill: parent
                            visible: search.text === ""
                            text: "Buscar janelas"
                            font: search.font
                            color: Tokens.dim
                            verticalAlignment: Text.AlignVCenter
                        }
                    }
                }
            }

            // The grid. Wraps and scrolls rather than shrinking the tiles, so a
            // preview stays legible whether there are three windows or thirty.
            Flickable {
                id: flick
                Layout.fillWidth: true
                Layout.fillHeight: true
                visible: root.windows.length > 0
                clip: true
                contentWidth: width
                contentHeight: Math.max(height, flow.implicitHeight)
                boundsBehavior: Flickable.StopAtBounds
                MouseArea { width: flick.width; height: flick.contentHeight; onClicked: root.open = false }

                Flow {
                    id: flow
                    // A few windows get large previews, many get more columns.
                    readonly property int tileWidth: Math.min(flick.width,
                        root.windows.length <= 2 ? 480 : root.windows.length <= 6 ? 380 : 264)
                    readonly property int tileHeight: Math.round(tileWidth * 0.72)
                    readonly property int columns: Math.max(1, Math.min(root.windows.length,
                        Math.floor((flick.width + spacing) / (tileWidth + spacing))))
                    width: columns * (tileWidth + spacing) - spacing
                    x: Math.max(0, (flick.width - width) / 2)
                    y: Math.max(0, (flick.height - implicitHeight) / 2)
                    spacing: Tokens.spacing4

                    Repeater {
                        model: root.windows

                        WindowTile {
                            required property var modelData
                            required property int index
                            width: flow.tileWidth
                            height: flow.tileHeight
                            selected: root.selected === index
                            onHovered: root.selected = index
                            toplevel: modelData
                            onActivated: root.activate(modelData)
                        }
                    }
                }
            }

            // Empty state — no windows at all, or none matching the query.
            Text {
                Layout.alignment: Qt.AlignHCenter
                Layout.fillHeight: true
                verticalAlignment: Text.AlignVCenter
                renderType: Text.CurveRendering
                visible: root.windows.length === 0
                text: root.query.trim() === ""
                    ? "Nenhuma janela aberta"
                    : "Nenhuma janela com “" + root.query + "”"
                font.family: Tokens.fontUi
                font.pixelSize: Tokens.textSm
                color: Tokens.dim
            }
        }
    }

    IpcHandler {
        target: "overview"

        function toggle(): string {
            root.open = !root.open;
            return root.open ? "open" : "closed";
        }
        function open(): string { root.open = true; return "open"; }
        function close(): string { root.open = false; return "closed"; }
    }
}
