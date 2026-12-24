// Ateliê top bar: one continuous surface or three detached islands.
//
// The full-width PanelWindow still reserves one predictable strip and handles
// every monitor, but only the glass bar accepts pointer input. Region keeps the
// outer margins true click-through space instead of invisible layer-shell hit
// targets.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import ".."
import "../Services"

PanelWindow {
    id: bar

    property var notifications: null
    property var quickSettings: null
    property var wallpapers: null
    property var calendar: null

    readonly property real monitorWidth: screen?.width ?? width
    readonly property string displayMode:
        monitorWidth >= 1600 ? "full"
        : monitorWidth >= 1280 ? "standard" : "compact"
    readonly property bool full: displayMode === "full"
    readonly property bool compact: displayMode === "compact"
    readonly property bool showMediaLabel: displayMode !== "compact"

    readonly property bool islands: (Settings.bar.layout ?? "islands") === "islands"
    // Each wing gets half the space outside the clock. Neither wing's content
    // can push the clock away from the physical centre of this output.
    readonly property real islandPadding: islands ? Tokens.spacing3 : 0
    readonly property real wingWidth: Math.max(0,
        (contentFrame.width - clockIsland.width) / 2 - Tokens.spacing3)
    readonly property real sideBudget: Math.max(0, wingWidth - islandPadding * 2)
    readonly property bool minimal: sideBudget < 300

    // Rev 02's detached-chrome geometry: inset 12 on the sides, 10 off the top
    // — an asymmetric margin rather than the uniform 10 every edge used before,
    // so the bar reads as floating clear of the corner rather than centred in
    // a padding box.
    anchors { top: true; left: true; right: true }
    margins { top: Tokens.spacing2h; left: Tokens.spacing3; right: Tokens.spacing3 }

    implicitHeight: 44
    color: "transparent"
    WlrLayershell.namespace: "hyprveil-bar"
    WlrLayershell.layer: WlrLayer.Top

    // An empty gap between islands must pass clicks to the window beneath it.
    // Region does not follow Item.visible, so inactive shapes have zero width.
    component BarHitRegion: Region {
        id: hitRegion
        Component.onCompleted: {
            // Older Quickshell builds only have rectangular input regions.
            if (typeof hitRegion.radius !== "undefined")
                hitRegion.radius = Qt.binding(() => Tokens.radiusMd);
        }
    }

    mask: BarHitRegion {
        width: bar.islands ? 0 : bar.width
        height: bar.height
        BarHitRegion {
            x: contentFrame.x + leftIsland.x
            y: leftIsland.y
            width: bar.islands ? leftIsland.width : 0
            height: leftIsland.height
        }
        BarHitRegion {
            x: contentFrame.x + clockIsland.x
            y: clockIsland.y
            width: bar.islands ? clockIsland.width : 0
            height: clockIsland.height
        }
        BarHitRegion {
            x: contentFrame.x + rightIsland.x
            y: rightIsland.y
            width: bar.islands ? rightIsland.width : 0
            height: rightIsland.height
        }
    }

    // Quick settings and the calendar grab pointer input to close on an
    // outside click; the bar registers itself so that grab doesn't swallow
    // clicks on its own buttons — including the one that opened the panel.
    Component.onCompleted: {
        quickSettings?.registerBar(bar);
        calendar?.registerBar(bar);
    }
    Component.onDestruction: {
        quickSettings?.unregisterBar(bar);
        calendar?.unregisterBar(bar);
    }

    Item {
        id: barSurface
        anchors.fill: parent

        Surface {
            anchors.fill: parent
            visible: !bar.islands
            elevation: 0
            glass: true
            radius: Tokens.radiusMd
        }

        Item {
            id: contentFrame
            anchors.fill: parent
            anchors.leftMargin: bar.islands ? 0 : Tokens.spacing3
            anchors.rightMargin: bar.islands ? 0 : Tokens.spacing3

            Surface {
                id: leftIsland
                visible: bar.islands
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                width: leftContent.width + bar.islandPadding * 2
                height: bar.height
                elevation: 0
                glass: true
            }
            Surface {
                id: clockIsland
                visible: bar.islands
                anchors.centerIn: parent
                width: centerButton.width + bar.islandPadding * 2
                height: bar.height
                elevation: 0
                glass: true
            }
            Surface {
                id: rightIsland
                visible: bar.islands
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: rightContent.width + bar.islandPadding * 2
                height: bar.height
                elevation: 0
                glass: true
            }

            RowLayout {
                id: leftContent
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: bar.islandPadding
                width: Math.min(implicitWidth, bar.sideBudget)
                height: implicitHeight
                clip: true
                spacing: Tokens.spacing2

                BrandMark {
                    id: brandMark
                    visible: bar.sideBudget >= 100
                    Layout.alignment: Qt.AlignVCenter
                }

                Text {
                    id: brand
                    visible: bar.sideBudget >= 230
                    text: "hyprveil"
                    font.family: Tokens.fontUi
                    font.pixelSize: Tokens.textSm
                    font.weight: Tokens.weightMedium
                    color: Tokens.text
                    renderType: Text.CurveRendering
                    Layout.rightMargin: Tokens.spacing1
                }

                Workspaces {
                    id: workspaces
                    maximumVisibleCount: Math.max(1, Math.floor(
                        (bar.sideBudget
                            - (brandMark.visible ? brandMark.implicitWidth + leftContent.spacing : 0)
                            - (brand.visible ? brand.implicitWidth + Tokens.spacing1 + leftContent.spacing : 0)
                            - (bar.full && bar.sideBudget >= 400 ? 140 : 0)) / 56))
                }

                BarDivider { visible: bar.full && bar.sideBudget >= 400 }

                Text {
                    Layout.maximumWidth: bar.full ? 240 : 140
                    visible: bar.full && bar.sideBudget >= 400
                    text: Compositor.activeTitle
                    font.family: Tokens.fontUi
                    font.pixelSize: Tokens.textXs
                    font.weight: Tokens.weightMedium
                    color: Tokens.muted
                    elide: Text.ElideRight
                    renderType: Text.CurveRendering
                }
            }

            Rectangle {
                id: centerButton
                readonly property bool active: bar.calendar?.open ?? false
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.verticalCenter: parent.verticalCenter
                implicitWidth: centerRow.implicitWidth + Tokens.spacing5
                implicitHeight: Tokens.iconHit
                width: implicitWidth
                height: implicitHeight
                radius: Tokens.radiusSm
                color: active ? Accent.accentSoft : "transparent"

                Behavior on color {
                    ColorAnimation {
                        duration: Motion.duration(Tokens.dur1)
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Tokens.easeStandard
                    }
                }

                RowLayout {
                    id: centerRow
                    anchors.centerIn: parent
                    spacing: Tokens.spacing1h

                    Glyph {
                        text: "\u{f00ed}"
                        size: Tokens.iconSm
                        color: centerButton.active ? Accent.accentOnChrome : Accent.dimOnChrome

                        // The glyph's ink sits a couple of px below the
                        // Nerd Font's own vertical center, so AlignVCenter
                        // reads as low next to the date text; nudge it up
                        // to match dateTime's optical center.
                        transform: Translate { y: -2 }

                        Behavior on color {
                            ColorAnimation {
                                duration: Motion.duration(Tokens.dur1)
                                easing.type: Easing.BezierSpline
                                easing.bezierCurve: Tokens.easeStandard
                            }
                        }
                    }

                    Text {
                        id: dateTime
                        text: bar.compact ? Time.clock : Time.shortDate + " · " + Time.clock
                        font.family: Tokens.fontUi
                        font.pixelSize: Tokens.textSm
                        font.weight: Tokens.weightSemibold
                        color: centerButton.active
                            ? Accent.accentOnChrome : Tokens.text
                        renderType: Text.CurveRendering

                        Behavior on color {
                            ColorAnimation {
                                duration: Motion.duration(Tokens.dur1)
                                easing.type: Easing.BezierSpline
                                easing.bezierCurve: Tokens.easeStandard
                            }
                        }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: if (bar.calendar)
                        bar.calendar.open = !bar.calendar.open
                }

                Accessible.role: Accessible.Button
                Accessible.name: "Abrir calendário, " + dateTime.text
            }

            RowLayout {
                id: rightContent
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.rightMargin: bar.islandPadding
                width: Math.min(implicitWidth, bar.sideBudget)
                height: implicitHeight
                clip: true
                spacing: 0

                BarAction {
                    visible: bar.minimal
                    glyph: "\u{f0493}"
                    tooltip: "Central de controle"
                    active: bar.quickSettings?.open ?? false
                    onClicked: bar.quickSettings?.toggleSection("all")
                }

                Media {
                    id: media
                    visible: active && bar.sideBudget >= 620
                    // Calm Mode collapses media to its icon-only form, same
                    // as the compact breakpoint already does — one code path
                    // for "less room" and "less noise wanted" rather than two.
                    displayMode: (bar.showMediaLabel && !CalmMode.collapseMedia) ? "full" : "icon"
                    labelMaximumWidth: bar.full
                        ? (bar.monitorWidth >= 2560 ? 200 : 120) : 84
                }

                BarDivider {
                    visible: media.visible
                    Layout.leftMargin: Tokens.spacing1
                    Layout.rightMargin: Tokens.spacing1
                }

                Tray {
                    id: tray
                    visible: count > 0 && !bar.minimal
                    // At 1600px one icon costs the same width as the drawer action;
                    // larger trays collapse until there is enough room to keep the
                    // true center clock clear.
                    // Calm Mode also collapses it regardless of width — "tray
                    // sob demanda" — since a visible tray is exactly the kind
                    // of ambient noise the mode exists to remove.
                    collapsed: bar.sideBudget < 700 || !bar.full || count > (bar.monitorWidth >= 1920 ? 5 : 2)
                        || CalmMode.trayOnDemand
                }

                BarDivider {
                    visible: tray.visible
                    Layout.leftMargin: Tokens.spacing1
                    Layout.rightMargin: Tokens.spacing1
                }

                SysMonitor {
                    visible: bar.full && bar.sideBudget >= 860
                    compact: bar.sideBudget < 1100
                }

                BarDivider {
                    visible: bar.full && bar.sideBudget >= 860
                    Layout.leftMargin: Tokens.spacing1
                    Layout.rightMargin: Tokens.spacing1
                }

                StatusCluster {
                    visible: !bar.minimal
                    quickSettings: bar.quickSettings
                    displayMode: bar.sideBudget < 440 ? "compact" : bar.displayMode
                }

                BarDivider {
                    visible: !bar.minimal
                    Layout.leftMargin: Tokens.spacing1
                    Layout.rightMargin: Tokens.spacing1
                }

                BarAction {
                    visible: !bar.compact && bar.sideBudget >= 420
                    glyph: "\u{f0976}"
                    tooltip: "Papéis de parede"
                    active: bar.wallpapers?.open ?? false
                    onClicked: if (bar.wallpapers)
                        bar.wallpapers.open = !bar.wallpapers.open
                }

                BarAction {
                    id: notificationAction
                    visible: !bar.minimal

                    readonly property int count:
                        bar.notifications?.unreadCount ?? 0
                    readonly property bool dnd:
                        bar.notifications?.dontDisturb ?? false

                    glyph: dnd ? "\u{f009b}" : "\u{f009a}"
                    tooltip: dnd ? "Não perturbe"
                        : count === 1 ? "1 notificação não lida" : count > 1 ? `${count} notificações não lidas` : "Notificações"
                    glyphColor: dnd ? Accent.dimOnChrome
                        : count > 0 ? Accent.accentOnChrome : Tokens.muted
                    active: (bar.quickSettings?.open ?? false)
                        && bar.quickSettings?.view === "notifications"
                    onClicked: bar.quickSettings?.toggleSection("notifications")
                    onRightClicked: if (bar.notifications)
                        bar.notifications.dontDisturb = !bar.notifications.dontDisturb

                    Rectangle {
                        readonly property string countLabel:
                            notificationAction.count > 9 ? "9+"
                            : String(notificationAction.count)

                        visible: notificationAction.count > 0 && !notificationAction.dnd
                        anchors.top: parent.top
                        anchors.right: parent.right
                        anchors.topMargin: Tokens.spacingHair
                        anchors.rightMargin: Tokens.spacingHair
                        implicitHeight: Tokens.spacing3
                        implicitWidth: Math.max(implicitHeight,
                            badgeText.implicitWidth + Tokens.spacing1)
                        radius: Tokens.radiusPill
                        color: Accent.accentOnChrome
                        border.width: 1
                        border.color: Tokens.glass

                        Text {
                            id: badgeText
                            anchors.centerIn: parent
                            text: parent.countLabel
                            font.family: Tokens.fontUi
                            font.pixelSize: 9
                            font.weight: Tokens.weightSemibold
                            color: Accent.accentFg
                            renderType: Text.CurveRendering
                        }
                    }
                }

                // The corner: you, and behind it everything about the computer.
                Rectangle {
                    id: corner
                    readonly property bool active: (bar.quickSettings?.open ?? false)
                        && bar.quickSettings?.view === "all"
                    visible: !bar.minimal
                    implicitWidth: Tokens.iconHit
                    implicitHeight: Tokens.iconHit
                    radius: Tokens.radiusSm
                    color: active ? Accent.accentSoft : cornerMouse.containsMouse ? Tokens.controlHover : "transparent"
                    Behavior on color { ColorAnimation { duration: Motion.duration(Tokens.dur1) } }
                    Accessible.role: Accessible.Button
                    Accessible.name: "Central de controle"

                    Avatar {
                        anchors.centerIn: parent
                        size: Tokens.iconLg
                        photo: User.photo
                        name: User.name
                        revision: User.revision
                        scale: cornerMouse.pressed ? 0.9 : 1
                        Behavior on scale { NumberAnimation { duration: Motion.duration(Tokens.dur1) } }
                    }
                    MouseArea {
                        id: cornerMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        cursorShape: Qt.PointingHandCursor
                        onClicked: event => {
                            if (event.button === Qt.RightButton && bar.quickSettings?.session)
                                bar.quickSettings.session.open = true;
                            else bar.quickSettings?.toggleSection("all");
                        }
                    }
                    BarTooltip {
                        target: corner
                        text: User.name
                        requested: cornerMouse.containsMouse && !corner.active
                    }
                }
            }
        }
    }
}
