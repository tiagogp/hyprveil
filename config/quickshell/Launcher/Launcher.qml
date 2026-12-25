// The native launcher — apps, open windows, and five system actions in one
// index, keyboard-first.
//
// Rofi drew a themed window but shared no state, animation, or keyboard
// convention with the rest of the shell — see the roadmap's "launcher nativo"
// gap. This MVP intentionally does not grow into a plugin host: arquivos,
// cálculo, and providers stay off by default (Providers.qml, launched from
// Quick Settings > Preferences, is where those live when enabled). Rofi
// remains bound as a fallback (`$mod SHIFT, Space`) in keybindings.conf.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Widgets
import ".."
import "../Services"

Scope {
    id: root

    property bool open: false
    property string query: ""
    property int selected: 0
    // Where the pointer was last seen, in window coordinates.
    property var pointer: null
    property bool fileMode: false
    // The Settings window, from shell.qml.
    property var preferences: null
    readonly property int resultHeight: 48

    // Keep every keyboard-selectable row visible, including on short outputs.
    readonly property int visibleResultLimit: Math.max(1, Math.min(8,
        Math.floor((win.height - Tokens.spacing4 * 4
            - searchFrame.implicitHeight - Tokens.spacing3 * 2)
            / (resultHeight + Tokens.spacingHair))))
    readonly property var visibleResults: results.slice(0, visibleResultLimit)

    // Files/calculator/emoji — off by default except calculator; see
    // Providers.qml and Panel/Preferences.qml's "Launcher providers" section.
    Providers { id: providers }
    onQueryChanged: providers.search(root.query, root.fileMode)
    onFileModeChanged: providers.search(root.query, root.fileMode)

    readonly property var openHome: {
        return { kind: "action", id: "file-home", label: "Abrir pasta pessoal",
            glyph: "\u{f024b}", run: () => Quickshell.execDetached(["xdg-open", Quickshell.env("HOME")]) };
    }

    function openFiles(): void {
        root.fileMode = true;
        root.open = true;
        search.text = "";
        root.selected = 0;
    }

    readonly property var systemActions: [
        { kind: "action", id: "lock", sub: "Sistema", label: "Bloquear", searchTerms: "lock", glyph: "\u{f033e}",
          run: () => Quickshell.execDetached([Quickshell.env("HOME") + "/.config/hypr/scripts/lock.sh"]) },
        { kind: "action", id: "suspend", sub: "Sistema", label: "Suspender", searchTerms: "suspend", glyph: "\u{f04b2}",
          run: () => Quickshell.execDetached([Quickshell.env("HOME") + "/.config/hypr/scripts/suspend.sh"]) },
        { kind: "action", id: "reboot", sub: "Sistema", label: "Reiniciar", searchTerms: "restart reboot", glyph: "\u{f0453}",
          run: () => Quickshell.execDetached(["systemctl", "reboot"]) },
        { kind: "action", id: "shutdown", sub: "Sistema", label: "Desligar", searchTerms: "shut down shutdown", glyph: "\u{f0425}",
          run: () => Quickshell.execDetached(["systemctl", "poweroff"]) },
        { kind: "action", id: "logout", sub: "Sistema", label: "Sair da sessão", searchTerms: "end session log out logout", glyph: "\u{f0343}",
          run: () => Hyprland.dispatch("exit") }
    ]

    // Apps: every entry Quickshell knows about, minus anything that declares
    // itself hidden from menus. Sorted once here rather than per keystroke —
    // the filter below only narrows the list, it never reorders it.
    readonly property var appEntries: {
        const out = [];
        for (const e of (DesktopEntries.applications?.values ?? [])) {
            // GNOME's Settings only runs inside GNOME; settingsEntries replaces it.
            if (e.noDisplay || e.id.replace(/\.desktop$/, "") === "org.gnome.Settings") continue;
            out.push({ kind: "app", id: e.id, label: e.name,
                icon: Icons.resolve(e.icon, e.id, e.id, true), entry: e });
        }
        out.sort((a, b) => a.label.localeCompare(b.label));
        return out;
    }

    // Our Settings, and each of its pages once something is typed.
    readonly property var settingsEntries: [{ kind: "action", id: "settings", label: "Ajustes", sub: "Sistema",
            searchTerms: "configurações configuracoes settings preferências preferencias", glyph: "\u{f0493}",
            run: () => root.preferences.open = true }]
        .concat((root.preferences?.pages ?? []).map(p => ({ kind: "action", id: "settings-" + p.id,
            label: p.title, sub: "Ajustes", searchTerms: p.words, glyph: p.glyph, page: p,
            run: () => root.preferences.openPage(p.id) })))

    // Windows: one row per open toplevel, so a launcher search doubles as an
    // alt-tab. Distinct from the dock's per-CLASS grouping — every window is
    // addressable here, not just the first of its class.
    readonly property var windowEntries: {
        const out = [];
        for (const t of Hyprland.toplevels.values) {
            const cls = t.lastIpcObject?.class ?? "";
            const title = t.title !== "" ? t.title : cls;
            if (title === "") continue;
            out.push({ kind: "window", id: t.address, label: title,
                sub: cls, icon: Compositor.iconSourceForWindow(t), toplevel: t });
        }
        return out;
    }

    function _matches(label, sub, q) {
        if (q === "") return true;
        return label.toLowerCase().includes(q) || (sub ?? "").toLowerCase().includes(q);
    }

    readonly property var results: {
        const q = root.query.trim().toLowerCase();
        if (root.fileMode)
            return q === "" ? [root.openHome] : providers.fileResults;
        // A name that starts with the query beats one that only contains it.
        const found = root.appEntries.filter(e => root._matches(e.label, "", q));
        const starts = e => e.label.toLowerCase().startsWith(q);
        const apps = found.filter(starts).concat(found.filter(e => !starts(e)));
        const wins = root.windowEntries.filter(e => root._matches(e.label, e.sub, q));
        const actions = root.systemActions.filter(e => root._matches(e.label, e.searchTerms, q));
        const settings = root.settingsEntries.filter(e => e.page
            ? q.length > 2 && root.preferences.matches(e.page, q) : root._matches(e.label, e.searchTerms, q));
        // A page found only by its keywords goes after the apps: "calc" is the
        // Calculator, not the page that can turn the launcher's calculator off.
        const named = e => !e.page || root.preferences.matches({ title: e.label, words: "" }, q);
        const byName = settings.filter(named);
        const byKeyword = settings.filter(e => !named(e));
        // A calculator hit answers the exact query, so it leads. Windows
        // before apps: a launcher search is most often "switch to the thing
        // I already have open", and system actions are rare enough to sit
        // last without costing a keystroke in the common case. Provider
        // files/emoji sit just before actions — opt-in and specific, but not
        // as immediately actionable as a window switch or an app launch.
        const calc = root.query.trim() !== "" ? providers.calculatorResult(root.query) : null;
        const emoji = root.query.trim() !== "" ? providers.emojiResults(root.query) : [];
        const files = providers.fileResults;
        const leading = calc ? [calc] : [];
        return leading.concat(wins).concat(byName).concat(apps).concat(byKeyword).concat(files).concat(emoji).concat(actions);
    }

    function activate(index) {
        const item = root.results[index];
        if (!item) return;
        if (item.kind === "app") item.entry.execute();
        else if (item.kind === "window") Compositor.dispatchTo("focuswindow", item.toplevel);
        else if (item.kind === "action") item.run();
        root.open = false;
    }

    onOpenChanged: {
        if (open) {
            root.query = "";
            root.selected = 0;
            Hyprland.refreshToplevels();
            Qt.callLater(() => { if (root.open) search.forceActiveFocus(); });
        }
    }

    onVisibleResultsChanged: if (root.selected >= root.visibleResults.length)
        root.selected = Math.max(0, root.visibleResults.length - 1);

    PanelWindow {
        screen: Displays.popupScreen
        id: win
        visible: reveal.shown
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.namespace: "hyprveil-launcher"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: root.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        // A window on its way out must not swallow the next click.
        mask: root.open ? null : closing
        Region { id: closing }

        Reveal {
            id: reveal
            anchors.fill: parent
            open: root.open
            dim: 0.3
            card: dialog
            onDismissed: root.open = false
            // Only once it is off screen, or the list would refill as it fades.
            onShownChanged: if (!shown) { root.query = ""; root.fileMode = false; }
        }

        ModalCard {
            id: dialog
            progress: reveal.value

            implicitWidth: Math.max(0, Math.min(640, parent.width - Tokens.spacing4 * 2))
            implicitHeight: column.implicitHeight + Tokens.spacing4 * 2
            clip: true

            // Hung from a fixed line, so the field stays put under the eye
            // while the list below it grows and shrinks.
            anchors.centerIn: undefined
            anchors.horizontalCenter: parent.horizontalCenter
            y: Math.max(Tokens.spacing4, Math.min(parent.height * 0.18, parent.height - 560))
            Behavior on implicitHeight {
                enabled: reveal.value === 1
                NumberAnimation {
                    duration: Motion.duration(Tokens.dur2h)
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Tokens.easeOut
                }
            }

            ColumnLayout {
                id: column
                anchors { left: parent.left; right: parent.right; top: parent.top }
                anchors.margins: Tokens.spacing4
                spacing: Tokens.spacing3

                Rectangle {
                    id: searchFrame
                    Layout.fillWidth: true
                    implicitHeight: 60
                    color: "transparent"

                    // The field is the title of this window, so it is set like one
                    // and only underlined.
                    Rectangle {
                        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                        height: 1
                        color: Qt.alpha(Tokens.text, 0.13)
                        Rectangle {
                            width: parent.width * (search.activeFocus ? reveal.cascade.at(3) : 0)
                            height: 1
                            color: Accent.accent
                        }
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: Tokens.spacing3
                        anchors.rightMargin: Tokens.spacing3
                        spacing: Tokens.spacing3

                        Glyph { text: "\u{f0349}"; size: Tokens.iconLg; color: Tokens.muted }

                        TextInput {
                            id: search
                            renderType: Text.CurveRendering
                            Layout.fillWidth: true
                            focus: true
                            Accessible.role: Accessible.EditableText
                            Accessible.name: root.fileMode ? "Buscar arquivos" : "Buscar aplicativos, janelas e ações"
                            color: Tokens.text
                            font.family: Tokens.fontTitle
                            font.pixelSize: Tokens.text2xl
                            font.letterSpacing: -0.6
                            selectionColor: Accent.accentSoft
                            selectedTextColor: Tokens.text
                            clip: true
                            onTextChanged: { root.query = text; root.selected = 0; }

                            Keys.onEscapePressed: root.open = false
                            Keys.onReturnPressed: root.activate(root.selected)
                            Keys.onDownPressed: root.selected =
                                Math.max(0, Math.min(root.visibleResults.length - 1, root.selected + 1))
                            Keys.onUpPressed: root.selected = Math.max(0, root.selected - 1)
                            Keys.onPressed: event => {
                                if (event.key === Qt.Key_PageDown)
                                    root.selected = Math.max(0, root.visibleResults.length - 1);
                                else if (event.key === Qt.Key_PageUp) root.selected = 0;
                                else return;
                                event.accepted = true;
                            }

                            Connections {
                                target: root
                                function onOpenChanged() { if (root.open) search.text = ""; }
                            }

                            Text {
                                renderType: Text.CurveRendering
                                anchors.fill: parent
                                visible: search.text === ""
                                text: root.fileMode ? "Buscar na pasta pessoal" : "Buscar no sistema"
                                elide: Text.ElideRight
                                font: search.font
                                color: Tokens.dim
                                verticalAlignment: Text.AlignVCenter
                            }
                        }
                    }
                }

                Text {
                    renderType: Text.CurveRendering
                    Layout.fillWidth: true
                    visible: root.results.length === 0
                    text: root.fileMode
                        ? (providers.filesPending ? "Buscando…" : "Nenhum arquivo encontrado") : "Nenhum resultado"
                    font.family: Tokens.fontUi
                    font.pixelSize: Tokens.textXs
                    color: Tokens.muted
                }

                Item {
                    id: list
                    Layout.fillWidth: true
                    implicitHeight: rows.implicitHeight
                    visible: root.results.length > 0

                    // One highlight that travels, instead of each row lighting up.
                    Rectangle {
                        width: parent.width
                        height: root.resultHeight
                        radius: Tokens.radiusSm
                        antialiasing: true
                        color: Accent.accentSoft
                        y: root.selected * (root.resultHeight + Tokens.spacingHair)
                        Behavior on y {
                            enabled: reveal.value === 1
                            NumberAnimation {
                                duration: Motion.duration(Tokens.dur3)
                                easing.type: Easing.BezierSpline
                                easing.bezierCurve: Tokens.easeOut
                            }
                        }
                    }

                    ColumnLayout {
                        id: rows
                        width: parent.width
                        spacing: Tokens.spacingHair

                        Repeater {
                            // Capped so the launcher never grows to hundreds of
                            // rows on an unfiltered query. On short outputs the cap
                            // also keeps selection inside the available screen.
                            model: root.visibleResults

                            Rectangle {
                                required property var modelData
                                required property int index
                                Layout.fillWidth: true
                                implicitHeight: root.resultHeight
                                radius: Tokens.radiusSm
                                antialiasing: true
                                color: "transparent"
                                opacity: reveal.cascade.at(index)
                                transform: Translate { y: reveal.cascade.offset(index) }

                                Accessible.role: Accessible.ListItem
                                Accessible.name: modelData.label
                                Accessible.description: modelData.sub ?? ""
                                Accessible.selected: root.selected === index
                                Accessible.onPressAction: root.activate(index)

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: Tokens.spacing3
                                    anchors.rightMargin: Tokens.spacing4
                                    spacing: Tokens.spacing4

                                    IconImage {
                                        visible: modelData.kind !== "action" && modelData.icon
                                        source: modelData.icon ?? ""
                                        implicitSize: Tokens.iconLg
                                    }
                                    Glyph {
                                        visible: modelData.kind === "action"
                                        text: modelData.glyph ?? ""
                                        size: Tokens.iconLg
                                        color: Tokens.muted
                                    }

                                    Text {
                                        renderType: Text.CurveRendering
                                        Layout.fillWidth: true
                                        textFormat: Text.PlainText
                                        text: modelData.label
                                        font.family: Tokens.fontUi
                                        font.pixelSize: Tokens.textMd
                                        font.weight: root.selected === index
                                            ? Tokens.weightSemibold : Tokens.weightMedium
                                        color: Tokens.text
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        renderType: Text.CurveRendering
                                        visible: text !== ""
                                        Layout.maximumWidth: list.width * 0.47
                                        textFormat: Text.PlainText
                                        text: modelData.kind === "window"
                                            ? [modelData.sub.split(".").pop(), "Janela"].filter(s => s !== "").join(" · ") : modelData.sub ?? ""
                                        font.family: Tokens.fontUi
                                        font.pixelSize: Tokens.textXs
                                        color: Tokens.muted
                                        elide: Text.ElideRight
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    // Not onEntered: a list that appears under a resting
                                    // pointer must not steal the keyboard's selection.
                                    onPositionChanged: event => {
                                        // Rows also move under a pointer that is resting.
                                        const now = mapToItem(null, event.x, event.y), before = root.pointer;
                                        root.pointer = now;
                                        if (before && Math.hypot(now.x - before.x, now.y - before.y) > 1) root.selected = index;
                                    }
                                    onClicked: root.activate(index)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    IpcHandler {
        target: "launcher"

        function toggle(): string {
            root.open = !root.open;
            return root.open ? "open" : "closed";
        }
        function open(): string { root.open = true; return "open"; }
        function files(): string { root.openFiles(); return "open"; }
        function close(): string { root.open = false; return "closed"; }
    }
}
