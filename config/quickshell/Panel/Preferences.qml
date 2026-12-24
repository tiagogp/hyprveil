// Settings — the one window for everything the desktop can configure.
//
// A sidebar of pages rather than one long list: network, Bluetooth, sound and
// displays each need room to work without handing off to another program. Pages
// reuse the quick panel's own sections where one exists, so both surfaces drive
// the same service and cannot disagree. Every write still goes through the
// script that owns the file (settings-store.sh, hypr-settings.sh, …).
//
// The page is a Loader: a page nobody is looking at scans, polls and probes
// nothing.
import QtQuick
import QtQuick.Controls.Basic as Controls
import QtQuick.Layouts
import QtQuick.Window
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import ".."
import "../Services"

Scope {
    id: root

    property bool open: false
    property string page: "wifi"
    // The sibling scopes from shell.qml that pages open or read.
    property var wallpapers: null
    property var cheatsheet: null
    property var dockPins: null
    property var session: null
    property var notifications: null

    readonly property var pages: [
        { id: "wifi", title: "Rede", glyph: "\u{f05a9}", file: "NetworkPage", words: "wifi wi-fi internet ethernet cabo senha oculta ip dns vpn" },
        { id: "bluetooth", title: "Bluetooth", glyph: "\u{f00af}", file: "BluetoothPage", words: "fone headset teclado mouse controle emparelhar parear pin" },
        { id: "audio", title: "Som", glyph: "\u{f057e}", file: "AudioPage", words: "volume audio áudio microfone saída entrada alto-falante mixer aplicativos" },
        { id: "displays", title: "Monitores", glyph: "\u{f0379}", file: "DisplaysPage", words: "tela resolução escala zoom hz taxa rotação orientação brilho posição" },
        { id: "input", title: "Teclado e mouse", glyph: "\u{f030c}", file: "InputPage", words: "layout abnt acento touchpad rolagem ponteiro velocidade aceleração atalhos" },
        { id: "appearance", title: "Aparência", glyph: "\u{f03d8}", file: "AppearancePage", words: "wallpaper papel de parede cor destaque tema animação luz noturna matugen fonte letra texto suavização antialiasing vidro desfoque blur transparência opacidade pontilhado dither" },
        { id: "desktop", title: "Barra e dock", glyph: "\u{f10a9}", file: "DesktopPage", words: "barra ilhas áreas de trabalho workspaces fixados launcher busca calculadora emoji cenas" },
        { id: "notifications", title: "Notificações", glyph: "\u{f009a}", file: "NotificationsPage", words: "não perturbe modo calmo histórico avisos" },
        { id: "power", title: "Energia", glyph: "\u{f140b}", file: "PowerPage", words: "bateria suspender bloquear tela desligar reiniciar perfil desempenho economia ociosidade" },
        { id: "about", title: "Sobre", glyph: "\u{f02fd}", file: "AboutPage", words: "sistema versão integrações diagnóstico kernel memória disco" }
    ]
    readonly property var current: pages.find(p => p.id === page) ?? pages[0]

    // Accent-insensitive, so "audio" finds "áudio".
    function fold(text) { return text.normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase(); }
    function matches(entry, query) {
        const haystack = fold(entry.title + " " + entry.words);
        return fold(query).split(/\s+/).every(word => haystack.includes(word));
    }

    function openPage(id: string): void {
        root.page = pages.some(p => p.id === id) ? id : root.page;
        root.open = true;
    }
    function step(direction) {
        const list = sidebar.shown;
        if (list.length === 0) return;
        const index = list.findIndex(p => p.id === root.page);
        root.page = list[(index + direction + list.length) % list.length].id;
    }

    // One modal at a time: the page hands over and this window leaves.
    function openWallpapers() { root.open = false; root.wallpapers.open = true; }
    function openCheatsheet() { root.open = false; root.cheatsheet.open = true; }
    function openDockPins() { root.open = false; root.dockPins.open = true; }
    function openSession() { root.open = false; root.session.open = true; }

    onOpenChanged: {
        if (!open) return;
        search.text = "";
        Qt.callLater(() => { if (root.open) card.forceActiveFocus(); });
    }

    PanelWindow {
        id: win
        screen: Displays.popupScreen
        visible: reveal.shown
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.namespace: "hyprveil-preferences"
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
            card: card
            onDismissed: root.open = false
        }

        ModalCard {
            id: card
            progress: reveal.value
            width: Math.max(0, Math.min(940, parent.width - Tokens.spacing4 * 2))
            height: Math.max(0, Math.min(700, parent.height - Tokens.spacing8 * 2))
            radius: Tokens.radiusLg
            readonly property bool narrow: width < 680

            focus: true
            Keys.onEscapePressed: root.open = false
            Keys.onPressed: event => {
                if (!(event.modifiers & Qt.ControlModifier)) return;
                if (event.key === Qt.Key_F) search.focusInput();
                else if (event.key === Qt.Key_PageDown || event.key === Qt.Key_Tab) root.step(1);
                else if (event.key === Qt.Key_PageUp || event.key === Qt.Key_Backtab) root.step(-1);
                else return;
                event.accepted = true;
            }

            RowLayout {
                anchors.fill: parent
                anchors.margins: Tokens.spacing3
                spacing: Tokens.spacing4

                ColumnLayout {
                    id: sidebar
                    readonly property var shown: root.pages.filter(p => root.matches(p, search.text.trim()))
                    // Typing jumps to the first page that still matches.
                    onShownChanged: if (search.text.trim() !== "" && shown.length > 0
                        && !shown.some(p => p.id === root.page)) root.page = shown[0].id
                    Layout.fillHeight: true
                    Layout.fillWidth: false
                    Layout.preferredWidth: card.narrow ? 48 : 216
                    Layout.maximumWidth: Layout.preferredWidth
                    spacing: Tokens.spacing1

                    TextBox {
                        id: search
                        visible: !card.narrow
                        Layout.fillWidth: true
                        Layout.bottomMargin: Tokens.spacing2
                        glyph: "\u{f0349}"
                        placeholder: "Buscar ajuste"
                        accessibleName: "Buscar nas configurações"
                    }
                    SideNav {
                        entries: sidebar.shown
                        current: root.current.id
                        compact: card.narrow
                        animated: reveal.value === 1
                        onPicked: id => root.page = id
                    }
                    Text {
                        renderType: Text.CurveRendering
                        Layout.fillWidth: true
                        Layout.margins: Tokens.spacing2
                        visible: sidebar.shown.length === 0
                        text: "Nenhum ajuste com esse nome."
                        wrapMode: Text.WordWrap
                        font.family: Tokens.fontUi
                        font.pixelSize: Tokens.textXs
                        color: Tokens.muted
                    }
                    Item { Layout.fillHeight: true }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: Tokens.spacing3

                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            objectName: "settingsTitle"
                            Layout.fillWidth: true
                            renderType: Text.CurveRendering
                            text: root.current.title
                            elide: Text.ElideRight
                            font.family: Tokens.fontTitle
                            font.pixelSize: Tokens.textXl
                            font.weight: Tokens.weightSemibold
                            color: Tokens.text
                        }
                        Button {
                            quiet: true
                            glyph: "\u{f0156}"
                            accessibleName: "Fechar configurações"
                            onClicked: root.open = false
                        }
                    }

                    Flickable {
                        id: scroll
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        contentWidth: width
                        contentHeight: body.height + Tokens.spacing4
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds

                        Controls.ScrollBar.vertical: Controls.ScrollBar {
                            id: bar
                            policy: scroll.contentHeight > scroll.height ? Controls.ScrollBar.AlwaysOn : Controls.ScrollBar.AlwaysOff
                            width: 6
                            padding: 1
                            background: Item {}
                            contentItem: Rectangle { radius: 2; color: Qt.alpha(Tokens.text, bar.active ? 0.55 : 0.25) }
                        }

                        Connections {
                            target: card.Window.window
                            function onActiveFocusItemChanged() {
                                if (!root.open) return;
                                const item = target?.activeFocusItem;
                                for (let ancestor = item; ancestor; ancestor = ancestor.parent) {
                                    if (ancestor !== body) continue;
                                    const y = item.mapToItem(body, 0, 0).y;
                                    const bottom = y + item.height;
                                    const offset = y < scroll.contentY ? y
                                        : bottom > scroll.contentY + scroll.height ? bottom - scroll.height : scroll.contentY;
                                    scroll.contentY = Math.max(0, Math.min(offset, scroll.contentHeight - scroll.height));
                                    break;
                                }
                            }
                        }

                        Loader {
                            id: body
                            width: scroll.width - Tokens.spacing3
                            // Kept through the exit, so the window fades with its page.
                            active: reveal.shown
                            // `shell` is set before the page completes, so its first
                            // bindings already see the shell scopes.
                            readonly property string file: root.current.file
                            function load() {
                                scroll.contentY = 0;
                                const index = root.pages.indexOf(root.current);
                                direction = index < lastIndex ? -1 : 1;
                                lastIndex = index;
                                if (active) setSource("Pages/" + file + ".qml", { shell: root });
                            }
                            onFileChanged: load()
                            onActiveChanged: load()
                            onLoaded: if (reveal.value > 0) fade.restart()
                            // The page comes from the side its sidebar entry is on.
                            property int lastIndex: 0
                            property int direction: 1
                            transform: Translate { id: shift }
                            ParallelAnimation {
                                id: fade
                                NumberAnimation {
                                    target: body; property: "opacity"
                                    from: 0; to: 1
                                    duration: Motion.duration(Tokens.dur2h)
                                }
                                NumberAnimation {
                                    target: shift; property: "y"
                                    from: body.direction * Tokens.spacing2; to: 0
                                    duration: Motion.duration(Tokens.dur3)
                                    easing.type: Easing.BezierSpline
                                    easing.bezierCurve: Tokens.easeOut
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    IpcHandler {
        target: "preferences"

        function toggle(): string {
            root.open = !root.open;
            return root.open ? "open" : "closed";
        }
        function open(): string { root.open = true; return "open"; }
        // `qs ipc call preferences page bluetooth`
        function page(id: string): string { root.openPage(id); return root.page; }
        function close(): string { root.open = false; return "closed"; }
    }
}
