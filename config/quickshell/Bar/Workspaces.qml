// Workspace pills, 1-5 persistent.
//
// The Waybar module polled nothing and was fine, but it also could not show
// anything but the id. This reads Hyprland's workspace list in-process, so an
// occupied-but-inactive workspace can be dimmed rather than hidden.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Widgets
import ".."
import "../Services"

RowLayout {
    id: root

    // Zero keeps the full model for consumers without a width constraint.
    property int maximumVisibleCount: 0
    readonly property var workspaceIds: {
        const ids = Settings.bar.workspacesMode === "fixed"
            ? Compositor.fixedWorkspaceIds() : Compositor.visibleWorkspaceIds();
        if (maximumVisibleCount <= 0 || ids.length <= maximumVisibleCount)
            return ids;
        const focused = Compositor.focusedWorkspaceId;
        return ids.slice().sort((a, b) => Math.abs(a - focused) - Math.abs(b - focused))
            .slice(0, maximumVisibleCount).sort((a, b) => a - b);
    }

    spacing: Tokens.spacing1h

    // Occupied workspaces plus the focused one's immediate neighbours, not a
    // fixed 1-5 — see Compositor.visibleWorkspaceIds for why. A workspace
    // above 5, or an empty one nobody switched to yet, no longer disappears
    // from the bar just because it is outside a hardcoded range. Preferences
    // can opt back into the fixed range (Settings.bar.workspacesMode).
    Repeater {
        model: root.workspaceIds

        Rectangle {
            id: pill
            required property int modelData
            readonly property int wsId: modelData
            readonly property var ws: Compositor.workspace(wsId)
            readonly property bool active: Compositor.focusedWorkspaceId === wsId
            // Counted from the workspace's own toplevel model. lastIpcObject is
            // empty on these objects, so reading .windows off it always gave 0
            // and every workspace rendered as unoccupied.
            readonly property bool occupied: (ws?.toplevels?.values?.length ?? 0) > 0
            readonly property string iconSource:
                Compositor.iconSourceForWorkspace(wsId)
            readonly property bool showIcon: iconSource !== ""
            readonly property int iconSize: Tokens.iconSm

            implicitWidth: Math.max(active ? 36 : 28,
                label.implicitWidth + (showIcon ? iconSize + Tokens.spacing1h : 0) + Tokens.spacing2h * 2)
            implicitHeight: 28
            radius: Tokens.radiusSm
            // Three states, not two: active carries the amber wash, an
            // occupied-but-inactive workspace gets a faint white fill so it
            // reads as "something is here" without competing with the active
            // pill, and a genuinely empty one carries no fill at all. Fill
            // only: the software renderer (VMware) draws a 1px ring around a
            // pill this small as visible steps.
            color: active ? Qt.alpha(Accent.accent, 0.26)
                 : occupied ? Qt.rgba(1, 1, 1, 0.06) : "transparent"

            RowLayout {
                anchors.centerIn: parent
                spacing: Tokens.spacing1h

                IconImage {
                    visible: pill.showIcon
                    source: pill.iconSource
                    implicitSize: pill.iconSize
                    opacity: pill.active ? 1.0 : 0.6
                    Layout.alignment: Qt.AlignVCenter

                    Behavior on opacity {
                        NumberAnimation {
                            duration: Motion.duration(Tokens.dur1)
                            easing.type: Easing.BezierSpline
                            easing.bezierCurve: Tokens.easeStandard
                        }
                    }
                }

                Text {
                    id: label
                    renderType: Text.CurveRendering
                    Layout.alignment: Qt.AlignVCenter
                    text: pill.wsId
                    font.family: Tokens.fontUi
                    font.pixelSize: Tokens.textXs
                    font.weight: pill.active ? Tokens.weightBold : Tokens.weightSemibold
                    color: pill.active ? Accent.accentOnChrome
                         : pill.occupied ? Tokens.muted
                         : Accent.dimOnChrome

                    // The label crosses three colours (dim -> muted -> accent)
                    // as a workspace fills and focuses. Left unanimated it was
                    // the one part of the pill that snapped while the fill
                    // faded.
                    Behavior on color {
                        ColorAnimation {
                            duration: Motion.duration(Tokens.dur1)
                            easing.type: Easing.BezierSpline
                            easing.bezierCurve: Tokens.easeStandard
                        }
                    }
                }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: Hyprland.dispatch("workspace " + pill.wsId)
            }

            Accessible.role: Accessible.Button
            Accessible.name: `Workspace ${wsId}${active ? ", active" : ""}`

            Behavior on implicitWidth {
                NumberAnimation {
                    duration: Motion.duration(Tokens.dur2h)
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Tokens.easeOut
                }
            }

            Behavior on color {
                ColorAnimation {
                    duration: Motion.duration(Tokens.dur1)
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Tokens.easeStandard
                }
            }
        }
    }
}
