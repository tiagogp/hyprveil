// The media player every surface shows: whatever is playing, else whatever was
// paused, unless the user picked one. One rule, so the bar, the panel and the
// lock never disagree about what "the music" is.
pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Services.Mpris

Singleton {
    id: root

    property var picked: null
    readonly property var list: Mpris.players.values.filter(p => p.playbackState !== MprisPlaybackState.Stopped)
    readonly property var active: list.find(p => p.playbackState === MprisPlaybackState.Playing) ?? null
    // What played last, so pausing it does not hand the controls to another app.
    property var recent: null
    onActiveChanged: if (active) { recent = active; if (picked !== active) picked = null; }
    readonly property var current: list.includes(picked) ? picked
        : active ?? (list.includes(recent) ? recent : list[0] ?? null)
    readonly property bool playing: current?.playbackState === MprisPlaybackState.Playing

    function next(): void {
        if (list.length > 1) picked = list[(list.indexOf(current) + 1) % list.length];
    }
}
