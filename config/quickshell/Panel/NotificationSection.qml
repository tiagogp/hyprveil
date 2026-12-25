// Notification history, plus do-not-disturb and clear-all.
//
// Reuses NotificationCard at popup: false, so a notification looks the same
// whether you caught it live or are reading it back — the two surfaces drifting
// apart is how the same message ends up looking like two different products.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import ".."
import "../Services"
import "../Notif"

Section {
    id: root
    glyph: "\u{f009a}"
    title: "Notificações"

    // The Popups scope, passed down from shell.qml. One server, one history.
    property var notifications: null

    // The Settings page has its own switch for this.
    property bool showDnd: true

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
            unread: byApp[key].filter(n => !n.read).length,
            sids: byApp[key].map(n => n.sid)
        }));
    }

    // Apps whose earlier notifications are unfolded.
    property var unfolded: []
    function toggleGroup(app: string): void {
        unfolded = unfolded.includes(app) ? unfolded.filter(a => a !== app) : unfolded.concat([app]);
    }

    ToggleRow {
        visible: root.showDnd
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
            renderType: Text.CurveRendering
            text: {
                const unread = root.notifications?.unreadCount ?? 0;
                return unread === 0 ? "Tudo lido" : unread === 1 ? "1 não lida" : unread + " não lidas";
            }
            font.family: Tokens.fontUi
            font.pixelSize: Tokens.textSm
            font.weight: Tokens.weightSemibold
            color: Tokens.text
        }

        Button {
            visible: (root.notifications?.unreadCount ?? 0) > 0
            text: "Marcar como lidas"
            quiet: true
            accessibleName: "Marcar todas as notificações como lidas"
            onClicked: root.notifications?.markAllRead()
        }
        Button {
            text: "Apagar todas"
            quiet: true
            accessibleName: "Apagar todas as notificações"
            onClicked: root.notifications?.clearAll()
        }
    }

    EmptyState {
        visible: !root.hasHistory
        glyph: "\u{f009a}"
        text: "Nenhuma notificação"
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: Tokens.spacing2
        visible: root.items.length > 0

        Repeater {
            // The panel scrolls; the cap only bounds how many cards are built.
            model: root.items.slice(0, 40)

            NotificationCard {
                required property var modelData
                Layout.fillWidth: true
                notif: modelData
                received: root.notifications?.receivedAt(modelData)
                popup: false
                unread: root.notifications?.isUnread(modelData) ?? false
                onRead: root.notifications?.markRead(modelData)
                onDismissed: root.notifications?.remove(modelData)
            }
        }
    }

    // Grouped history from before this session — see earlierGroups above.
    // One row per app, so a chat client cannot bury the rest; a click unfolds
    // its messages, each with its own delete button.
    ColumnLayout {
        Layout.fillWidth: true
        Layout.topMargin: root.items.length > 0 ? Tokens.spacing2 : 0
        spacing: Tokens.spacing1
        visible: root.earlierGroups.length > 0

        Text {
            renderType: Text.CurveRendering
            Layout.fillWidth: true
            text: "Anteriores"
            visible: root.items.length > 0
            font.family: Tokens.fontUi
            font.pixelSize: Tokens.text2xs
            font.weight: Tokens.weightSemibold
            color: Tokens.muted
        }

        Repeater {
            // Keep one row per app, regardless of the number of notifications.
            model: root.earlierGroups.slice(0, 20)

            Rectangle {
                id: entry
                required property var modelData
                Layout.fillWidth: true
                readonly property bool several: modelData.entries.length > 1
                readonly property bool open: several && root.unfolded.includes(modelData.app)
                implicitHeight: line.implicitHeight + Tokens.spacing2 * 2
                    + (open ? messages.implicitHeight + Tokens.spacing2 : 0)
                radius: Tokens.radiusMd
                antialiasing: true
                color: headerMouse.containsMouse ? Tokens.controlHover : Tokens.card

                MouseArea {
                    id: headerMouse
                    anchors { left: parent.left; right: parent.right; top: parent.top }
                    height: line.implicitHeight + Tokens.spacing2 * 2
                    enabled: entry.several
                    hoverEnabled: enabled
                    cursorShape: Qt.PointingHandCursor
                    activeFocusOnTab: enabled
                    Accessible.role: Accessible.Button
                    Accessible.name: (entry.open ? "Recolher " : "Mostrar ") + "notificações de " + entry.modelData.app
                    Accessible.onPressAction: root.toggleGroup(entry.modelData.app)
                    Keys.onReturnPressed: root.toggleGroup(entry.modelData.app)
                    Keys.onSpacePressed: root.toggleGroup(entry.modelData.app)
                    onClicked: root.toggleGroup(entry.modelData.app)
                }

                RowLayout {
                    id: line
                    anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: Tokens.spacing2 }
                    anchors.leftMargin: Tokens.spacing3
                    anchors.rightMargin: Tokens.spacing2
                    spacing: Tokens.spacing3

                    Item {
                        implicitWidth: Tokens.iconLg
                        implicitHeight: Tokens.iconLg
                        IconImage {
                            id: appIcon
                            anchors.fill: parent
                            source: Icons.resolve(entry.modelData.latest.appIcon, "", entry.modelData.app.toLowerCase(), false)
                            visible: String(source) !== ""
                        }
                        Glyph {
                            anchors.centerIn: parent
                            visible: !appIcon.visible
                            text: "\u{f009a}"
                            size: Tokens.iconMd
                            color: Tokens.muted
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: Tokens.spacingHair
                        Text {
                            renderType: Text.CurveRendering
                            Layout.fillWidth: true
                            text: entry.modelData.app + (entry.modelData.entries.length > 1 ? " · " + entry.modelData.entries.length : "")
                            textFormat: Text.PlainText
                            font.family: Tokens.fontUi
                            font.pixelSize: Tokens.textSm
                            font.weight: Tokens.weightMedium
                            color: Tokens.text
                            elide: Text.ElideRight
                        }
                        Text {
                            renderType: Text.CurveRendering
                            Layout.fillWidth: true
                            text: entry.modelData.latest.summary ?? ""
                            textFormat: Text.PlainText
                            font.family: Tokens.fontUi
                            font.pixelSize: Tokens.textXs
                            color: Tokens.muted
                            elide: Text.ElideRight
                        }
                    }

                    Rectangle {
                        visible: entry.modelData.unread > 0
                        implicitWidth: 7
                        implicitHeight: 7
                        radius: Tokens.radiusPill
                        color: Accent.accentOnChrome
                    }
                    Text {
                        renderType: Text.CurveRendering
                        text: Time.ago(new Date(entry.modelData.latest.ts * 1000))
                        font.family: Tokens.fontUi
                        font.pixelSize: Tokens.text2xs
                        color: Tokens.muted
                    }
                    Glyph {
                        visible: entry.several
                        text: entry.open ? "\u{f0143}" : "\u{f0140}"
                        size: Tokens.iconSm
                        color: Tokens.muted
                    }
                    Button {
                        quiet: true
                        glyph: "\u{f0156}"
                        accessibleName: "Apagar notificações de " + entry.modelData.app
                        onClicked: root.clearGroup(entry.modelData.sids)
                    }
                }

                ColumnLayout {
                    id: messages
                    visible: entry.open
                    anchors { left: parent.left; right: parent.right; top: line.bottom; topMargin: Tokens.spacing1 }
                    anchors.leftMargin: Tokens.spacing3 * 2 + Tokens.iconLg
                    anchors.rightMargin: Tokens.spacing2
                    spacing: 0
                    Repeater {
                        model: entry.open ? entry.modelData.entries : []
                        RowLayout {
                            id: message
                            required property var modelData
                            Layout.fillWidth: true
                            spacing: Tokens.spacing2
                            Text {
                                Layout.fillWidth: true
                                renderType: Text.CurveRendering
                                text: message.modelData.summary || "Sem título"
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                                font.family: Tokens.fontUi
                                font.pixelSize: Tokens.textXs
                                color: message.modelData.read ? Tokens.muted : Tokens.text
                            }
                            Text {
                                renderType: Text.CurveRendering
                                text: Time.ago(new Date(message.modelData.ts * 1000))
                                font.family: Tokens.fontUi
                                font.pixelSize: Tokens.text2xs
                                color: Tokens.muted
                            }
                            Button {
                                visible: !message.modelData.read
                                quiet: true
                                glyph: "\u{f012c}"
                                accessibleName: "Marcar como lida"
                                onClicked: root.notifications?.markPersistedRead(message.modelData.sid)
                            }
                            Button {
                                quiet: true
                                glyph: "\u{f0156}"
                                accessibleName: "Apagar notificação"
                                onClicked: root.notifications?.removePersisted(message.modelData.sid)
                            }
                        }
                    }
                }
            }
        }
    }
}
