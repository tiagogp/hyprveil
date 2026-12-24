// The calendar dropdown.
//
// The bar has always carried a clock and nothing behind it — clicking the time
// did nothing, which is the one place a calendar is expected. This is the panel
// that answers that click. It reads today from the shared Time singleton (see
// Time.qml) so the highlighted day rolls over at midnight without a poll of its
// own, and keeps its OWN view month/year so paging back to April does not touch
// what the rest of the shell thinks the date is.
//
// A top-centre dropdown rather than a full-screen modal: it is a glance, not a task,
// and it sits under the clock it was opened from — the same family as the
// quick-settings panel, and anchored the same way.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import ".."
import "../Services"

Scope {
    id: root

    property bool open: false

    // The month on screen, held apart from Time.today so paging does not move
    // the shell's clock. Reset to the current month every time the panel opens —
    // a calendar that reopens on March because that is where it was left is a
    // calendar answering a question nobody asked.
    property int viewYear: Time.today.getFullYear()
    property int viewMonth: Time.today.getMonth() // 0-11

    // Upcoming events — see hypr/scripts/calendar-events.sh. Loaded only when
    // the calendar actually opens, never at shell startup: the roadmap's
    // "lazy load" requirement for this item, and there is nothing to show
    // before the panel that would show it exists.
    property var upcomingEvents: []

    onOpenChanged: {
        if (open) {
            resetToToday();
            eventsLoader.running = true;
        }
    }

    Process {
        id: eventsLoader
        command: [Quickshell.env("HOME") + "/.config/hypr/scripts/calendar-events.sh", "upcoming", "3"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.upcomingEvents = JSON.parse(text);
                } catch (e) {
                    // No ICS source configured, or nothing parsed — the
                    // month grid below is the complete fallback either way,
                    // exactly as if this Process had never run.
                    root.upcomingEvents = [];
                }
            }
        }
    }

    function eventTimeLabel(raw) {
        // DTSTART;VALUE=DATE has no time component (8 digits, no "T") — an
        // all-day event reads as a bare date rather than a false midnight.
        if (raw.length === 8)
            return Qt.formatDate(new Date(Number(raw.slice(0, 4)), Number(raw.slice(4, 6)) - 1, Number(raw.slice(6, 8))), "d/MM");
        const y = Number(raw.slice(0, 4)), mo = Number(raw.slice(4, 6)) - 1, d = Number(raw.slice(6, 8));
        const hh = Number(raw.slice(9, 11)), mm = Number(raw.slice(11, 13));
        const dt = raw.endsWith("Z") ? new Date(Date.UTC(y, mo, d, hh, mm)) : new Date(y, mo, d, hh, mm);
        return Qt.formatDateTime(dt, "d/MM, HH:mm");
    }

    function resetToToday(): void {
        root.viewYear = Time.today.getFullYear();
        root.viewMonth = Time.today.getMonth();
    }

    function step(delta: int): void {
        let m = root.viewMonth + delta;
        let y = root.viewYear;
        // Normalise across year boundaries in both directions.
        while (m < 0) {
            m += 12;
            y -= 1;
        }
        while (m > 11) {
            m -= 12;
            y += 1;
        }
        root.viewMonth = m;
        root.viewYear = y;
    }

    // The cells of the month grid, padded to whole Sunday-first weeks. 0 is a
    // blank leading/trailing cell; 1..N are the days. Built once per view month
    // rather than per cell so the 42 delegates below read an array instead of
    // each recomputing the month's shape.
    readonly property int _daysInMonth: new Date(viewYear, viewMonth + 1, 0).getDate()
    readonly property int _leading: new Date(viewYear, viewMonth, 1).getDay() // 0=Sun
    readonly property var cells: {
        const out = [];
        for (let i = 0; i < root._leading; i++)
            out.push(0);
        for (let d = 1; d <= root._daysInMonth; d++)
            out.push(d);
        while (out.length % 7 !== 0)
            out.push(0);
        return out;
    }

    // The view month contains today, so a day number is today only when the
    // month and year also match — otherwise the same date one month back would
    // light up too.
    readonly property bool _viewIsThisMonth: viewYear === Time.today.getFullYear() && viewMonth === Time.today.getMonth()
    readonly property int _todayDate: Time.today.getDate()

    // The interface is in Portuguese whatever the session locale is, so the
    // calendar names its months and days in Portuguese too.
    readonly property var months: ["Janeiro", "Fevereiro", "Março", "Abril", "Maio", "Junho",
        "Julho", "Agosto", "Setembro", "Outubro", "Novembro", "Dezembro"]
    readonly property string monthLabel: months[viewMonth] + " de " + viewYear

    readonly property var weekdayLabels: ["dom", "seg", "ter", "qua", "qui", "sex", "sáb"]

    // Bar windows, one per monitor, registered by Bar.qml itself. Exempt from
    // the outside-click dismissal below — see QuickSettings.qml, which the
    // same reasoning was written against.
    property var barWindows: []

    function registerBar(bar): void {
        if (root.barWindows.indexOf(bar) === -1)
            root.barWindows = root.barWindows.concat([bar]);
    }
    function unregisterBar(bar): void {
        root.barWindows = root.barWindows.filter(w => w !== bar);
    }

    PanelWindow {
        id: win
        screen: Displays.popupScreen
        visible: motion.shown
        anchors {
            top: true
        }
        exclusionMode: ExclusionMode.Ignore
        readonly property var activeBar: root.barWindows.find(bar => bar.screen?.name === win.screen?.name) ?? null
        readonly property real topInset: activeBar ? activeBar.height + activeBar.margins.top + Tokens.spacing2 : 44 + Tokens.spacing2h + Tokens.spacing2
        margins {
            top: win.topInset
        }

        implicitWidth: Math.max(0, Math.min(300, (screen?.width ?? 300) - Tokens.spacing4 * 2))
        implicitHeight: Math.min(column.implicitHeight + Tokens.spacing3 * 2, Math.max(0, (screen?.height ?? 720) - topInset - Tokens.spacing4))
        color: "transparent"
        WlrLayershell.namespace: "hyprveil-calendar"
        WlrLayershell.layer: WlrLayer.Top
        // OnDemand for the same reason as the quick-settings panel: it needs
        // Escape, but must not pull the keyboard off the focused window merely
        // by being open.
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

        // Same click-outside-to-close grab as QuickSettings.qml, and for the
        // same reason.
        HyprlandFocusGrab {
            id: focusGrab
            windows: [win].concat(root.barWindows)
            onCleared: root.open = false
        }
        onVisibleChanged: focusGrab.active = visible

        Reveal {
            id: motion
            anchors.fill: parent
            open: root.open
        }

        Surface {
            id: panel
            anchors.fill: parent
            glass: true
            opacity: Math.min(1, motion.value * 2)
            transform: [
                Scale {
                    origin.x: panel.width / 2
                    xScale: 0.97 + 0.03 * motion.value
                    yScale: xScale
                },
                Translate { y: -Tokens.spacing2 * (1 - motion.value) }
            ]
            // Rev 02 draws the calendar dropdown with the same shadow as
            // every other floating widget (frame 2e) rather than sitting flat.
            elevation: 2
            radius: Tokens.radiusLg

            focus: true
            Keys.onEscapePressed: root.open = false

            Flickable {
                id: calendarViewport
                anchors.fill: parent
                anchors.margins: Tokens.spacing3
                contentWidth: width
                contentHeight: column.implicitHeight
                flickableDirection: Flickable.VerticalFlick
                boundsBehavior: Flickable.StopAtBounds
                clip: true

                ColumnLayout {
                    id: column
                    width: calendarViewport.width
                    spacing: Tokens.spacing2

                    // Header: month label plus the two pagers. The label is itself
                    // the "jump to today" control — the discoverable place to undo a
                    // page is the thing that says which month you paged to.
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Tokens.spacing2

                        Text {
                            renderType: Text.CurveRendering
                            Layout.fillWidth: true
                            text: root.monthLabel
                            font.family: Tokens.fontTitle
                            font.pixelSize: Tokens.textLg
                            font.weight: Tokens.weightSemibold
                            color: Tokens.text

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.resetToToday()
                            }
                        }

                        CalendarPager {
                            glyph: "\u{f0141}" // chevron-left
                            onClicked: root.step(-1)
                        }
                        CalendarPager {
                            glyph: "\u{f0142}" // chevron-right
                            onClicked: root.step(1)
                        }
                    }

                    // Upcoming events — see calendar-events.sh above. Absent
                    // entirely (not an empty placeholder row) when no ICS source
                    // was found, so the fallback is pixel-identical to the
                    // calendar this panel had before events existed.
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.bottomMargin: Tokens.spacing1
                        spacing: Tokens.spacingHair
                        visible: root.upcomingEvents.length > 0

                        Text {
                            renderType: Text.CurveRendering
                            Layout.fillWidth: true
                            text: "Próximos eventos"
                            font.family: Tokens.fontUi
                            font.pixelSize: Tokens.text2xs
                            font.weight: Tokens.weightSemibold
                            color: Tokens.dim
                        }

                        Repeater {
                            model: root.upcomingEvents

                            RowLayout {
                                required property var modelData
                                Layout.fillWidth: true
                                spacing: Tokens.spacing2

                                Text {
                                    renderType: Text.CurveRendering
                                    text: root.eventTimeLabel(parent.modelData.raw)
                                    font.family: Tokens.fontUi
                                    font.pixelSize: Tokens.text2xs
                                    font.weight: Tokens.weightMedium
                                    color: Accent.accent
                                }

                                Text {
                                    renderType: Text.CurveRendering
                                    Layout.fillWidth: true
                                    text: parent.modelData.summary
                                    font.family: Tokens.fontUi
                                    font.pixelSize: Tokens.textXs
                                    color: Tokens.text
                                    elide: Text.ElideRight
                                }
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.topMargin: Tokens.spacing1
                            implicitHeight: 1
                            color: Qt.rgba(1, 1, 1, Tokens.elev0Border)
                        }
                    }

                    // Weekday header row. Same seven-column metrics as the grid so
                    // the labels sit over their columns rather than being centred on
                    // their own row and drifting off the days below.
                    GridLayout {
                        Layout.fillWidth: true
                        columns: 7
                        columnSpacing: 0
                        rowSpacing: 0

                        Repeater {
                            model: root.weekdayLabels
                            Text {
                                required property var modelData
                                Layout.fillWidth: true
                                Layout.preferredHeight: Tokens.spacing6
                                renderType: Text.CurveRendering
                                text: modelData
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                                font.family: Tokens.fontUi
                                font.pixelSize: Tokens.text2xs
                                font.weight: Tokens.weightSemibold
                                color: Tokens.dim
                            }
                        }
                    }

                    GridLayout {
                        Layout.fillWidth: true
                        columns: 7
                        columnSpacing: 0
                        rowSpacing: Tokens.spacing1

                        Repeater {
                            model: root.cells

                            Item {
                                required property var modelData
                                readonly property bool isDay: modelData > 0
                                readonly property bool isToday: isDay && root._viewIsThisMonth && modelData === root._todayDate

                                Layout.fillWidth: true
                                Layout.preferredHeight: Tokens.spacing6

                                // Today gets the same soft accent disc the panel uses
                                // for a selected chip. Sized to the row so the pill is
                                // a circle rather than a stretched oval.
                                Rectangle {
                                    anchors.centerIn: parent
                                    width: Math.min(parent.width, parent.height)
                                    height: width
                                    radius: width / 2
                                    visible: parent.isToday
                                    color: Accent.accentSoft
                                    border.width: 1
                                    border.color: Accent.accent
                                }

                                Text {
                                    anchors.centerIn: parent
                                    renderType: Text.CurveRendering
                                    visible: parent.isDay
                                    text: parent.isDay ? String(parent.modelData) : ""
                                    font.family: Tokens.fontUi
                                    font.pixelSize: Tokens.textSm
                                    font.weight: parent.isToday ? Tokens.weightSemibold : Tokens.weightMedium
                                    color: parent.isToday ? Accent.accent : Tokens.text
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // Symmetry with the other panels: SUPER-key routing goes through a helper
    // script that hits this IPC target, so a future keybind needs no code here.
    IpcHandler {
        target: "calendar"

        function toggle(): string {
            root.open = !root.open;
            return root.open ? "open" : "closed";
        }
        function open(): string {
            root.open = true;
            return "open";
        }
        function close(): string {
            root.open = false;
            return "closed";
        }
    }
}
