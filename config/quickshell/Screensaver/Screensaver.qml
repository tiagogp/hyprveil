// The resting screen: the wallpaper, the time and what is playing, shown by
// hypridle a while before the lock. It is not a lock and never pretends to be
// one: any key, click or movement takes you straight back to your windows.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import ".."
import "../Services"

Scope {
    id: root

    property bool open: false
    // The lock's wallpaper, so resting and locking look like one thing.
    property string wallpaper: ""
    property bool blocked: false
    onBlockedChanged: if (blocked) open = false

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: win
            required property var modelData
            screen: modelData
            // Under the lock there is nothing to fade out for.
            visible: reveal.shown && !root.blocked
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            WlrLayershell.namespace: "hyprveil-screensaver"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: root.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
            // On its way out it must not swallow what comes next.
            mask: root.open ? null : closing
            Region { id: closing }

            Reveal {
                id: reveal
                anchors.fill: parent
                open: root.open
                enterDuration: 1200
                exitDuration: Tokens.dur3
            }

            Item {
                anchors.fill: parent
                opacity: reveal.value
                focus: true
                Keys.onPressed: event => { event.accepted = true; root.open = false; }

                Backdrop {
                    anchors.fill: parent
                    source: win.visible && root.wallpaper !== ""
                        ? "file://" + root.wallpaper.split("/").map(encodeURIComponent).join("/") : ""
                    wash: 0.58
                }

                // Moves a little every minute, so no pixel stays lit for hours.
                Item {
                    id: drift
                    anchors.fill: parent
                    readonly property int minute: Time.today.getMinutes()
                    transform: Translate {
                        x: Math.round(Math.sin(drift.minute * 1.7) * 28)
                        y: Math.round(Math.cos(drift.minute * 2.3) * 22)
                        Behavior on x { NumberAnimation { duration: Motion.duration(4000); easing.type: Easing.InOutSine } }
                        Behavior on y { NumberAnimation { duration: Motion.duration(4000); easing.type: Easing.InOutSine } }
                    }

                    BigClock {
                        anchors.centerIn: parent
                        size: Math.min(168, win.height * 0.17)
                    }
                    RowLayout {
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: Tokens.spacing8 * 2
                        visible: Players.playing
                        spacing: Tokens.spacing2
                        Glyph { text: "\u{f075a}"; size: Tokens.iconSm; color: Accent.accentOnChrome }
                        Text {
                            renderType: Text.CurveRendering
                            textFormat: Text.PlainText
                            Layout.maximumWidth: win.width * 0.5
                            text: [Players.current?.trackTitle, Players.current?.trackArtist].filter(t => t).join(" · ")
                            elide: Text.ElideRight
                            font.family: Tokens.fontUi
                            font.pixelSize: Tokens.textMd
                            color: Tokens.muted
                        }
                    }
                }

                MouseArea {
                    id: watcher
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.AllButtons
                    cursorShape: Qt.BlankCursor
                    // The first position arrives with the window, not the hand.
                    property var origin: null
                    onEntered: origin = null
                    onPositionChanged: mouse => {
                        if (!root.open) return;
                        if (origin === null) origin = Qt.point(mouse.x, mouse.y);
                        else if (Math.abs(mouse.x - origin.x) + Math.abs(mouse.y - origin.y) > 8) root.open = false;
                    }
                    onPressed: root.open = false
                    onWheel: root.open = false
                    Connections { target: root; function onOpenChanged() { watcher.origin = null; } }
                }
            }
        }
    }

    IpcHandler {
        target: "screensaver"
        function open(): string {
            if (root.blocked) return "locked";
            root.open = true;
            return "open";
        }
        function close(): string { root.open = false; return "closed"; }
    }
}
