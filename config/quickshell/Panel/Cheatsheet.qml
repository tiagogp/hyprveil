// The keybind cheatsheet.
//
// A reader over Services/Keybinds, which parses keybindings.conf. Nothing here
// knows any bind — the modal renders whatever the file says, so the one way to
// change this screen is to change the config it documents.
//
// Laid out like the Settings window: sections on the left, one card each on the
// right, and a search that looks through all of them.
import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import ".."
import "../Services"

Scope {
    id: root

    property bool open: false
    property string query: ""

    // "" shows every section.
    property string section: ""

    readonly property var icons: ({
        "Aplicativos": "\u{f003b}", "Busca": "\u{f0349}", "Utilidades": "\u{f1064}",
        "Zoom da tela": "\u{f034b}", "Mídia": "\u{f075a}", "Janelas": "\u{f05af}",
        "Áreas de trabalho": "\u{f0570}", "Sessão": "\u{f0425}"
    })
    readonly property var entries: [{ id: "", title: "Todos", glyph: "\u{f030c}" }].concat(
        Keybinds.sections.map(s => ({ id: s.title, title: s.title, glyph: root.icons[s.title] ?? "\u{f030c}" })))

    // One card per section. A section on its own is already named by the window
    // title, so its card goes without one.
    readonly property var cards: {
        const words = Keybinds.fold(query.trim()).split(/\s+/);
        return Keybinds.sections
            .filter(s => section === "" || s.title === section)
            .map(s => ({
                title: section === "" ? s.title : "",
                binds: s.binds.filter(b => words.every(word => b.search.includes(word)))
            }))
            .filter(s => s.binds.length > 0);
    }

    onOpenChanged: {
        if (open) {
            search.text = "";
            root.section = "";
            sheet.contentY = 0;
            // keybindings.conf is edited by hand; a cheatsheet that shows the
            // scheme as it was when the shell started is worse than none.
            Keybinds.refresh();
            Qt.callLater(() => { if (root.open) search.focusInput(); });
        }
    }

    // A modal for the same reason the wallpaper and pin pickers are: it covers
    // the output, dims what is behind it, and holds the keyboard. Unlike those
    // two it commits nothing — the only exits are Escape, the scrim, and the
    // close button.
    PanelWindow {
        screen: Displays.popupScreen
        id: win
        visible: reveal.shown
        anchors { top: true; bottom: true; left: true; right: true }
        // Covering the screen must not push the bar and dock out of their own
        // space — the modal is transient, the reserved layout is not.
        exclusionMode: ExclusionMode.Ignore

        color: "transparent"
        WlrLayershell.namespace: "hyprveil-cheatsheet"
        WlrLayershell.layer: WlrLayer.Overlay
        // Exclusive: the search field is the primary control, and a modal that
        // owns Escape only once it has been clicked is not a modal.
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
        }

        ModalCard {
            id: dialog
            progress: reveal.value
            focus: true
            Keys.onEscapePressed: root.open = false
            // The Settings window's frame: same size, same sidebar.
            width: Math.max(0, Math.min(1000, parent.width - Tokens.spacing4 * 2))
            height: Math.max(0, Math.min(740, parent.height - Tokens.spacing8 * 2))
            readonly property bool narrow: width < 680

            RowLayout {
                anchors.fill: parent
                anchors.margins: Tokens.spacing4
                spacing: Tokens.spacing6

                ColumnLayout {
                    Layout.fillHeight: true
                    Layout.fillWidth: false
                    Layout.preferredWidth: dialog.narrow ? 48 : 216
                    Layout.maximumWidth: Layout.preferredWidth
                    spacing: Tokens.spacing1

                    TextBox {
                        id: search
                        visible: !dialog.narrow
                        Layout.fillWidth: true
                        Layout.bottomMargin: Tokens.spacing2
                        glyph: "\u{f0349}"
                        placeholder: "Tecla ou ação"
                        accessibleName: "Buscar atalhos do teclado"
                        onTextChanged: {
                            root.query = text;
                            // A search looks everywhere, not in the open section.
                            if (text !== "") root.section = "";
                        }
                    }
                    SideNav {
                        entries: root.entries
                        current: root.section
                        compact: dialog.narrow
                        animated: reveal.value === 1
                        onPicked: id => {
                            if (id === root.section) return;
                            const place = one => root.entries.findIndex(e => e.id === one);
                            turn.play(place(id) - place(root.section));
                            root.section = id;
                            sheet.contentY = 0;
                        }
                    }
                    Item { Layout.fillHeight: true }
                }

                Turn { id: turn }
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: Tokens.spacing4
                    layer.enabled: turn.active
                    layer.effect: Dissolve { reveal: turn.value; from: turn.origin }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Tokens.spacing2
                        Text {
                            renderType: Text.CurveRendering
                            text: root.section || "Atalhos do teclado"
                            font.family: Tokens.fontTitle
                            font.pixelSize: Tokens.text2xl
                            font.weight: Tokens.weightMedium
                            font.letterSpacing: -0.8
                            color: Tokens.text
                        }
                        Item { Layout.fillWidth: true }
                        Button {
                            text: dialog.narrow ? "" : "Editar"
                            glyph: "\u{f03eb}"
                            accessibleName: "Editar o arquivo de atalhos"
                            onClicked: {
                                Quickshell.execDetached(["xdg-open", Keybinds.path]);
                                root.open = false;
                            }
                        }
                        Button {
                            quiet: true
                            glyph: "\u{f0156}"
                            accessibleName: "Fechar atalhos do teclado"
                            onClicked: root.open = false
                        }
                    }

                    Flickable {
                        id: sheet
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        contentWidth: width
                        contentHeight: list.implicitHeight + Tokens.spacing4
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds

                        Controls.ScrollBar.vertical: Controls.ScrollBar {
                            id: bar
                            policy: sheet.contentHeight > sheet.height ? Controls.ScrollBar.AlwaysOn : Controls.ScrollBar.AlwaysOff
                            width: 6
                            padding: 1
                            background: Item {}
                            contentItem: Rectangle { radius: 2; color: Qt.alpha(Tokens.text, bar.active ? 0.55 : 0.25) }
                        }

                        ColumnLayout {
                            id: list
                            width: sheet.width - Tokens.spacing3
                            spacing: Tokens.spacing4

                            Repeater {
                                model: root.cards
                                ColumnLayout {
                                    id: block
                                    required property var modelData
                                    Layout.fillWidth: true
                                    spacing: Tokens.spacing2

                                    SectionLabel {
                                        visible: text !== ""
                                        Layout.topMargin: 0
                                        text: block.modelData.title
                                        color: Tokens.text
                                        font.pixelSize: Tokens.textLg
                                    }
                                    Rectangle {
                                        Layout.fillWidth: true
                                        implicitHeight: rows.implicitHeight + Tokens.spacing1 * 2
                                        radius: Tokens.radiusMd
                                        antialiasing: true
                                        color: Tokens.card
                                        Column {
                                            id: rows
                                            anchors { left: parent.left; right: parent.right; top: parent.top }
                                            anchors.topMargin: Tokens.spacing1
                                            anchors.leftMargin: Tokens.spacing4
                                            anchors.rightMargin: Tokens.spacing3
                                            Repeater {
                                                model: block.modelData.binds
                                                BindRow {
                                                    required property var modelData
                                                    required property int index
                                                    width: rows.width
                                                    combos: modelData.combos
                                                    action: modelData.desc
                                                    divided: index > 0
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                            EmptyState {
                                visible: root.cards.length === 0
                                Layout.fillWidth: true
                                glyph: Keybinds.failed ? "\u{f0026}" : "\u{f0349}"
                                text: Keybinds.failed ? "Não foi possível ler " + Keybinds.path
                                    : "Nenhum atalho com “" + root.query + "”. Tente uma tecla, como Shift, ou uma ação, como janela."
                            }
                        }
                    }
                }
            }
        }
    }

    IpcHandler {
        target: "cheatsheet"

        function toggle(): string {
            root.open = !root.open;
            return root.open ? "open" : "closed";
        }
        function open(): string { root.open = true; return "open"; }
        function close(): string { root.open = false; return "closed"; }
    }
}
