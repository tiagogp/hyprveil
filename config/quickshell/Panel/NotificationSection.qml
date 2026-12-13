// Notification history, plus do-not-disturb and clear-all.
//
// Reuses NotificationCard at popup: false, so a notification looks the same
// whether you caught it live or are reading it back — the two surfaces drifting
// apart is how the same message ends up looking like two different products.
import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."
import "../Notif"

Section {
    id: root
    glyph: "\u{f009a}"
    title: "Notificações"

    // The Popups scope, passed down from shell.qml. One server, one history.
    property var notifications: null

    readonly property var items:
        notifications?.notifications?.values?.slice()?.reverse() ?? []
    readonly property bool hasHistory: items.length > 0 || earlierGroups.length > 0

    function clearGroup(sids) {
        // Removing an entry rebuilds the delegates, so keep the loop in the section.
        const history = notifications;
        for (const sid of sids) history?.removePersisted(sid);
    }

    // Persisted entries from a session before this one — see Popups.sessionStartTs
    // — grouped by app so a dozen notifications from one chat client collapse
    // into one row instead of burying everything else in the panel. Newest
    // group first, and within a group, newest entry first.
    readonly property var earlierGroups: {
        const cutoff = notifications?.sessionStartTs ?? 0;
        const earlier = (notifications?.persistedHistory ?? []).filter(n => n.ts < cutoff);
        const order = [];
        const byApp = Object.create(null);
        for (const n of earlier) {
            const key = n.app || "Aplicativo";
            if (!byApp[key]) { byApp[key] = []; order.push(key); }
            byApp[key].push(n);
        }
        return order.map(key => ({
            app: key,
            entries: byApp[key],
            latest: byApp[key][0],
            sids: byApp[key].map(n => n.sid)
        }));
    }

    ToggleRow {
        label: "Não perturbe"
        status: checked ? "Alertas silenciados" : "Alertas na tela"
        glyph: checked ? "\u{f009b}" : "\u{f009a}"
        interactive: root.notifications !== null
        checked: root.notifications?.dontDisturb ?? false
        onToggled: value => root.notifications.dontDisturb = value
    }

    RowLayout {
        Layout.fillWidth: true
        Layout.topMargin: Tokens.spacing2
        visible: root.hasHistory
        spacing: Tokens.spacing2

        Text {
            Layout.fillWidth: true
            renderType: Text.NativeRendering
            text: root.items.length > 0 ? "Recentes" : "Histórico"
            font.family: Tokens.fontUi
            font.pixelSize: Tokens.textSm
            font.weight: Tokens.weightSemibold
            color: Tokens.text
        }

        Button {
            text: "Limpar"
            quiet: true
            accessibleName: "Limpar histórico de notificações"
            onClicked: root.notifications?.clearAll()
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        Layout.topMargin: Tokens.spacing4
        Layout.bottomMargin: Tokens.spacing4
        visible: !root.hasHistory
        spacing: Tokens.spacing2

        Rectangle {
            Layout.alignment: Qt.AlignHCenter
            implicitWidth: 48
            implicitHeight: 48
            radius: Tokens.radiusPill
            color: Tokens.surface

            Glyph {
                anchors.centerIn: parent
                text: "\u{f009a}"
                color: Tokens.muted
                size: Tokens.iconLg
            }
        }
        Text {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            text: "Nenhuma notificação"
            color: Tokens.muted
            font.family: Tokens.fontUi
            font.pixelSize: Tokens.textSm
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: Tokens.spacing2
        visible: root.items.length > 0

        Repeater {
            // Capped rather than scrolled: the panel is already the full height
            // of a section stack, and an unbounded history would push the
            // wallpaper entry off screen.
            model: root.items.slice(0, 6)

            NotificationCard {
                required property var modelData
                Layout.fillWidth: true
                notif: modelData
                received: root.notifications?.receivedAt(modelData)
                popup: false
                onDismissed: modelData.dismiss()
            }
        }
    }

    // Grouped history from before this session — see earlierGroups above.
    // One row per app, not per notification: expanding every message from a
    // chat client individually is exactly the inbox-complexity the roadmap
    // calls out as unwanted.
    ColumnLayout {
        Layout.fillWidth: true
        Layout.topMargin: root.items.length > 0 ? Tokens.spacing2 : 0
        spacing: Tokens.spacing1
        visible: root.earlierGroups.length > 0

        Text {
            renderType: Text.NativeRendering
            Layout.fillWidth: true
            text: "Anteriores"
            visible: root.items.length > 0
            font.family: Tokens.fontUi
            font.pixelSize: Tokens.text2xs
            font.weight: Tokens.weightSemibold
            color: Tokens.dim
        }

        Repeater {
            // Keep one row per app, regardless of the number of notifications.
            model: root.earlierGroups.slice(0, 8)

            RowLayout {
                required property var modelData
                Layout.fillWidth: true
                spacing: Tokens.spacing2

                Glyph {
                    text: "\u{f05da}"
                    size: Tokens.iconSm
                    color: Tokens.muted
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: Tokens.spacingHair
                    Text {
                        renderType: Text.NativeRendering
                        Layout.fillWidth: true
                        text: modelData.app + (modelData.entries.length > 1 ? " · " + modelData.entries.length : "")
                        textFormat: Text.PlainText
                        font.family: Tokens.fontUi
                        font.pixelSize: Tokens.textSm
                        font.weight: Tokens.weightMedium
                        color: Tokens.text
                        elide: Text.ElideRight
                    }
                    Text {
                        renderType: Text.NativeRendering
                        Layout.fillWidth: true
                        text: modelData.latest.summary ?? ""
                        textFormat: Text.PlainText
                        font.family: Tokens.fontUi
                        font.pixelSize: Tokens.textXs
                        color: Tokens.muted
                        elide: Text.ElideRight
                    }
                }

                Button {
                    quiet: true
                    glyph: "\u{f0156}"
                    accessibleName: "Limpar histórico de " + modelData.app
                    onClicked: root.clearGroup(modelData.sids)
                }
            }
        }
    }
}
