// The lock screen.
//
// Moved off hyprlock for the things hyprlock structurally cannot express: the
// 104px clock's -0.02em tracking (~2px per character at that size), per-element
// font weights, the pill's inset top highlight, animated affordances, and the
// bottom status row.
// Everything else matches what hyprlock.conf already drew.
//
// The lock uses the same saved wallpaper as the desktop, blurred behind a dark
// wash so the project typography still carries the screen.
//
// SAFETY: this holds an ext-session-lock. If this process dies while locked, the
// compositor keeps the session locked with no client to unlock it — that is the
// protocol's security guarantee, and it is also how a bug here becomes a
// lockout. hypr/scripts/lock.sh falls back to hyprlock whenever this shell
// cannot be confirmed, and hyprlock stays installed for exactly that reason.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Pam
import Quickshell.Services.Mpris
import Quickshell.Services.UPower
import Quickshell.Bluetooth
import ".."
import "../Services"

Scope {
    id: root

    property bool locked: false
    // The compositor confirmed it: every screen is covered.
    readonly property bool secure: session.secure

    // The password was right and the screen is on its way out. The timer opens the
    // session, never an animation: a frame that does not come must not lock anyone
    // out. Locking again meanwhile calls it off.
    property bool leaving: false
    function leave(): void { leaving = true; opening.restart(); }
    onLockedChanged: { leaving = false; opening.stop(); }
    Timer { id: opening; interval: Motion.duration(480) + 10; onTriggered: root.locked = false }

    // The notification scope, so the lock can show HOW MANY arrived without
    // showing what they say. Null-safe: the lock still works standalone.
    property var notifications: null
    readonly property string stateHome:
        Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state"
    readonly property string wallpaperStatePath:
        (Quickshell.env("HYPRVEIL_STATE_HOME") || stateHome + "/hyprveil") + "/wallpapers.json"
    readonly property string fallbackWallpaper: Quickshell.env("HOME") + "/.config/hypr/wallpaper-default.jpg"
    property string desktopWallpaperPath: fallbackWallpaper
    readonly property string customWallpaperPath: Settings.data.lock?.wallpaperPath ?? ""
    readonly property string wallpaperPath: customWallpaperPath || desktopWallpaperPath

    FileView {
        id: wallpaperState
        path: root.wallpaperStatePath
        watchChanges: true
        onFileChanged: reload()
        onLoaded: root.desktopWallpaperPath = root._wallpaperFromState(text())
        onLoadFailed: root.desktopWallpaperPath = root.fallbackWallpaper
    }

    function _wallpaperFromState(raw: string): string {
        try {
            const parsed = JSON.parse(raw);
            if (parsed && parsed.fallback && typeof parsed.fallback.path === "string"
                    && parsed.fallback.path.length > 0)
                return parsed.fallback.path;
        } catch (e) {
            console.warn("wallpapers.json is malformed; using the local lock fallback");
        }
        return fallbackWallpaper;
    }

    WlSessionLock {
        id: session
        locked: root.locked

        surface: WlSessionLockSurface {
            id: lockSurface
            color: "#060607"

            // Authentication state lives on the surface so a multi-monitor lock
            // gets one context per surface rather than a shared one that two
            // screens could drive into conflicting states.
            property string entry: ""
            property bool busy: false
            property string failure: ""
            property bool presented: false
            property bool capsLock: false
            // Counted per surface, and only shown from the second failure on —
            // the first one is already explained by "Wrong password".
            property int attempts: 0

            PamContext {
                id: pam
                // The same config hyprlock uses, so a machine that could unlock
                // before can still unlock now — this deliberately does not
                // introduce a new PAM stack.
                config: "hyprlock"

                onPamMessage: if (responseRequired) respond(entry)

                onCompleted: function (result) {
                    busy = false;
                    entry = "";
                    if (result === PamResult.Success) {
                        attempts = 0;
                        root.leave();
                        return;
                    }
                    attempts += 1;
                    failure = result === PamResult.MaxTries
                        ? "Tentativas demais" : "Senha incorreta";
                    field.shake();
                    // A rejected password is both the moment caps lock matters
                    // most and a natural place to re-read it without polling.
                    // This is what covers the case where the compositor never
                    // delivered the Key_CapsLock press.
                    if (!capsProbe.running) capsProbe.running = true;
                }

                // A PAM failure must not leave the field permanently disabled —
                // that would be a lockout with a working password.
                onError: function (error) {
                    busy = false;
                    entry = "";
                    failure = "Autenticação indisponível";
                    field.shake();
                }
            }

            function submit() {
                if (busy || root.leaving || entry.length === 0) return;
                failure = "";
                busy = true;
                if (!pam.start()) {
                    busy = false;
                    failure = "Autenticação indisponível";
                }
            }

            onVisibleChanged: {
                if (visible) {
                    presented = false;
                    cascade.hide();
                    // Established BEFORE the first keystroke: a caps lock that
                    // was already on when the screen appeared is exactly the
                    // case the typing heuristic cannot catch, because by the
                    // time it fires the whole password has been typed wrong.
                    capsProbe.running = true;
                    revealDelay.restart();
                }
            }

            // Caps lock is not a modifier QML can query — Qt exposes no lock
            // state — so it is established three ways that agree:
            //   1. this probe, once, when the lock appears;
            //   2. the Key_CapsLock press, for a toggle while locked;
            //   3. the letter-case heuristic below, which self-corrects if
            //      either of the first two missed.
            //
            // The glob matters: the LED is named after the input device index
            // (input2::capslock here), which differs per machine and changes
            // when a keyboard is hotplugged, so no fixed path works. Taking the
            // max over all of them means any keyboard with the light on counts.
            // A machine with no such LED — a VM, some laptops — prints nothing
            // and falls to false, which is the safe default: a missing warning
            // degrades to today's behaviour, a wrong one trains you to ignore it.
            Process {
                id: capsProbe
                command: ["sh", "-c",
                    "cat /sys/class/leds/*::capslock/brightness 2>/dev/null | sort -rn | head -1"]
                stdout: StdioCollector {
                    onStreamFinished: lockSurface.capsLock = text.trim() === "1"
                }
            }

            Timer {
                id: revealDelay
                interval: 16
                repeat: false
                onTriggered: { presented = true; cascade.play(); }
            }
            readonly property bool settled: presented && !root.leaving
            Cascade { id: cascade; soft: true; stagger: 70; length: 760; travel: Tokens.spacing6 }

            Item {
                id: keyScope
                Glide { id: staying; to: root.leaving ? 0 : 1; rest: 0.004; response: 380 }
                readonly property real stay: staying.value
                anchors.fill: parent
                focus: true
                Accessible.role: Accessible.EditableText
                Accessible.name: "Senha de desbloqueio"

                function activePlayer() {
                    const all = Mpris.players.values;
                    return all.find(p => p.playbackState === MprisPlaybackState.Playing)
                        ?? all.find(p => p.playbackState === MprisPlaybackState.Paused)
                        ?? null;
                }

                function transport(action) {
                    const p = activePlayer();
                    if (!p)
                        return false;
                    if (action === "previous" && p.canGoPrevious) {
                        p.previous();
                        return true;
                    }
                    if (action === "next" && p.canGoNext) {
                        p.next();
                        return true;
                    }
                    if (action === "toggle" && p.canTogglePlaying) {
                        p.togglePlaying();
                        return true;
                    }
                    return false;
                }

                // The lock surface is the only thing on screen, so it should
                // never lose focus — but if it ever does, every keystroke goes
                // nowhere and the screen looks identical to a working one. This
                // takes it back rather than leaving a dead password field.
                Component.onCompleted: forceActiveFocus()
                onActiveFocusChanged: if (!activeFocus) refocus.restart()

                Timer {
                    id: refocus
                    interval: 50
                    onTriggered: keyScope.forceActiveFocus()
                }

                // Anything that reaches the background restores focus. Declared
                // first so it sits UNDER the media transport: later siblings
                // stack on top and get the click first, so this only catches
                // what nothing else wanted.
                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.AllButtons
                    onPressed: function (mouse) {
                        keyScope.forceActiveFocus();
                        mouse.accepted = true;
                    }
                }

                Backdrop {
                    anchors.fill: parent
                    // A deleted custom image falls back without mutating saved settings.
                    property string failedPath: ""
                    property bool desktopFailed: false
                    readonly property string chosenPath: root.wallpaperPath === failedPath
                        ? (desktopFailed ? root.fallbackWallpaper : root.desktopWallpaperPath)
                        : root.wallpaperPath
                    // From the desktop into focus-out, and back the same way.
                    clear: lockSurface.settled ? 0 : 1
                    Behavior on clear {
                        NumberAnimation {
                            duration: Motion.duration(root.leaving ? 460 : 700)
                            easing.type: Easing.BezierSpline
                            easing.bezierCurve: Tokens.easeSoft
                        }
                    }
                    source: "file://" + chosenPath.split("/").map(encodeURIComponent).join("/")
                    onStatusChanged: if (status === Image.Error) {
                        if (chosenPath === root.desktopWallpaperPath) desktopFailed = true;
                        failedPath = root.wallpaperPath;
                    }
                }

                Keys.onPressed: function (event) {
                    if (event.key === Qt.Key_MediaPrevious) {
                        event.accepted = transport("previous");
                        return;
                    }
                    if (event.key === Qt.Key_MediaNext) {
                        event.accepted = transport("next");
                        return;
                    }
                    if (event.key === Qt.Key_MediaPlay
                            || event.key === Qt.Key_MediaTogglePlayPause) {
                        event.accepted = transport("toggle");
                        return;
                    }

                    // Toggling caps lock produces no text, so the heuristic
                    // below cannot see it — but the key press itself arrives.
                    // Handled before the busy check so the warning stays honest
                    // even while PAM is out.
                    if (event.key === Qt.Key_CapsLock) {
                        capsLock = !capsLock;
                        event.accepted = true;
                        return;
                    }

                    // The self-correcting cross-check: a letter whose case
                    // disagrees with the shift key. Every other key leaves the
                    // flag as it was, so it survives digits and punctuation
                    // rather than flickering off mid-password.
                    if (/^[A-Za-z]$/.test(event.text)) {
                        const shifted = (event.modifiers & Qt.ShiftModifier) !== 0;
                        capsLock = (event.text === event.text.toUpperCase()) !== shifted;
                    }

                    // Swallowed rather than ignored: a keystroke that fell through
                    // while PAM was mid-check would reach whatever had focus next.
                    if (busy || root.leaving) {
                        event.accepted = true;
                        return;
                    }
                    if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                        submit();
                    } else if (event.key === Qt.Key_Backspace) {
                        entry = entry.slice(0, -1);
                        failure = "";
                    } else if (event.key === Qt.Key_Escape) {
                        entry = "";
                        failure = "";
                    } else if (event.text.length > 0
                               && !/[\u0000-\u001f\u007f]/.test(event.text)) {
                        // Accept whatever the layout actually produced rather than
                        // only single ASCII chars. The old `length === 1` test
                        // silently dropped two classes of legitimate password
                        // input: IME / dead-key commits (which arrive as
                        // multi-char text) and astral-plane characters (encoded
                        // as surrogate pairs, so length 2). Both would make a
                        // working password untypeable here. Control bytes are
                        // still rejected, and Return / Backspace / Escape are
                        // handled above so they never reach this branch.
                        entry += event.text;
                        failure = "";
                    }
                    event.accepted = true;
                }

                BigClock {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: Math.round(parent.height * 0.12)
                    size: Math.min(Tokens.textClock * 1.25, parent.height * 0.15)
                    opacity: cascade.at(0) * keyScope.stay
                    transform: Translate { y: -cascade.offset(0) - (1 - keyScope.stay) * Tokens.spacing8 }
                }

                ColumnLayout {
                    id: content
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: Math.round(Math.min(parent.height * 0.54, parent.height - height - 130))
                    spacing: 0
                    opacity: keyScope.stay
                    transform: Translate { y: (1 - keyScope.stay) * Tokens.spacing6 }

                    Avatar {
                        opacity: cascade.at(1)
                        transform: Translate { y: cascade.offset(1) }
                        Layout.alignment: Qt.AlignHCenter
                        size: 84
                        photo: User.photo
                        name: User.name
                        revision: User.revision
                    }

                    Text {
                        opacity: cascade.at(2)
                        transform: Translate { y: cascade.offset(2) }
                        renderType: Text.CurveRendering
                        Layout.alignment: Qt.AlignHCenter
                        Layout.topMargin: Tokens.spacing3
                        text: User.name
                        textFormat: Text.PlainText
                        font.family: Tokens.fontTitle
                        font.pixelSize: Tokens.textLg
                        font.weight: Tokens.weightSemibold
                        color: Tokens.text
                    }

                    PasswordField {
                        id: field
                        opacity: cascade.at(3)
                        done: root.leaving
                        Layout.alignment: Qt.AlignHCenter
                        Layout.topMargin: Tokens.spacing4
                        count: entry.length
                        busy: lockSurface.busy
                        busyText: "Desbloqueando"
                        failure: lockSurface.failure
                        live: keyScope.activeFocus
                        onSubmitted: submit()
                    }

                    // Caps lock and the repeat-failure hint share one slot: both
                    // answer "why did that not work", and stacking two lines
                    // under the pill would push the composition off centre.
                    // Reserves its height either way so nothing jumps when it
                    // appears mid-typing.
                    RowLayout {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.topMargin: Tokens.spacing3
                        spacing: Tokens.spacing1h
                        opacity: capsLock || attempts > 1 ? 1 : 0

                        Behavior on opacity {
                            NumberAnimation {
                                duration: Motion.duration(180)
                                easing.type: Easing.BezierSpline
                                easing.bezierCurve: Tokens.easeSoft
                            }
                        }

                        Glyph {
                            // md-caps_lock vs md-alert — the glyph has to agree
                            // with the line next to it.
                            text: capsLock ? "\u{f0a9b}" : "\u{f0026}"
                            size: Tokens.iconSm
                            color: Tokens.warning
                        }

                        Text {
                            renderType: Text.CurveRendering
                            text: capsLock ? "Caps Lock ligado"
                                : attempts + " tentativas erradas"
                            font.family: Tokens.fontUi
                            font.pixelSize: Tokens.textXs
                            color: Tokens.warning
                        }
                    }
                }

                // The bottom band: media on the left, live status centred,
                // notification count on the right.
                //
                // The two glyphs that used to sit here were decorative — a
                // hardcoded network and battery icon that tracked nothing. A
                // lock screen is exactly where a real battery reading earns its
                // place, so these are bound to the same services the bar uses.
                Item {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: Tokens.spacing8 + Tokens.spacing1
                    anchors.leftMargin: Tokens.spacing8
                    anchors.rightMargin: Tokens.spacing8
                    implicitHeight: mediaCard.height
                    opacity: settled ? 1 : 0

                    Behavior on opacity {
                        NumberAnimation {
                            duration: Motion.duration(380)
                            easing.type: Easing.BezierSpline
                            easing.bezierCurve: Tokens.easeSoft
                        }
                    }

                    // --- Now playing ---
                    //
                    // Prefers a playing player over a paused one, the same rule
                    // Bar/Media.qml applies: a stale paused browser tab must not
                    // outrank the thing actually making sound.
                    readonly property var player: {
                        const all = Mpris.players.values;
                        return all.find(p => p.playbackState === MprisPlaybackState.Playing)
                            ?? all.find(p => p.playbackState === MprisPlaybackState.Paused)
                            ?? null;
                    }

                    Rectangle {
                        id: mediaCard
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        width: 340
                        height: 76
                        radius: Tokens.radiusLg
                        color: Qt.alpha(Tokens.glass, 0.55)
                        border.width: 1
                        border.color: Qt.rgba(1, 1, 1, 0.08)
                        visible: parent.player !== null

                        readonly property var player: parent.player

                        RowLayout {
                            anchors.fill: parent
                            anchors.margins: Tokens.spacing2h
                            spacing: Tokens.spacing2h

                            Rectangle {
                                Layout.preferredWidth: 52
                                Layout.preferredHeight: 52
                                radius: Tokens.radiusSm
                                color: Accent.accentSoft
                                clip: true
                                antialiasing: true

                                Image {
                                    id: lockArt
                                    anchors.fill: parent
                                    source: mediaCard.player?.trackArtUrl ?? ""
                                    fillMode: Image.PreserveAspectCrop
                                    asynchronous: true
                                    visible: status === Image.Ready
                                }

                                Glyph {
                                    anchors.centerIn: parent
                                    text: "\u{f075a}"
                                    size: Tokens.iconLg
                                    color: Accent.accent
                                    visible: !lockArt.visible
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: Tokens.spacingHair

                                Text {
                                    renderType: Text.CurveRendering
                                    Layout.fillWidth: true
                                    text: mediaCard.player?.trackTitle || "Nada tocando"
                                    font.family: Tokens.fontUi
                                    font.pixelSize: Tokens.textSm
                                    font.weight: Tokens.weightMedium
                                    color: Tokens.text
                                    elide: Text.ElideRight
                                }

                                Text {
                                    renderType: Text.CurveRendering
                                    Layout.fillWidth: true
                                    text: mediaCard.player?.trackArtist
                                        || mediaCard.player?.identity || ""
                                    font.family: Tokens.fontUi
                                    font.pixelSize: Tokens.textXs
                                    color: Tokens.muted
                                    elide: Text.ElideRight
                                }
                            }

                            // Transport. These are bare MouseAreas rather than
                            // BarAction because the bar control carries a tooltip
                            // PopupWindow, and a lock surface is not a window
                            // stack that can host one.
                            //
                            // acceptedButtons is left-only and none of these take
                            // focus: the Item above owns keyboard focus for the
                            // whole surface, and a click that stole it would
                            // leave the password field silently dead.
                            Repeater {
                                model: [
                                    { glyph: "\u{f04ae}", action: "previous" },
                                    { glyph: "toggle",    action: "toggle" },
                                    { glyph: "\u{f04ad}", action: "next" }
                                ]

                                Item {
                                    required property var modelData
                                    implicitWidth: Tokens.iconHit
                                    implicitHeight: Tokens.iconHit

                                    readonly property bool playing:
                                        mediaCard.player?.playbackState === MprisPlaybackState.Playing
                                    readonly property bool available: {
                                        if (!mediaCard.player) return false;
                                        if (modelData.action === "previous")
                                            return mediaCard.player.canGoPrevious;
                                        if (modelData.action === "next")
                                            return mediaCard.player.canGoNext;
                                        return mediaCard.player.canTogglePlaying;
                                    }

                                    Glyph {
                                        anchors.centerIn: parent
                                        text: modelData.glyph === "toggle"
                                            ? (parent.playing ? "\u{f03e4}" : "\u{f040a}")
                                            : modelData.glyph
                                        size: Tokens.iconSm
                                        color: transportHover.hovered
                                            ? Tokens.text : Tokens.muted
                                        opacity: parent.available ? 1 : 0.4

                                        Behavior on color {
                                            ColorAnimation { duration: Motion.duration(Tokens.dur1) }
                                        }
                                    }

                                    HoverHandler { id: transportHover }

                                    MouseArea {
                                        anchors.fill: parent
                                        enabled: parent.available
                                        acceptedButtons: Qt.LeftButton
                                        onClicked: {
                                            // Belt and braces: these MouseAreas
                                            // do not take focus, but a transport
                                            // click that ever did would leave the
                                            // password field silently dead.
                                            keyScope.forceActiveFocus();
                                            const p = mediaCard.player;
                                            if (!p) return;
                                            if (modelData.action === "previous") p.previous();
                                            else if (modelData.action === "next") p.next();
                                            else p.togglePlaying();
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // --- Live status ---
                    RowLayout {
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: Tokens.spacing6 - Tokens.spacingHair

                        // Battery. Desktops report none, and the group disappears
                        // rather than showing a permanent 0%.
                        RowLayout {
                            readonly property var bat: UPower.displayDevice
                            visible: bat?.isLaptopBattery ?? false
                            spacing: Tokens.spacing1h

                            Glyph {
                                readonly property real pct: parent.bat?.percentage ?? 0
                                readonly property bool charging:
                                    parent.bat?.state === UPowerDeviceState.Charging

                                text: charging ? "\u{f0084}"
                                    : pct > 0.85 ? "\u{f0079}"
                                    : pct > 0.60 ? "\u{f0082}"
                                    : pct > 0.30 ? "\u{f007f}"
                                    : pct > 0.10 ? "\u{f007b}"
                                    : "\u{f007a}"
                                size: Tokens.iconSm
                                color: parent.bat?.percentage <= 0.10 ? Tokens.error
                                     : parent.bat?.percentage <= 0.20 ? Tokens.warning
                                     : Tokens.dim
                            }

                            Text {
                                renderType: Text.CurveRendering
                                text: Math.round((parent.bat?.percentage ?? 0) * 100) + "%"
                                font.family: Tokens.fontUi
                                font.pixelSize: Tokens.textXs
                                color: Tokens.dim
                            }
                        }

                        // Bluetooth, shown only when something is actually
                        // connected — an "off" glyph on a lock screen is noise.
                        Glyph {
                            readonly property int connected:
                                Bluetooth.devices.values.filter(d => d.connected).length

                            visible: connected > 0
                            text: "\u{f00b1}"
                            size: Tokens.iconSm
                            color: Tokens.dim
                        }
                    }

                    // --- Notifications ---
                    //
                    // The count only. Titles and bodies stay behind the lock:
                    // rendering them here would undo the point of locking.
                    RowLayout {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: Tokens.spacing1h
                        visible: count > 0

                        readonly property int count:
                            root.notifications?.unreadCount ?? 0

                        Glyph {
                            text: "\u{f009a}"
                            size: Tokens.iconSm
                            color: Accent.accent
                        }

                        Text {
                            renderType: Text.CurveRendering
                            text: parent.count + (parent.count === 1
                                ? " notificação" : " notificações")
                            font.family: Tokens.fontUi
                            font.pixelSize: Tokens.textXs
                            color: Tokens.muted
                        }
                    }
                }
            }
        }
    }

    // hypr/scripts/lock.sh calls this, and falls back to hyprlock if it does not
    // answer. `lock` is deliberately one-way: there is no unlock over IPC, or
    // the lock would be trivially bypassable by anything that can reach the
    // socket.
    IpcHandler {
        target: "lock"

        function lock(): string {
            // Asked again while the screen was leaving: it stays.
            opening.stop();
            root.leaving = false;
            root.locked = true;
            return session.secure ? "locked" : "locking";
        }

        function isLocked(): string {
            return session.secure ? "locked" : root.locked ? "locking" : "unlocked";
        }
    }
}
