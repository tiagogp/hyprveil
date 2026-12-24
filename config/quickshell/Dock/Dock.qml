// The dock.
//
// This is where the Waybar implementation cost the most. It was ten identical
// `custom/dock-N` modules — the only way Waybar can approximate a dynamic list —
// each running dock.sh every 3 seconds, and each invocation spawned three
// `hyprctl` calls plus a large jq program. Roughly 110 processes per poll cycle,
// forever, to draw a row of icons that changes when a window opens.
//
// Here it is a Repeater over a model. Window state arrives from Hyprland's event
// socket in-process, which also retires dock-watch.sh and its socat dependency.
// Icons come from DesktopEntries, which retires dock-icons.json, the
// has_image_icon() allowlist, and the six hardcoded Papirus paths in the CSS.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Widgets
import ".."
import "../Services"

PanelWindow {
    id: dock

    // The session-wide pin picker, handed down from shell.qml. One scope for
    // every monitor's dock, for the same reason the panels are single scopes:
    // two docks disagreeing about what is staged is not a state worth having.
    property var pinPicker: null
    property var preferences: null

    // Preferences > dock autohide, with a per-monitor override — see
    // Settings.dockAutohideFor. Read from the window's own connector name so
    // one instance of this file, Variant-ed per screen by shell.qml, can
    // answer differently on a laptop panel than on an external display.
    readonly property string monitorName: dock.screen?.name ?? ""
    readonly property bool autohide: Settings.dockAutohideFor(dock.monitorName)
    readonly property bool revealed: !dock.autohide || dockHover.hovered

    anchors { bottom: true; left: true; right: true }
    // Rev 02 floats the dock further off the bottom edge (frame 2a/2c) —
    // spacing3 is the closest step on the closed scale to the mockup's 14px.
    margins.bottom: Tokens.spacing3
    implicitHeight: 44 + Tokens.spacing5
    color: "transparent"
    // The dock is visually a centered pill, but the layer window spans the
    // bottom edge so wlroots can reserve a real workarea strip. Be explicit
    // about that strip: some Hyprland/Quickshell combinations do not infer an
    // exclusive zone for a bottom-anchored layer from ExclusionMode alone. Keep
    // the reserved strip to the dock window's height; the bottom margin is
    // visual breathing room, not extra tiled-window padding.
    exclusionMode: dock.autohide ? ExclusionMode.Ignore : ExclusionMode.Normal
    exclusiveZone: dock.autohide ? 0 : dock.implicitHeight
    WlrLayershell.namespace: "hyprveil-dock"
    WlrLayershell.layer: WlrLayer.Top

    mask: Region { item: dockSurface }

    // Pinned delegates use their own stable model, so opening a window only
    // updates that tile's running state and never reloads the pinned icons.
    readonly property var runningApps: {
        const apps = [];
        const seen = new Set(Pins.pins.map(pin => pin.app_id.toLowerCase()));
        for (const t of Hyprland.toplevels.values) {
            const cls = (t.lastIpcObject?.class ?? "").toLowerCase();
            if (!cls || seen.has(cls)) continue;
            seen.add(cls);
            apps.push(cls);
        }
        return apps;
    }

    // What the row draws: the running apps plus the ones still shrinking away.
    property var drawnApps: []
    onRunningAppsChanged: {
        dock.drawnApps = dock.drawnApps.concat(dock.runningApps.filter(a => !dock.drawnApps.includes(a)));
        prune.restart();
    }
    Timer {
        id: prune
        interval: Tokens.dur3 + 50
        onTriggered: dock.drawnApps = dock.drawnApps.filter(a => dock.runningApps.includes(a))
    }

    component AppTile: DockTile {
        id: appTile
        property int pinIndex: -1
        readonly property var windows: Compositor.toplevelsForClass(appId)
        readonly property var firstWindow: windows[0] ?? null

        entry: {
            // byId() does not notify, and the dock is built before the entries
            // finish loading; reading the list is what makes this run again.
            DesktopEntries.applications.values.length;
            return DesktopEntries.byId(desktopId.replace(/\.desktop$/, ""))
                ?? DesktopEntries.byId(appId) ?? DesktopEntries.heuristicLookup(appId);
        }
        // GNOME's Settings refuses to run outside GNOME; here that name means ours.
        readonly property bool settings: desktopId === "org.gnome.Settings.desktop"
        tooltip: settings ? "Ajustes" : entry?.name ?? appId
        running: firstWindow !== null
        windowCount: windows.length
        active: firstWindow !== null && Hyprland.activeToplevel?.address === firstWindow.address
        draggable: pinIndex >= 0

        onActivated: {
            if (windows.length > 1) picker.visible = !picker.visible;
            else if (settings) { if (dock.preferences) dock.preferences.open = !dock.preferences.open; }
            else if (firstWindow) Compositor.dispatchTo("focuswindow", firstWindow);
            else {
                if (entry) entry.execute();
                else if (desktopId) Quickshell.execDetached(["gtk-launch", desktopId]);
                launching = true;
            }
        }
        onClosed: Compositor.dispatchTo("closewindow", firstWindow)
        onUnpinned: if (pinIndex >= 0) Quickshell.execDetached([
            Quickshell.env("HOME") + "/.config/hypr/scripts/dock-manager.sh", "remove", appId
        ])
        onDragStarted: dock.beginDrag(pinIndex)
        onDragMoved: dx => dock.updateDrag(dx)
        onDragEnded: dock.commitDrag(appTile)
        onDragCanceled: dock.cancelDrag()

        WindowPicker {
            id: picker
            target: appTile
            toplevels: appTile.windows
            onPicked: toplevel => Compositor.dispatchTo("focuswindow", toplevel)
        }
    }

    // ---------------------------------------------------------------------
    // Reordering by dragging.
    //
    // Only the pinned model participates, and it is a contiguous
    // run starting at 0, so the whole thing is index arithmetic: a tile that has
    // travelled one slot's width has moved one position. That avoids mapping
    // pointer coordinates between the tile, the row, and the window on every
    // mouse move, and it stays correct whatever the row is centred on.
    //
    // The pin model is only reordered on release. It is a plain JS array,
    // so a Repeater rebuilds every delegate when it changes — which would
    // destroy the tile mid-drag, taking the mouse grab with it. The indicator
    // shows the destination instead, and the model updates once on release.
    // ---------------------------------------------------------------------
    property int dragFrom: -1
    property int dragTo: -1
    // Captured once when the drag starts rather than bound: the row does not
    // relayout during a drag, and itemAt() is not a notifying property, so a
    // binding on it would silently never re-evaluate anyway.
    property real pinsOriginX: 0

    readonly property int pinCount: Pins.pins.length
    readonly property real slot: 44 + row.spacing

    function beginDrag(index) {
        dock.dragFrom = index;
        dock.dragTo = index;
        dock.pinsOriginX = pinTiles.itemAt(0)?.x ?? 0;
    }

    function updateDrag(dx) {
        if (dock.dragFrom < 0)
            return;
        const moved = dock.dragFrom + Math.round(dx / dock.slot);
        dock.dragTo = Math.max(0, Math.min(dock.pinCount - 1, moved));
    }

    function commitDrag(item) {
        if (dock.dragFrom >= 0 && dock.dragTo !== dock.dragFrom)
            // dock-manager.sh takes the position 1-based, and matches the id
            // against both desktop_id and app_id — so a pin whose desktop entry
            // was never resolved still moves.
            Quickshell.execDetached([
                Quickshell.env("HOME") + "/.config/hypr/scripts/dock-manager.sh",
                "move", item.desktopId ? item.desktopId : item.appId,
                String(dock.dragTo + 1)]);
        dock.cancelDrag();
    }

    function cancelDrag() {
        dock.dragFrom = -1;
        dock.dragTo = -1;
    }

    // Everything visible lives in this one Item so autohide can translate it
    // as a unit and track hover across it as a unit — see the autohide
    // properties above. HoverHandler here (not a background MouseArea) is
    // the same pattern Media.qml/MediaCard.qml use: it reports hover across
    // the whole Item's bounds regardless of which tile's own MouseArea is
    // topmost at the cursor, which a plain background MouseArea would not.
    Item {
        id: dockChrome
        anchors.fill: parent

        HoverHandler { id: dockHover }

        transform: Translate {
            // Slides the dock below the visible edge rather than fading it —
            // a faded-but-still-hoverable dock would dead-zone clicks in the
            // space it used to occupy.
            y: dock.revealed ? 0 : dock.implicitHeight
            Behavior on y {
                NumberAnimation {
                    duration: Motion.duration(Tokens.dur2h)
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Tokens.easeEffect
                }
            }
        }

        Surface {
            id: dockSurface
            anchors.centerIn: parent
            implicitWidth: row.implicitWidth + Tokens.spacing3 * 2
            implicitHeight: row.implicitHeight + Tokens.spacing2h * 2
            elevation: 2
            glass: true
            radius: Tokens.radiusLg

            RowLayout {
                id: row
                anchors.centerIn: parent
                spacing: Tokens.spacing2

                // The pin settings tile. Pinning used to be reachable only through
                // Rofi, which meant the dock's own contents were the one thing on
                // the dock you could not change from the dock.
                //
                // It sits where the Rofi launcher tile used to: that tile was a
                // second way to do what tapping Super already does from anywhere, so
                // the leading slot is better spent on the one control that exists
                // nowhere but the dock.
                DockTile {
                    glyph: "\u{f0403}"
                    tooltip: "Escolher aplicativos fixados"
                    onActivated: if (dock.pinPicker) dock.pinPicker.open = true
                }

                Rectangle {
                    Layout.preferredWidth: 1
                    Layout.preferredHeight: Tokens.spacing6 + Tokens.spacing1
                    Layout.leftMargin: Tokens.spacingHair
                    Layout.rightMargin: Tokens.spacingHair
                    color: Qt.rgba(1, 1, 1, Tokens.elev0Border)
                }

                Repeater {
                    id: pinTiles
                    model: Pins.pins

                    AppTile {
                        required property var modelData
                        required property int index
                        pinIndex: index
                        appId: modelData.app_id
                        desktopId: modelData.desktop_id || Compositor.desktopIdForApp(appId)
                    }
                }

                Repeater {
                    model: ScriptModel { values: dock.drawnApps }

                    AppTile {
                        required property string modelData
                        appId: modelData
                        desktopId: Compositor.desktopIdForApp(appId)
                        temporary: true
                        present: dock.runningApps.includes(modelData)
                    }
                }

                Rectangle {
                    Layout.preferredWidth: 1
                    Layout.preferredHeight: Tokens.spacing6 + Tokens.spacing1
                    Layout.leftMargin: Tokens.spacingHair
                    Layout.rightMargin: Tokens.spacingHair
                    color: Qt.rgba(1, 1, 1, Tokens.elev0Border)
                }

                // The trash tile, in the trailing slot every dock puts it in.
                //
                // Stateless on purpose: there is no full/empty variant of the glyph
                // and no dot, because knowing which one to draw means watching
                // ~/.local/share/Trash/files, and Quickshell watches files rather
                // than directories — so the only way to keep it truthful would be
                // the timer-and-subprocess loop the rest of this dock exists to
                // retire. `trash:///` is the XDG-standard URI, and nautilus is
                // launched directly rather than through xdg-open: almost nothing
                // registers x-scheme-handler/trash, and xdg-open answers an
                // unregistered scheme by handing the URI to the default browser.
                DockTile {
                    glyph: "\u{f0a79}"
                    tooltip: "Lixeira"
                    onActivated: Quickshell.execDetached(
                        ["nautilus", "--new-window", "trash:///"])
                }
            }

            // The drop indicator: where the lifted tile lands if released now.
            //
            // Drawn as a gap marker between two slots rather than a highlight on the
            // target tile, because "swap with this one" and "insert before this one"
            // look identical as a highlight and only one of them is what happens.
            Rectangle {
                // Dragging right lands the tile AFTER the tile currently at dragTo,
                // dragging left lands it BEFORE — same index, opposite edge.
                readonly property int boundary:
                    dock.dragTo > dock.dragFrom ? dock.dragTo + 1 : dock.dragTo

                visible: dock.dragFrom >= 0 && dock.dragTo !== dock.dragFrom
                width: 2
                height: 44
                radius: Tokens.radiusPill
                // Chrome-lifted: this 2px bar is drawn straight onto the dock, and a
                // drop marker that cannot be seen is the one thing this control has
                // to communicate.
                color: Accent.accentOnChrome
                y: row.y + (row.height - height) / 2
                x: row.x + dock.pinsOriginX + boundary * dock.slot
                   - row.spacing / 2 - width / 2

                Behavior on x {
                    NumberAnimation {
                        duration: Motion.duration(Tokens.dur2)
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Tokens.easeOut
                    }
                }
            }
        }
    }
}
