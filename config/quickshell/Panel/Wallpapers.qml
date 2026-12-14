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
    property real reveal: open ? 1 : 0

    Behavior on reveal {
        NumberAnimation {
            duration: Motion.duration(root.open ? Tokens.dur3 : Tokens.dur2h)
            easing.type: Easing.BezierSpline
            easing.bezierCurve: root.open ? Tokens.easePanelEnter : Tokens.easePanelExit
        }
    }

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
    readonly property string wallpaperHelper:
        Quickshell.env("HOME") + "/.config/hypr/scripts/wallpaper.sh"

    function imageUrl(path: string): string {
        return path === "" ? "" : "file://" + path.split("/").map(encodeURIComponent).join("/");
    }

    function imageName(path: string): string {
        return path === root.bundled ? "Padrão do Hyprveil" : path.split("/").pop();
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
                        root.activePath, root.bundled, root.fallback.path ?? "",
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
                        root.fit = root.monitorWallpapers[root.target]?.fit ?? root.fallback.fit ?? "cover";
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
    function apply() {
        if (root.selected === "")
            return;
        if (root.purpose === "lock") {
            Settings.set({lock: {wallpaperPath: root.selected}});
            root.open = false;
            return;
        }
        Quickshell.execDetached([
            root.wallpaperHelper,
            "apply", root.selected, root.target, root.fit
        ]);
        root.open = false;
    }

    onOpenChanged: {
        if (open) {
            // Each opening starts with nothing staged, so Apply is never armed
            // with a choice the user made in some earlier session.
            root.selected = "";
            lister.running = true;
            Qt.callLater(() => { if (root.open) card.forceActiveFocus(); });
        }
    }

    // A modal, not a panel: it spans the output, dims what is behind it, and
    // holds the keyboard. Picking a wallpaper is a committed choice with a
    // confirm step, so the surrounding desktop should read as unavailable
    // rather than as something you could keep working in.
    PanelWindow {
        screen: Displays.popupScreen
        visible: root.open || root.reveal > 0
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

        Rectangle {
            id: scrim
            anchors.fill: parent
            color: Qt.rgba(0, 0, 0, 0.5)

            opacity: root.reveal

            // Click-outside-to-dismiss. Sits under the dialog, so the dialog's
            // own MouseArea below swallows clicks that land on it.
            MouseArea {
                anchors.fill: parent
                onClicked: root.open = false
            }
        }

        Surface {
            id: card
            Keys.onEscapePressed: root.open = false
            readonly property bool compactHeight: parent.height < 520
            readonly property int innerMargin: compactHeight ? Tokens.spacing2h : Tokens.spacing4
            anchors.centerIn: parent
            elevation: 3
            radius: Tokens.radiusLg

            // Integral translation keeps the thumbnail and text at their original scale.
            opacity: root.reveal
            transform: Translate { y: Math.round(12 * (1 - root.reveal)) }

            implicitWidth: Math.max(0, Math.min(root.images.length <= 1 ? 690 : 850,
                parent.width - Tokens.spacing4 * 2))
            implicitHeight: Math.max(0, Math.min(column.implicitHeight + innerMargin * 2,
                                                 parent.height - Tokens.spacing3 * 2))

            // Stops a click inside the dialog from reaching the scrim and
            // dismissing the thing the user is aiming at.
            MouseArea { anchors.fill: parent }

            ColumnLayout {
                id: column
                anchors.fill: parent
                anchors.margins: card.innerMargin
                spacing: card.compactHeight ? Tokens.spacing2 : Tokens.spacing3

                RowLayout {
                    Layout.fillWidth: true

                    Text {
                        renderType: Text.NativeRendering
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: "Papéis de parede"
                        font.family: Tokens.fontUi
                        font.pixelSize: Tokens.textLg
                        font.weight: Tokens.weightBold
                        color: Tokens.text
                    }

                    Button {
                        text: card.width >= 440 ? "Adicionar imagem…" : card.width >= 365 ? "Adicionar" : ""
                        glyph: "\u{f0415}"
                        accessibleName: "Adicionar imagem à biblioteca"
                        enabled: !importer.running
                        onClicked: imagePicker.open()
                    }

                    Rectangle {
                        implicitWidth: Tokens.spacing6
                        implicitHeight: Tokens.spacing6
                        radius: Tokens.radiusPill
                        activeFocusOnTab: true
                        color: closeMouse.containsMouse
                            ? Accent.accentSoft : Qt.rgba(1, 1, 1, 0.08)
                        border.width: activeFocus ? 1 : 0
                        border.color: Accent.accent
                        Accessible.role: Accessible.Button
                        Accessible.name: "Fechar seletor de papel de parede"

                        Keys.onReturnPressed: root.open = false
                        Keys.onSpacePressed: root.open = false

                        Glyph {
                            anchors.centerIn: parent
                            text: "\u{f0156}"
                            size: Tokens.iconSm
                            color: closeMouse.containsMouse ? Accent.accent : Tokens.muted
                        }

                        MouseArea {
                            id: closeMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.open = false
                        }
                    }
                }

                Segmented {
                    Layout.maximumWidth: column.width
                    accessibleName: "Destino do papel de parede"
                    options: ["Área de trabalho", "Tela de bloqueio"]
                    values: ["desktop", "lock"]
                    current: root.purpose
                    onPicked: v => root.purpose = v
                }

                // Only the empty state; errors and progress belong to the
                // footer status line, which is on screen either way.
                Text {
                    renderType: Text.NativeRendering
                    Layout.fillWidth: true
                    visible: root.images.length === 0
                    text: "Adicione uma imagem para começar"
                    font.family: Tokens.fontUi
                    font.pixelSize: Tokens.textXs
                    color: Tokens.dim
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Tokens.spacing3
                    visible: root.images.length > 0

                    GridView {
                        id: imageGrid
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.preferredWidth: 530
                        Layout.preferredHeight: Math.min(380, Math.ceil(count / columns) * preferredCellHeight)
                        clip: true
                        readonly property int columns: count <= 1 ? 1 : Math.max(1, Math.floor(width / 176))
                        readonly property int preferredCellHeight: card.compactHeight ? 112 : count <= 1 ? 210 : 146
                        cellWidth: width / columns
                        cellHeight: count === 1 && height > 0 ? Math.min(height, preferredCellHeight) : preferredCellHeight
                        model: root.images

                        delegate: Item {
                            id: tile
                            required property string modelData
                            required property int index
                            readonly property bool chosen: root.selected === modelData
                            readonly property bool applied: root.activePath === modelData
                            width: imageGrid.cellWidth
                            height: imageGrid.cellHeight

                            Rectangle {
                                id: tileFrame

                                anchors.fill: parent
                                anchors.margins: imageGrid.columns > 1 ? Tokens.spacing1 : 0
                                radius: Tokens.radiusSm
                                activeFocusOnTab: true
                                color: Tokens.elevated
                                antialiasing: true
                                property int imageInset: Tokens.spacing1
                                // The staged tile carries a heavier border than a
                                // hovered one, so the choice stays legible once the
                                // pointer has moved on to Apply.
                                border.width: tile.chosen || activeFocus ? 2
                                            : tileMouse.containsMouse ? 1 : 0
                                border.color: Accent.accent
                                Accessible.role: Accessible.Button
                                Accessible.name: "Selecionar " + root.imageName(modelData)
                                Accessible.selected: tile.chosen
                                Accessible.description: tile.applied ? "Em uso" : ""
                                Accessible.onPressAction: root.selected = modelData
                                onActiveFocusChanged: if (activeFocus)
                                    imageGrid.positionViewAtIndex(tile.index, GridView.Contain)

                                Keys.onReturnPressed: root.selected = modelData
                                Keys.onSpacePressed: root.selected = modelData

                                // sourceSize decodes at thumbnail resolution rather
                                // than loading a 5120x2880 original and scaling it,
                                // asynchronous keeps the decode off the render
                                // thread, and cache keeps it across reopenings.
                                Image {
                                    anchors.fill: parent
                                    anchors.margins: tileFrame.imageInset
                                    source: root.imageUrl(modelData)
                                    sourceSize.width: Math.min(385, Math.ceil(tile.width))
                                    sourceSize.height: Math.ceil(tile.height)
                                    asynchronous: true
                                    cache: true
                                    fillMode: Image.PreserveAspectCrop
                                }

                                Rectangle {
                                    anchors.bottom: parent.bottom
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.margins: tileFrame.imageInset
                                    height: 40
                                    gradient: Gradient {
                                        GradientStop { position: 0; color: "transparent" }
                                        GradientStop { position: 1; color: Qt.rgba(0, 0, 0, 0.90) }
                                    }
                                    Text {
                                        renderType: Text.NativeRendering
                                        anchors.bottom: parent.bottom
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        anchors.margins: Tokens.spacing2
                                        text: root.imageName(modelData)
                                        textFormat: Text.PlainText
                                        font.family: Tokens.fontUi
                                        font.pixelSize: Tokens.textXs
                                        color: "white"
                                        elide: Text.ElideMiddle
                                    }
                                }

                                Rectangle {
                                    visible: tile.applied
                                    anchors.top: parent.top
                                    anchors.right: parent.right
                                    anchors.margins: Tokens.spacing2
                                    radius: Tokens.radiusSm
                                    color: Tokens.surface
                                    width: badge.implicitWidth + Tokens.spacing2 * 2
                                    height: badge.implicitHeight + Tokens.spacingHair * 4
                                    Text {
                                        id: badge
                                        anchors.centerIn: parent
                                        text: "Em uso"
                                        color: Tokens.text
                                        font.family: Tokens.fontUi
                                        font.pixelSize: Tokens.text2xs
                                    }
                                }

                                MouseArea {
                                    id: tileMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.selected = modelData
                                    // Double-click is the shortcut for people who
                                    // already know which one they want.
                                    onDoubleClicked: {
                                        root.selected = modelData;
                                        root.apply();
                                    }
                                }
                            }
                        }
                    }

                    ColumnLayout {
                        visible: !card.compactHeight && card.width >= 630
                            && root.images.length > 1 && root.previewPath !== ""
                        Layout.fillWidth: false
                        Layout.preferredWidth: 260
                        Layout.alignment: Qt.AlignTop
                        spacing: Tokens.spacing2

                        Text {
                            text: "Prévia"
                            color: Tokens.text
                            font.family: Tokens.fontUi
                            font.pixelSize: Tokens.textXs
                        }
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 146
                            color: Tokens.elevated
                            clip: true
                            Image {
                                anchors.fill: parent
                                source: root.imageUrl(root.previewPath)
                                sourceSize.width: 500
                                sourceSize.height: 300
                                asynchronous: true
                                retainWhileLoading: true
                                fillMode: root.purpose === "desktop" && root.fit === "contain"
                                    ? Image.PreserveAspectFit : Image.PreserveAspectCrop
                            }
                        }
                    }
                }

                RowLayout {
                    visible: root.purpose === "lock"
                    Layout.fillWidth: true
                    spacing: Tokens.spacing2
                    Text {
                        Layout.fillWidth: true
                        text: (Settings.data.lock?.wallpaperPath ?? "") === ""
                            ? "Segue a área de trabalho" : "Imagem de bloqueio personalizada"
                        font.family: Tokens.fontUi
                        font.pixelSize: Tokens.textXs
                        color: Tokens.dim
                        elide: Text.ElideRight
                    }
                    Button {
                        text: card.width >= 480 ? "Seguir área de trabalho" : "Restaurar"
                        accessibleName: "Usar o wallpaper da área de trabalho na tela de bloqueio"
                        enabled: (Settings.data.lock?.wallpaperPath ?? "") !== ""
                        onClicked: {
                            Settings.set({lock: {wallpaperPath: ""}});
                            root.open = false;
                        }
                    }
                }

                GridLayout {
                    visible: root.purpose === "desktop"
                    Layout.fillWidth: true
                    columns: card.width >= 610 && root.outputs.length <= 2 ? 2 : 1
                    rowSpacing: Tokens.spacing2
                    columnSpacing: Tokens.spacing2

                    Segmented {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        Layout.maximumWidth: column.width
                        accessibleName: "Monitor de destino"
                        options: [card.width < 365 ? "Todos" : "Todos os monitores"].concat(root.outputs)
                        values: [""].concat(root.outputs)
                        current: root.target
                        onPicked: v => {
                            root.target = v;
                            root.fit = root.monitorWallpapers[v]?.fit ?? root.fallback.fit ?? "cover";
                        }
                    }

                    Segmented {
                        Layout.alignment: Qt.AlignLeft
                        Layout.maximumWidth: column.width
                        accessibleName: "Enquadramento do papel de parede"
                        options: ["Preencher", "Ajustar"]
                        values: ["cover", "contain"]
                        current: root.fit
                        onPicked: v => root.fit = v
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: Tokens.spacing2

                    Text {
                        renderType: Text.NativeRendering
                        Layout.fillWidth: true
                        text: root.status !== "" ? root.status
                            : root.selected !== "" ? root.imageName(root.selected)
                            : root.accentAuto ? "A cor de destaque segue o wallpaper" : "Cor de destaque fixa"
                        font.family: Tokens.fontUi
                        font.pixelSize: Tokens.textXs
                        color: Tokens.dim
                        wrapMode: Text.Wrap
                        textFormat: Text.PlainText
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Tokens.spacing2
                        Item { Layout.fillWidth: true }

                        Button {
                            text: "Cancelar"
                            onClicked: root.open = false
                        }
                        Button {
                            text: "Aplicar"
                            primary: true
                            enabled: root.selected !== ""
                            onClicked: root.apply()
                        }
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
