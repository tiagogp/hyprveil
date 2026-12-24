// The now-playing card under the bar's media chip.
import QtQuick
import Quickshell
import ".."
import "../Services"
import "../Panel" as Controls

PopupWindow {
    id: root

    property Item anchorItem: null
    property bool open: false
    // Opened by a click: stays until a click elsewhere, instead of following
    // the pointer.
    property bool pinned: false
    readonly property bool hovered: hover.hovered
    readonly property int bridge: Tokens.spacing2
    signal dismissed()

    anchor.item: anchorItem
    anchor.edges: Edges.Bottom
    anchor.gravity: Edges.Bottom
    anchor.adjustment: PopupAdjustment.All
    implicitWidth: 360
    implicitHeight: card.implicitHeight + bridge
    color: "transparent"
    grabFocus: pinned
    visible: Players.current !== null && (open || card.opacity > 0)
    onVisibleChanged: if (!visible) root.dismissed()

    HoverHandler { id: hover }

    Surface {
        id: card
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        implicitHeight: content.implicitHeight + Tokens.spacing3 * 2
        elevation: 2
        radius: Tokens.radiusLg
        glass: true
        opacity: root.open ? 1 : 0
        transform: Translate { y: root.open ? 0 : -root.bridge }
        Behavior on opacity {
            NumberAnimation {
                duration: Motion.duration(Tokens.dur2h)
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Tokens.easeOut
            }
        }

        Controls.NowPlaying {
            id: content
            anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
            anchors.margins: Tokens.spacing3
            watching: root.visible
            onRaised: root.dismissed()
        }
    }
}
