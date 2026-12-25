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
    arrival: progress

    // It settles into place while it forms. Whole pixels, or the dots shimmer.
    readonly property int travel: Math.round(Tokens.spacing5 * (1 - progress))
    // Where the card is right now, for the scrim to leave open.
    readonly property rect frame: Qt.rect(x, y + travel, width, height)
    transform: Translate { y: root.travel }

    // Stops a click inside the dialog reaching the scrim and dismissing the
    // thing the user is aiming at.
    MouseArea { anchors.fill: parent }
}
