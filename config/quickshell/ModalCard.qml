// A dialog surface that arrives and leaves with a Reveal.
import QtQuick

Surface {
    id: root

    // 0 closed, 1 open: bind to a Reveal's value.
    property real progress: 1

    anchors.centerIn: parent
    elevation: 3
    glass: true
    radius: Tokens.radiusLg
    // Solid early: the blur and the dither only show at full opacity.
    opacity: Math.min(1, progress * 2)

    // Where the card is right now, for the scrim to leave open.
    readonly property real zoom: 0.94 + 0.06 * progress
    readonly property rect frame: Qt.rect(
        x + width * (1 - zoom) / 2,
        y + height * (1 - zoom) / 2 + Tokens.spacing2 * (1 - progress),
        width * zoom, height * zoom)
    transform: [
        Scale {
            origin.x: root.width / 2
            origin.y: root.height / 2
            xScale: root.zoom
            yScale: xScale
        },
        Translate { y: Tokens.spacing2 * (1 - root.progress) }
    ]

    // Stops a click inside the dialog reaching the scrim and dismissing the
    // thing the user is aiming at.
    MouseArea { anchors.fill: parent }
}
