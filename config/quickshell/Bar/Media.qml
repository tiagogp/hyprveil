// Compact bar presentation for the active MPRIS player.
//
// Cover, title, play and next; no need to open anything to skip a track.
// Hover shows the full card and a click keeps it open.
import QtQuick
import QtQuick.Layouts
import Quickshell.Services.Mpris
import ".."
import "../Services"

Item {
    id: root

    property string displayMode: "full" // full | icon
    property real labelMaximumWidth: 140
    readonly property var player: Players.current
    readonly property bool active: player !== null
    readonly property bool playing:
        player?.playbackState === MprisPlaybackState.Playing
    readonly property bool hovered: chromeHover.hovered || card.hovered
    property bool previewOpen: false
    property bool pinned: false

    implicitWidth: surface.implicitWidth
    implicitHeight: Tokens.iconHit
    visible: active

    onHoveredChanged: {
        if (hovered) {
            hidePreview.stop();
            showPreview.restart();
        } else {
            showPreview.stop();
            if (!pinned) hidePreview.restart();
        }
    }
    onActiveChanged: if (!active) previewOpen = false

    // A pointer crossing the bar is not a request to see the card.
    Timer {
        id: showPreview
        interval: 250
        onTriggered: root.previewOpen = true
    }
    Timer {
        id: hidePreview
        interval: 180
        onTriggered: root.previewOpen = false
    }

    Rectangle {
        id: surface
        anchors.verticalCenter: parent.verticalCenter
        implicitWidth: row.implicitWidth + Tokens.spacing1h + Tokens.spacing1
        implicitHeight: 32
        radius: Tokens.radiusSm
        color: root.previewOpen || root.hovered ? Tokens.controlHover : "transparent"
        Behavior on color { ColorAnimation { duration: Motion.duration(Tokens.dur1) } }

        HoverHandler { id: chromeHover }
        // The buttons inside take their own clicks; the rest of the chip opens
        // the card and the wheel sets the player's volume.
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.MiddleButton
            cursorShape: Qt.PointingHandCursor
            onClicked: event => {
                if (event.button === Qt.MiddleButton) { Players.next(); return; }
                root.pinned = !root.pinned;
                root.previewOpen = root.pinned;
            }
            onWheel: wheel => {
                if (root.player?.volumeSupported && root.player.canControl)
                    root.player.volume = Math.max(0, Math.min(1, root.player.volume + Math.sign(wheel.angleDelta.y) * 0.05));
            }
        }

        RowLayout {
            id: row
            anchors.verticalCenter: parent.verticalCenter
            x: Tokens.spacing1h
            spacing: Tokens.spacing2

            Clip {
                implicitWidth: 22
                implicitHeight: 22
                radius: Tokens.radiusXs
                color: Tokens.control
                Glyph {
                    anchors.centerIn: parent
                    visible: art.status !== Image.Ready
                    text: "\u{f075a}"
                    size: Tokens.iconSm
                    color: root.playing ? Accent.accentOnChrome : Tokens.muted
                }
                Image {
                    id: art
                    anchors.fill: parent
                    source: root.player?.trackArtUrl ?? ""
                    sourceSize: Qt.size(44, 44)
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    opacity: root.playing ? 1 : 0.5
                }
            }
            Text {
                visible: root.displayMode === "full"
                Layout.maximumWidth: root.labelMaximumWidth
                text: root.player?.trackTitle || root.player?.identity || "Mídia"
                textFormat: Text.PlainText
                elide: Text.ElideRight
                font.family: Tokens.fontUi
                font.pixelSize: Tokens.textXs
                font.weight: Tokens.weightMedium
                color: root.playing ? Tokens.text : Tokens.muted
                renderType: Text.CurveRendering
            }
            RowLayout {
                spacing: 0
                MediaButton {
                    glyph: root.playing ? "\u{f03e4}" : "\u{f040a}"
                    accessibleName: root.playing ? "Pausar" : "Tocar"
                    enabled: root.player?.canTogglePlaying ?? false
                    onClicked: root.player?.togglePlaying()
                }
                MediaButton {
                    glyph: "\u{f04ad}"
                    accessibleName: "Próxima faixa"
                    enabled: root.player?.canGoNext ?? false
                    onClicked: root.player?.next()
                }
            }
        }
    }

    MediaCard {
        id: card
        anchorItem: surface
        open: root.previewOpen
        pinned: root.pinned
        onDismissed: { root.pinned = false; root.previewOpen = false; }
    }
}
