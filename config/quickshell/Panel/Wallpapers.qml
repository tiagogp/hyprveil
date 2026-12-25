// The wallpaper picker.
//
// A front-end over hypr/scripts/wallpaper.sh — it owns the state, the Hyprpaper
// IPC, and the accent derivation, so this only renders `list` and calls `apply`.
// Nothing here is a second source of truth.
//
// The AGS version hand-rolled a thumbnail cache: SHA256 of path+mtime, scaled
// with GdkPixbuf into $XDG_CACHE_HOME, decoded off-frame via GLib.idle_add to
// keep the window responsive. QML's Image does all of that with three
// properties, which is most of why this file is a third the size.
import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Dialogs as Dialogs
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

    property var images: []
    property var outputs: []
    property var fallback: ({})
    property var monitorWallpapers: ({})
    property string bundled: ""
    property bool accentAuto: false
    // "" means every monitor, matching what wallpaper.sh apply expects.
    property string target: ""
    property string purpose: "desktop"
    property string fit: "cover"
    property string status: ""
    // The staged choice. Picking a tile only stages it; nothing reaches
    // Hyprpaper until Apply is pressed, so a misclick costs a second click
    // rather than a wallpaper change and an accent re-derivation.
    property string selected: ""
    readonly property string activePath: purpose === "lock"
        ? (Settings.lock.wallpaperPath || fallback.path || "")
        : (monitorWallpapers[target]?.path ?? fallback.path ?? "")
    readonly property string previewPath: selected || activePath
    readonly property var previewVeil: Veils.at(previewPath)
    readonly property string activeFit: monitorWallpapers[target]?.fit ?? fallback.fit ?? "cover"
    readonly property bool lockFollows: (Settings.data.lock?.wallpaperPath ?? "") === ""
    // Something to apply: another image, or the same one framed differently.
    readonly property bool changed: selected !== ""
        || (purpose === "desktop" && previewPath !== "" && fit !== activeFit)
    readonly property string wallpaperHelper:
        Quickshell.env("HOME") + "/.config/hypr/scripts/wallpaper.sh"

    function imageUrl(path: string): string {
        return path === "" ? "" : "file://" + path.split("/").map(encodeURIComponent).join("/");
    }

    function imageName(path: string): string {
        const veil = Veils.at(path);
        if (veil) return veil.name;
        return path === root.bundled ? "Padrão do Hyprveil" : path.split("/").pop().replace(/\.[^.]+$/, "");
    }

    Process {
        id: lister
        running: true
        command: [root.wallpaperHelper, "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const c = JSON.parse(text);
                    // Reassigning root.images always replaces the GridView's
                    // model with a new array, even when the contents are
                    // identical — the view can't tell it's the same list, so
                    // it tears down and rebuilds every delegate, and every
                    // thumbnail Image with it. That's the blank-then-pop-in
                    // flash on reopen despite the Image cache below: the
                    // pixmap is cached, but the Image *element* holding it
                    // was just destroyed and recreated. Keeping the old
                    // array when nothing changed keeps the delegates (and
                    // their decoded thumbnails) alive across reopenings.
                    root.fallback = c.fallback ?? {};
                    root.monitorWallpapers = c.monitors ?? {};
                    root.bundled = c.bundled ?? "";
                    root.accentAuto = c.accentAuto === true;
                    const newImages = Array.from(new Set([
                        root.activePath, ...(c.veils ?? []), root.bundled, root.fallback.path ?? "",
                        Settings.lock.wallpaperPath ?? "",
                        ...Object.values(root.monitorWallpapers).map(selection => selection.path),
                        ...(c.images ?? [])
                    ].filter(p => p !== "")));
                    const sameImages = newImages.length === root.images.length
                        && newImages.every((p, i) => p === root.images[i]);
                    if (!sameImages)
                        root.images = newImages;
                    root.outputs = c.outputs ?? [];
                    // A monitor can disappear between openings; fall back to
                    // "all" rather than silently applying to a dead output.
                    if (root.target !== "" && !root.outputs.includes(root.target))
                        root.target = "";
                    if (root.selected === "")
                        root.fit = root.activeFit;
                    root.status = "";
                } catch (e) {
                    root.images = [];
                    root.status = "Não foi possível ler a biblioteca";
                }
            }
        }
    }

    Process {
        id: importer
        property string localImage: ""
        command: [root.wallpaperHelper, "import", localImage]
        stdout: StdioCollector { id: importedImage }
        onExited: (code) => {
            if (code !== 0) {
                root.status = "Não foi possível adicionar a imagem";
                return;
            }
            try {
                root.selected = JSON.parse(importedImage.text);
                lister.running = true;
            } catch (e) {
                root.status = "Não foi possível ler a imagem importada";
            }
        }
    }

    // Detached, not a Process: applying a wallpaper re-derives the accent, which
    // rewrites Accent.qml, which is a full config reload. That reload destroys
    // this Scope, and a Process child dies with the object that owns it — so the
    // helper would be killed partway through the very work the click asked for.
    // Handing it to the session instead lets it outlive the reload it causes.
    //
    // The exit code goes with it, but there was never much in it: apply_command
    // reports a wedged Hyprpaper by warning to stderr and returning 0, so a
    // non-zero code only ever meant a bad argument or a file that vanished
    // between listing and clicking. The modal closes on Apply either way.
    function addImage() { if (!importer.running) imagePicker.open(); }

    function apply() {
        if (root.previewPath === "")
            return;
        if (root.purpose === "lock") {
            Settings.set({lock: {wallpaperPath: root.previewPath}});
            root.open = false;
            return;
        }
        Quickshell.execDetached([
            root.wallpaperHelper,
            "apply", root.previewPath, root.target, root.fit
        ]);
        root.open = false;
    }

    onOpenChanged: {
        if (open) {
            // Each opening starts with nothing staged, so Apply is never armed
            // with a choice the user made in some earlier session.
            root.selected = "";
            root.purpose = "desktop";
            root.fit = root.activeFit;
            imageGrid.currentIndex = Math.max(0, root.images.indexOf(root.activePath) + 1);
            lister.running = true;
            Qt.callLater(() => { if (root.open) imageGrid.forceActiveFocus(); });
        }
    }

    // A modal, not a panel: it spans the output, dims what is behind it, and
    // holds the keyboard. Picking a wallpaper is a committed choice with a
    // confirm step, so the surrounding desktop should read as unavailable
    // rather than as something you could keep working in.
    PanelWindow {
        screen: Displays.popupScreen
        visible: motion.shown
        anchors { top: true; bottom: true; left: true; right: true }
        // Covering the screen must not push the bar and dock out of their own
        // space — the modal is transient, the reserved layout is not.
        exclusionMode: ExclusionMode.Ignore

        color: "transparent"
        WlrLayershell.namespace: "hyprveil-wallpapers"
        WlrLayershell.layer: WlrLayer.Overlay
        // Exclusive, unlike the panels: a modal owning Escape only when it
        // happens to have been clicked is not a modal.
        WlrLayershell.keyboardFocus: root.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

        Binding {
            target: imagePicker.parentWindow
            property: "palette"
            when: imagePicker.parentWindow !== null
            value: Palette {
                window: Tokens.surface
                base: Tokens.base
                alternateBase: Tokens.surface
                button: Tokens.elevated
                light: Tokens.elevated
                midlight: Tokens.elevated
                mid: Tokens.hairline
                dark: Tokens.base
                shadow: Tokens.base
                text: Tokens.text
                windowText: Tokens.text
                buttonText: Tokens.text
                highlight: Accent.accent
                highlightedText: Accent.accentFg
            }
        }

        Dialogs.FileDialog {
            id: imagePicker
            title: "Adicionar papel de parede"
            parentWindow: card.Window.window
            options: Dialogs.FileDialog.DontUseNativeDialog
            Component.onCompleted: {
                if (typeof imagePicker.popupType !== "undefined")
                    imagePicker.popupType = Controls.Popup.Item;
            }
            currentFolder: root.imageUrl(Quickshell.env("HOME") + "/Pictures")
            nameFilters: ["Imagens (*.jpg *.jpeg *.png *.webp *.jxl *.bmp)"]
            acceptLabel: "Adicionar"
            rejectLabel: "Cancelar"
            onAccepted: {
                const selectedUrl = String(selectedFile);
                if (!selectedUrl.startsWith("file:///")) {
                    root.status = "Escolha uma imagem salva neste computador";
                    return;
                }
                importer.localImage = decodeURIComponent(selectedUrl.slice(7));
                root.status = "Adicionando imagem…";
                importer.running = true;
            }
        }

        mask: root.open ? null : closing
        Region { id: closing }

        Reveal {
            id: motion
            anchors.fill: parent
            open: root.open
            dim: 0.3
            card: card
            onDismissed: root.open = false
        }

        ModalCard {
            id: card
            progress: motion.value
            focus: true
            Keys.onEscapePressed: root.open = false
            readonly property bool compactHeight: parent.height < 620
            readonly property bool narrow: width < 720
            width: Math.max(0, Math.min(1000, parent.width - Tokens.spacing4 * 2))
            height: Math.max(0, Math.min(column.implicitHeight + Tokens.spacing5 * 2,
                                         parent.height - Tokens.spacing4 * 2))

            ColumnLayout {
                id: column
                anchors.fill: parent
                anchors.margins: Tokens.spacing5
                spacing: Tokens.spacing5

                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        renderType: Text.CurveRendering
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: "Papéis de parede"
                        font.family: Tokens.fontTitle
                        font.pixelSize: Tokens.text2xl
                        font.weight: Tokens.weightMedium
                        font.letterSpacing: -0.8
                        color: Tokens.text
                    }
                    Button {
                        quiet: true
                        glyph: "\u{f0156}"
                        accessibleName: "Fechar papéis de parede"
                        onClicked: root.open = false
                    }
                }

                // The result first: a small copy of the screen, then what to
                // change about it.
                RowLayout {
                    Layout.fillWidth: true
                    spacing: Tokens.spacing6

                    Clip {
                        id: preview
                        readonly property real ratio: (Displays.popupScreen?.height ?? 9) / (Displays.popupScreen?.width ?? 16)
                        visible: !card.compactHeight && !card.narrow
                        Layout.preferredWidth: 400
                        Layout.preferredHeight: Math.round(400 * Math.min(0.7, ratio))
                        Layout.alignment: Qt.AlignTop
                        radius: Tokens.radiusMd
                        color: Tokens.base
                        border.width: 1
                        border.color: Qt.rgba(1, 1, 1, Tokens.elev1Border)
                        Accessible.role: Accessible.Graphic
                        Accessible.name: "Prévia: " + root.imageName(root.previewPath)

                        Image {
                            anchors.fill: parent
                            source: root.imageUrl(root.previewPath)
                            sourceSize.width: 800
                            asynchronous: true
                            retainWhileLoading: true
                            fillMode: root.purpose === "desktop" && root.fit === "contain"
                                ? Image.PreserveAspectFit : Image.PreserveAspectCrop
                        }
                        Loader {
                            anchors.fill: parent
                            active: root.previewVeil !== null && root.open
                            sourceComponent: Veil {
                                accent: root.previewVeil?.accent ?? "black"
                                deep: root.previewVeil?.deep ?? "black"
                                dot: 2
                                running: Veils.moving
                            }
                        }
                        // Bar and dock, so the image is judged with what covers it.
                        Rectangle {
                            visible: root.purpose === "desktop"
                            anchors { top: parent.top; left: parent.left; right: parent.right; margins: Tokens.spacing1 }
                            height: 9
                            radius: 2
                            color: Qt.alpha(Tokens.glass, Glass.alpha)
                        }
                        Rectangle {
                            visible: root.purpose === "desktop"
                            anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter; bottomMargin: Tokens.spacing1 }
                            width: 108
                            height: 14
                            radius: Tokens.radiusXs
                            color: Qt.alpha(Tokens.glass, Glass.alpha)
                            Row {
                                anchors.centerIn: parent
                                spacing: Tokens.spacing1
                                Repeater {
                                    model: 7
                                    Rectangle {
                                        required property int index
                                        width: 8; height: 8; radius: 2
                                        color: index === 1 ? Accent.accent : Qt.rgba(1, 1, 1, 0.35)
                                    }
                                }
                            }
                        }
                        Rectangle {
                            visible: root.purpose === "lock"
                            anchors.fill: parent
                            color: Qt.rgba(0, 0, 0, 0.25)
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                y: parent.height * 0.18
                                renderType: Text.CurveRendering
                                text: Qt.formatTime(new Date(), "HH:mm")
                                font.family: Tokens.fontTitle
                                font.pixelSize: 44
                                font.weight: Tokens.weightSemibold
                                color: Tokens.text
                            }
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignTop
                        spacing: Tokens.spacing3

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: Tokens.spacingHair
                            Text {
                                renderType: Text.CurveRendering
                                Layout.fillWidth: true
                                text: root.imageName(root.previewPath) || "Nenhuma imagem"
                                textFormat: Text.PlainText
                                elide: Text.ElideMiddle
                                font.family: Tokens.fontTitle
                                font.pixelSize: Tokens.textXl
                                font.weight: Tokens.weightMedium
                                font.letterSpacing: -0.4
                                color: Tokens.text
                            }
                            Text {
                                renderType: Text.CurveRendering
                                Layout.fillWidth: true
                                text: root.previewPath === root.activePath ? "Em uso agora" : "Prévia, ainda não aplicada"
                                elide: Text.ElideRight
                                font.family: Tokens.fontUi
                                font.pixelSize: Tokens.textXs
                                color: root.previewPath === root.activePath ? Tokens.muted : Accent.accentOnChrome
                            }
                        }

                        SettingCard {
                            SettingRow {
                                label: "Usar em"
                                Segmented {
                                    accessibleName: "Destino do papel de parede"
                                    options: ["Área de trabalho", "Bloqueio"]
                                    values: ["desktop", "lock"]
                                    current: root.purpose
                                    onPicked: v => root.purpose = v
                                }
                            }
                            SettingRow {
                                // With one monitor there is nothing to choose.
                                visible: root.purpose === "desktop" && root.outputs.length > 1
                                label: "Monitor"
                                Dropdown {
                                    accessibleName: "Monitor de destino"
                                    options: ["Todos"].concat(root.outputs)
                                    values: [""].concat(root.outputs)
                                    current: root.target
                                    onPicked: v => {
                                        root.target = v;
                                        root.fit = root.activeFit;
                                    }
                                }
                            }
                            SettingRow {
                                visible: root.purpose === "desktop" && root.previewVeil === null
                                label: "Enquadramento"
                                Segmented {
                                    accessibleName: "Enquadramento do papel de parede"
                                    options: ["Preencher", "Ajustar"]
                                    values: ["cover", "contain"]
                                    current: root.fit
                                    onPicked: v => root.fit = v
                                }
                            }
                            SettingRow {
                                visible: root.previewVeil !== null
                                label: "Movimento"
                                description: CalmMode.onBattery ? "Parado para poupar bateria" : "Pausa em tela cheia e na bateria"
                                Toggle {
                                    accessibleName: "Véu em movimento"
                                    checked: Veils.wanted
                                    onToggled: Settings.set({wallpaper: {live: !Veils.wanted}})
                                }
                            }
                            SettingRow {
                                visible: root.purpose === "desktop"
                                label: "Cor de destaque"
                                description: root.accentAuto ? "Muda junto com a imagem" : "Fixa. Troque em Ajustes › Aparência"
                            }
                            SettingRow {
                                visible: root.purpose === "lock"
                                label: "Seguir a área de trabalho"
                                description: root.lockFollows ? "Usa sempre a mesma imagem" : "Usando uma imagem própria"
                                Toggle {
                                    accessibleName: "Usar no bloqueio a imagem da área de trabalho"
                                    checked: root.lockFollows
                                    enabled: !root.lockFollows
                                    onToggled: Settings.set({lock: {wallpaperPath: ""}})
                                }
                            }
                        }
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: Tokens.spacing2

                    SectionLabel {
                        Layout.topMargin: 0
                        text: "Biblioteca"
                        color: Tokens.text
                        font.pixelSize: Tokens.textLg
                    }

                    GridView {
                        id: imageGrid
                        Layout.fillWidth: true
                        // The images line up with the preview; the ring hangs out.
                        Layout.leftMargin: -Tokens.spacing1
                        Layout.fillHeight: true
                        Layout.minimumHeight: 80
                        Layout.preferredHeight: Math.min(cellHeight * 2.4, Math.ceil(count / columns) * cellHeight)
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        activeFocusOnTab: true
                        readonly property int columns: Math.max(2, Math.floor(width / 176))
                        cellWidth: Math.floor(width / columns)
                        cellHeight: Math.round((cellWidth - Tokens.spacing2) * 0.6) + Tokens.spacing6 + Tokens.spacing1
                        // The first tile adds an image; "" stands for it.
                        model: [""].concat(root.images)
                        // A new list starts from its first tile; go back to the image.
                        onModelChanged: currentIndex = Math.max(0, root.images.indexOf(root.previewPath) + 1)
                        keyNavigationEnabled: false
                        Accessible.role: Accessible.List
                        Accessible.name: "Biblioteca de papéis de parede"

                        function pick(index) {
                            currentIndex = index;
                            if (index > 0) root.selected = model[index];
                        }
                        // Arrows preview, Enter applies.
                        Keys.onPressed: event => {
                            const step = ({ [Qt.Key_Left]: -1, [Qt.Key_Right]: 1,
                                            [Qt.Key_Up]: -columns, [Qt.Key_Down]: columns })[event.key];
                            if (step !== undefined) {
                                const next = currentIndex + step;
                                if (next >= 0 && next < count) pick(next);
                                positionViewAtIndex(currentIndex, GridView.Contain);
                            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                                if (currentIndex === 0) root.addImage();
                                else if (root.changed) root.apply();
                            } else return;
                            event.accepted = true;
                        }

                        Controls.ScrollBar.vertical: Controls.ScrollBar {
                            id: bar
                            policy: imageGrid.contentHeight > imageGrid.height + 1 ? Controls.ScrollBar.AlwaysOn : Controls.ScrollBar.AlwaysOff
                            width: 6
                            padding: 1
                            background: Item {}
                            contentItem: Rectangle { radius: 2; color: Qt.alpha(Tokens.text, bar.active ? 0.55 : 0.25) }
                        }

                        delegate: Item {
                            id: tile
                            required property string modelData
                            required property int index
                            readonly property bool adds: modelData === ""
                            readonly property bool chosen: !adds && root.previewPath === modelData
                            readonly property bool applied: !adds && root.activePath === modelData
                            readonly property bool focused: imageGrid.activeFocus && imageGrid.currentIndex === index
                            width: imageGrid.cellWidth
                            height: imageGrid.cellHeight
                            Accessible.role: Accessible.ListItem
                            Accessible.name: adds ? "Adicionar imagem" : root.imageName(modelData)
                            Accessible.selected: chosen
                            Accessible.description: applied ? "Em uso" : ""
                            Accessible.onPressAction: adds ? root.addImage() : imageGrid.pick(index)

                            Rectangle {
                                id: ring
                                width: parent.width - Tokens.spacing2
                                height: parent.height - Tokens.spacing6 - Tokens.spacing1
                                radius: Tokens.radiusMd
                                antialiasing: true
                                color: "transparent"
                                border.width: tile.chosen || tile.focused ? 2 : 0
                                border.color: tile.chosen ? Accent.accent : Tokens.text

                                Clip {
                                    id: thumb
                                    // Room for the ring, so choosing never moves the image.
                                    readonly property int gap: Tokens.spacing1
                                    anchors.fill: parent
                                    anchors.margins: gap
                                    radius: Tokens.inner(ring.radius, gap)
                                    color: tile.adds && tileMouse.containsMouse ? Tokens.controlHover : Tokens.control

                                    Image {
                                        anchors.fill: parent
                                        visible: !tile.adds
                                        source: root.imageUrl(tile.modelData)
                                        // Decoded at thumbnail size, off the render
                                        // thread, and kept across reopenings.
                                        sourceSize.width: 400
                                        asynchronous: true
                                        cache: true
                                        fillMode: Image.PreserveAspectCrop
                                        scale: tileMouse.containsMouse ? 1.04 : 1
                                        Behavior on scale {
                                            NumberAnimation { duration: Motion.duration(Tokens.dur2); easing.type: Easing.OutCubic }
                                        }
                                    }
                                    Glyph {
                                        visible: tile.adds
                                        anchors.centerIn: parent
                                        text: "\u{f0415}"
                                        size: Tokens.iconLg
                                        color: Tokens.muted
                                    }
                                    Rectangle {
                                        visible: tile.applied
                                        anchors { right: parent.right; bottom: parent.bottom; margins: Tokens.spacing1h }
                                        width: 20
                                        height: 20
                                        radius: Tokens.radiusPill
                                        color: Accent.accent
                                        Glyph {
                                            anchors.centerIn: parent
                                            text: "\u{f012c}"
                                            size: 13
                                            color: Accent.accentFg
                                        }
                                    }
                                }
                            }
                            Text {
                                anchors { top: ring.bottom; left: ring.left; right: ring.right; margins: Tokens.spacing1 }
                                renderType: Text.CurveRendering
                                horizontalAlignment: Text.AlignHCenter
                                text: tile.adds ? "Adicionar…" : root.imageName(tile.modelData)
                                textFormat: Text.PlainText
                                elide: Text.ElideMiddle
                                font.family: Tokens.fontUi
                                font.pixelSize: Tokens.textXs
                                font.weight: tile.chosen ? Tokens.weightSemibold : Tokens.weightMedium
                                color: tile.chosen ? Tokens.text : Tokens.muted
                            }
                            MouseArea {
                                id: tileMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    imageGrid.forceActiveFocus();
                                    if (tile.adds) root.addImage();
                                    else imageGrid.pick(tile.index);
                                }
                                // For people who already know which one they want.
                                onDoubleClicked: if (!tile.adds) root.apply()
                            }
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Tokens.spacing2
                    Text {
                        renderType: Text.CurveRendering
                        Layout.fillWidth: true
                        text: root.status
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        font.family: Tokens.fontUi
                        font.pixelSize: Tokens.textXs
                        color: Tokens.muted
                    }
                    Button {
                        text: "Cancelar"
                        onClicked: root.open = false
                    }
                    Button {
                        text: "Aplicar"
                        primary: true
                        enabled: root.changed
                        onClicked: root.apply()
                    }
                }
            }
        }
    }

    // wallpaper.sh pick calls this when the shell is running, and falls back to
    // its own Rofi flow when it is not — the same shape the AGS picker used.
    IpcHandler {
        target: "wallpapers"

        function toggle(): string {
            root.open = !root.open;
            return root.open ? "open" : "closed";
        }
        function open(): string { root.open = true; return "open"; }
        function close(): string { root.open = false; return "closed"; }
    }
}
