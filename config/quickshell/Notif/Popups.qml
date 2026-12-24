// The notification daemon and its popup stack.
//
// Owning the D-Bus notification server is what makes this shell a selectable
// backend in notification-daemon.sh, and it is also why the shell must not be
// restarted to apply a theme change: restarting drops the session's history.
// That constraint is why Accent.qml is a watched file rather than a push.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import Quickshell.Services.Notifications
import ".."
import "../Services"

Scope {
    id: root

    // Persists for the session and survives a wallpaper/accent change. The panel
    // reads this same list for history.
    property alias notifications: server.trackedNotifications
    property bool dontDisturb: false
    property bool panelOpen: false
    onDontDisturbChanged: root.statusCapsule?.show(
        root.dontDisturb ? "\u{f0392}" : "\u{f0391}",
        "Não perturbe " + (root.dontDisturb ? "ligado" : "desligado"));

    // The transient status capsule, handed down from shell.qml — see
    // Osd/StatusCapsule.qml. DND is toggled from two places (the bar and the
    // notification section), so this watches the ONE property both of them
    // already write to rather than needing a capsule call added at each site.
    property var statusCapsule: null

    // Bounds the "Earlier" list in the panel to notifications from a PREVIOUS
    // session: everything from this one is already in `notifications` above,
    // and persisting also writes those, so without this cutoff every live
    // notification would double up as its own history entry.
    readonly property double sessionStartTs: Date.now() / 1000

    readonly property string storeScript:
        Quickshell.env("HOME") + "/.config/hypr/scripts/notification-store.sh"

    // Notifications from a session that ended — appName/summary/image/urgency
    // only, never the body; see notification-store.sh for why. Rendered by
    // NotificationSection as read-only rows beneath the live/tracked ones.
    // Each entry is already shaped like the subset of a Quickshell Notification
    // that NotificationCard reads (summary/body/appIcon/urgency/actions), so
    // the same card renders both without a second code path.
    property var persistedHistory: []

    function _loadPersisted() {
        historyLoader.running = true;
    }

    Process {
        id: historyLoader
        command: [root.storeScript, "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const raw = JSON.parse(text);
                    root.persistedHistory = raw.map(r => ({
                        sid: r.sid,
                        app: r.app ?? "",
                        summary: r.summary ?? "",
                        body: "",
                        appIcon: r.image ?? "",
                        urgency: r.urgency === "critical" ? NotificationUrgency.Critical
                               : r.urgency === "low" ? NotificationUrgency.Low
                               : NotificationUrgency.Normal,
                        actions: [],
                        ts: r.ts ?? 0,
                        // Entries from before this field were never marked.
                        read: r.read !== false
                    })).reverse();
                } catch (e) {
                    root.persistedHistory = [];
                }
            }
        }
    }

    function removePersisted(sid) {
        root.persistedHistory = root.persistedHistory.filter(n => n.sid !== sid);
        Quickshell.execDetached([root.storeScript, "remove", sid]);
    }

    // --- Read state ---------------------------------------------------------
    // Live notifications by id: { sid: store id, read: bool }. Replaced on every
    // change, so bindings that read it update.
    property var _entries: ({})
    readonly property int unreadCount:
        server.trackedNotifications.values.filter(n => root.isUnread(n)).length
        + root.persistedHistory.filter(n => !n.read && n.ts < root.sessionStartTs).length

    function isUnread(notif): bool {
        return notif ? _entries[notif.id]?.read === false : false;
    }
    function markRead(notif): void {
        const entry = _entries[notif?.id];
        if (!entry || entry.read) return;
        _entries = Object.assign({}, _entries, { [notif.id]: { sid: entry.sid, read: true } });
        Quickshell.execDetached([root.storeScript, "read", entry.sid]);
    }
    function markPersistedRead(sid): void {
        root.persistedHistory = root.persistedHistory.map(n =>
            n.sid === sid ? Object.assign({}, n, { read: true }) : n);
        Quickshell.execDetached([root.storeScript, "read", sid]);
    }
    function markAllRead(): void {
        const next = {};
        for (const id of Object.keys(_entries)) next[id] = { sid: _entries[id].sid, read: true };
        _entries = next;
        root.persistedHistory = root.persistedHistory.map(n => Object.assign({}, n, { read: true }));
        Quickshell.execDetached([root.storeScript, "read", "all"]);
    }
    // Deleting is for good: without the stored copy it cannot return as an
    // earlier notification after the next login.
    function remove(notif): void {
        const entry = _entries[notif?.id];
        if (entry) Quickshell.execDetached([root.storeScript, "remove", entry.sid]);
        root._drop(notif);
        notif?.dismiss();
    }

    function clearPersisted() {
        root.persistedHistory = [];
        Quickshell.execDetached([root.storeScript, "clear"]);
    }

    Component.onCompleted: root._loadPersisted()

    // Quickshell's Notification carries no timestamp of its own, so the server
    // records arrival times here, keyed by notification id. Reading a `time`
    // property off the notification returned undefined, and every card rendered
    // that as "NaNd".
    property var _received: ({})

    // Undefined for anything that predates this scope — a config reload keeps
    // the notifications but not the map, and a card with no timestamp reads
    // better than a wrong one.
    function receivedAt(notif) {
        return notif ? _received[notif.id] : undefined;
    }

    NotificationServer {
        id: server
        keepOnReload: true

        // Advertised capabilities must match what the card actually renders, or
        // apps degrade to plain text for features we do have.
        actionsSupported: true
        bodyMarkupSupported: true
        imageSupported: true

        onNotification: function (notif) {
            notif.tracked = true;
            // Stamped before the do-not-disturb bail: a suppressed notification
            // still lands in history and still needs its time.
            root._received[notif.id] = new Date();

            // Persisted regardless of DND, same as the in-memory history —
            // only metadata, per notification-store.sh's privacy scope.
            const urgencyName = notif.urgency === NotificationUrgency.Critical ? "critical"
                : notif.urgency === NotificationUrgency.Low ? "low" : "normal";
            // An update to a notification replaces its stored copy too.
            const previous = root._entries[notif.id];
            if (previous) Quickshell.execDetached([root.storeScript, "remove", previous.sid]);
            const sid = Date.now() + "-" + Math.floor(Math.random() * 1000000000);
            root._entries = Object.assign({}, root._entries, { [notif.id]: { sid: sid, read: false } });
            Quickshell.execDetached([root.storeScript, "append",
                notif.appName ?? "", notif.summary ?? "", notif.appIcon ?? "", urgencyName, sid]);

            if (root.dontDisturb) return;
            // Calm Mode's narrower suppression: non-urgent popups are held
            // back while a Critical one always reaches the screen — see
            // CalmMode.suppressPopup. History already has the entry either
            // way, from the append above.
            if (CalmMode.suppressPopup(notif.urgency === NotificationUrgency.Critical)) return;

            // A replacement reuses an existing id, so it must NOT restart the
            // timer — otherwise a progress notification that updates every
            // second can never expire and sits on screen forever.
            const existing = popupModel.find(n => n.id === notif.id);
            if (existing) return;
            popupModel.push(notif);
            popupModel = popupModel.slice();
        }
    }

    property var popupModel: []

    Connections {
        target: server
        function onTrackedNotificationsChanged() {
            // Drop popups whose notification the app itself resolved.
            const live = server.trackedNotifications.values;
            root.popupModel = root.popupModel.filter(n => live.includes(n));

            // Arrival times outlive nothing: drop them with their notification,
            // or the map grows for as long as the session runs.
            const ids = new Set(live.map(n => n.id));
            for (const id of Object.keys(root._received))
                if (!ids.has(Number(id))) delete root._received[id];
            const gone = Object.keys(root._entries).filter(id => !ids.has(Number(id)));
            if (gone.length > 0) {
                const next = Object.assign({}, root._entries);
                for (const id of gone) delete next[id];
                root._entries = next;
            }
        }
    }

    // The window outlives its last card by one exit animation.
    property bool lingering: false
    onPopupModelChanged: { root.lingering = true; linger.restart(); }
    Timer { id: linger; interval: Tokens.dur4 + Tokens.dur2h; onTriggered: root.lingering = false }

    PanelWindow {
        id: win
        // Flush with the screen edge, so cards leave through it instead of
        // being cut at an invisible line; the inset is drawn inside.
        anchors { top: true; right: true; bottom: true }
        margins { top: Tokens.spacing6 }

        implicitWidth: 340 + Tokens.spacing6 * 2
        color: "transparent"
        visible: !root.panelOpen && (root.popupModel.length > 0 || root.lingering)
        // Overlay, not Top: a toast has to be visible over a fullscreen window,
        // which is the one case where it matters most.
        WlrLayershell.namespace: "hyprveil-notifications"
        WlrLayershell.layer: WlrLayer.Overlay
        exclusiveZone: 0
        // The window has a fixed size, so it never resizes under an animation;
        // only the cards take clicks.
        mask: Region {
            x: stack.x
            y: stack.y
            width: root.popupModel.length > 0 ? stack.width : 0
            height: root.popupModel.length > 0 ? Math.min(stack.height, stack.contentHeight) : 0
        }

        ListView {
            id: stack
            anchors { top: parent.top; bottom: parent.bottom; right: parent.right; rightMargin: Tokens.spacing6 }
            width: 340
            spacing: Tokens.spacing3
            interactive: false
            // Every card is alive: an off-screen one still has to expire.
            cacheBuffer: 10000
            model: ScriptModel { values: root.popupModel }

            add: Transition {
                NumberAnimation {
                    property: "x"
                    from: stack.width + Tokens.spacing6; to: 0
                    duration: Motion.duration(Tokens.dur4)
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Tokens.easeOut
                }
            }
            remove: Transition {
                NumberAnimation {
                    property: "x"
                    to: stack.width + Tokens.spacing6
                    duration: Motion.duration(Tokens.dur2h)
                    easing.type: Easing.InQuad
                }
            }
            displaced: Transition {
                // The gap closes once the card that left it is out of the way.
                SequentialAnimation {
                    PauseAnimation { duration: Motion.duration(Tokens.dur2) }
                    NumberAnimation {
                        properties: "y"
                        duration: Motion.duration(Tokens.dur4)
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Tokens.easeOut
                    }
                }
                // A card pushed aside mid-entrance still finishes arriving.
                NumberAnimation { property: "x"; to: 0; duration: Motion.duration(Tokens.dur2h) }
            }

            delegate: NotificationCard {
                id: toast
                required property var modelData
                notif: modelData
                received: root.receivedAt(modelData)
                popup: true
                width: stack.width

                // Dismissing destroys the notification; hold it until the card
                // has finished leaving with its text still on it.
                RetainableLock { object: toast.modelData; locked: true }

                onDismissed: {
                    root.remove(modelData);
                }

                // Critical notifications do not auto-expire. mako's config
                // makes the same call (default-timeout=0 for critical): if
                // it was worth interrupting for, it is worth acknowledging.
                // Nor does one that is being read: the pointer holds it.
                HoverHandler { id: reading }
                Timer {
                    running: !toast.critical && !reading.hovered
                    interval: 5000
                    onTriggered: root._drop(toast.modelData)
                }

                MouseArea {
                    anchors.fill: parent
                    // Behind the card's own content: without this, this
                    // area — declared after RowLayout and so stacked on
                    // top by default — swallows every click before it
                    // reaches the action buttons or the close button.
                    z: -1
                    acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                    // Middle dismisses outright; any other click only hides
                    // the popup and leaves the notification in history. That
                    // asymmetry is deliberate — a misclick should not
                    // destroy something you had not read yet.
                    onClicked: function (event) {
                        if (event.button === Qt.MiddleButton) { root.remove(toast.modelData); return; }
                        root.markRead(toast.modelData);
                        root._drop(toast.modelData);
                    }
                }
            }
        }
    }

    function _drop(notif) {
        popupModel = popupModel.filter(n => n !== notif);
    }

    function clearAll() {
        // Snapshot first. dismiss() removes the notification from
        // trackedNotifications synchronously, so iterating the live list shifts
        // it underneath the loop and every second entry gets skipped — clearing
        // six left three.
        const all = server.trackedNotifications.values.slice();
        for (const n of all) n.dismiss();
        popupModel = [];
        root.clearPersisted();
    }

    // notification-daemon.sh toggle/dnd route here, the way they routed to
    // `ags request` before. The keybinds themselves never change: they have
    // always gone through the helper script.
    IpcHandler {
        target: "notifications"

        function dnd(): string {
            root.dontDisturb = !root.dontDisturb;
            if (root.dontDisturb) root.popupModel = [];
            return root.dontDisturb ? "on" : "off";
        }

        function clear(): string {
            root.clearAll();
            return "cleared";
        }

        function count(): string {
            return String(server.trackedNotifications.values.length);
        }
    }
}
