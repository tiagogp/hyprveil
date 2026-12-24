// What is playing and the controls for it. The bar's card, the panel and the
// screensaver all draw this one.
import QtQuick
import QtQuick.Layouts
import Quickshell.Services.Mpris
import ".."
import "../Services"

ColumnLayout {
    id: root

    property var player: Players.current
    // Drives the position clock; off while nobody is looking.
    property bool watching: visible
    readonly property bool playing: player?.playbackState === MprisPlaybackState.Playing
    readonly property bool hasProgress: player !== null
        && player.positionSupported && player.lengthSupported && player.length > 0
    readonly property real progress: hasProgress ? Math.max(0, Math.min(1, player.position / player.length)) : 0
    signal raised()

    spacing: Tokens.spacing2

    function timeText(seconds) {
        if (!Number.isFinite(seconds) || seconds < 0) return "0:00";
        const s = Math.floor(seconds), h = Math.floor(s / 3600);
        const rest = String(Math.floor(s / 60) % 60).padStart(h ? 2 : 1, "0") + ":" + String(s % 60).padStart(2, "0");
        return h ? h + ":" + rest : rest;
    }

    Timer {
        interval: 1000
        repeat: true
        triggeredOnStart: true
        running: root.watching && root.hasProgress && root.playing
        onTriggered: root.player.positionChanged()
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: Tokens.spacing3

        Clip {
            implicitWidth: 56
            implicitHeight: 56
            radius: Tokens.radiusSm
            color: Tokens.control
            Glyph {
                anchors.centerIn: parent
                visible: art.status !== Image.Ready
                text: "\u{f075a}"
                size: Tokens.iconLg
                color: Tokens.dim
            }
            Image {
                id: art
                anchors.fill: parent
                source: root.player?.trackArtUrl ?? ""
                sourceSize: Qt.size(112, 112)
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
            }
            // The cover opens the player, where the player allows it.
            MouseArea {
                anchors.fill: parent
                enabled: root.player?.canRaise ?? false
                cursorShape: Qt.PointingHandCursor
                onClicked: { root.player.raise(); root.raised(); }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 1
            Text {
                Layout.fillWidth: true
                text: root.player?.trackTitle || "Nada tocando"
                textFormat: Text.PlainText
                font.family: Tokens.fontUi
                font.pixelSize: Tokens.textMd
                font.weight: Tokens.weightSemibold
                color: Tokens.text
                elide: Text.ElideRight
                renderType: Text.CurveRendering
            }
            Text {
                Layout.fillWidth: true
                text: root.player?.trackArtist || root.player?.trackAlbum || ""
                textFormat: Text.PlainText
                visible: text !== ""
                font.family: Tokens.fontUi
                font.pixelSize: Tokens.textXs
                color: Tokens.muted
                elide: Text.ElideRight
                renderType: Text.CurveRendering
            }
            // Doubles as the switch between players when there are several.
            Text {
                id: source
                text: (root.player?.identity ?? "") + (Players.list.length > 1 ? "  ·  trocar" : "")
                textFormat: Text.PlainText
                font.family: Tokens.fontUi
                font.pixelSize: Tokens.text2xs
                color: sourceMouse.containsMouse ? Tokens.text : Tokens.dim
                renderType: Text.CurveRendering
                MouseArea {
                    id: sourceMouse
                    anchors.fill: parent
                    enabled: Players.list.length > 1
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Players.next()
                }
            }
        }

        RowLayout {
            spacing: 0
            Button {
                quiet: true
                glyph: "\u{f04ae}"
                accessibleName: "Faixa anterior"
                enabled: root.player?.canGoPrevious ?? false
                onClicked: root.player.previous()
            }
            Button {
                primary: true
                glyph: root.playing ? "\u{f03e4}" : "\u{f040a}"
                accessibleName: root.playing ? "Pausar" : "Tocar"
                enabled: root.player?.canTogglePlaying ?? false
                onClicked: root.player.togglePlaying()
            }
            Button {
                quiet: true
                glyph: "\u{f04ad}"
                accessibleName: "Próxima faixa"
                enabled: root.player?.canGoNext ?? false
                onClicked: root.player.next()
            }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        visible: root.hasProgress
        spacing: Tokens.spacing2

        component Stamp: Text {
            font.family: Tokens.fontUi
            font.pixelSize: Tokens.text2xs
            font.features: { "tnum": 1 }
            color: Tokens.dim
            renderType: Text.CurveRendering
        }
        Stamp { text: root.hasProgress ? root.timeText(root.player.position) : "" }
        Item {
            id: seek
            Layout.fillWidth: true
            implicitHeight: Tokens.spacing4
            enabled: root.player?.canSeek ?? false
            function to(x) {
                root.player.position = Math.max(0, Math.min(1, x / width)) * root.player.length;
                root.player.positionChanged();
            }
            Rectangle {
                anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
                height: seekMouse.containsMouse ? 6 : 4
                radius: height / 2
                color: Tokens.control
                Rectangle {
                    width: parent.width * root.progress
                    height: parent.height
                    radius: parent.radius
                    color: Accent.accent
                }
            }
            MouseArea {
                id: seekMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onPressed: event => seek.to(event.x)
                onPositionChanged: event => { if (pressed) seek.to(event.x); }
            }
        }
        Stamp { text: root.hasProgress ? root.timeText(root.player.length) : "" }
    }
}
