// Arrange, scale and rotate displays. Every change is a preview that undoes
// itself unless confirmed; see Services/HyprSettings.qml.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../.."
import ".."
import "../../Services"

ColumnLayout {
    id: root
    property var shell: null
    property string selected: ""
    readonly property var monitors: HyprSettings.monitors
    readonly property var monitor: monitors.find(m => m.name === selected)
        ?? monitors.find(m => !m.disabled) ?? monitors[0] ?? null
    readonly property var enabledMonitors: monitors.filter(m => !m.disabled)

    // Logical size: what the display occupies on the desktop.
    function logical(m) {
        const turned = m.transform % 2 === 1;
        const w = (m.width || 1920) / (m.scale || 1), h = (m.height || 1080) / (m.scale || 1);
        return turned ? { w: h, h: w } : { w: w, h: h };
    }
    // Hyprland only accepts scales that divide the mode into whole pixels.
    function scalesFor(m) {
        const list = [];
        for (let n = 60; n <= 360; n++) {
            const scale = n / 120;
            const clean = v => Math.abs(v / scale - Math.round(v / scale)) < 1e-6;
            if (clean(m.width) && clean(m.height)) list.push(Math.round(scale * 1e6) / 1e6);
        }
        // One stop per ~5%, always keeping 100% and 200%.
        const kept = [];
        for (const s of list)
            if (s === 1 || s === 2 || kept.length === 0 || s - kept[kept.length - 1] >= 0.049) kept.push(s);
        return kept.length ? kept : [1];
    }

    Component.onCompleted: HyprSettings.refresh()
    spacing: Tokens.spacing3

    Rectangle {
        Layout.fillWidth: true
        visible: HyprSettings.countdown > 0
        implicitHeight: confirm.implicitHeight + Tokens.spacing3 * 2
        radius: Tokens.radiusMd
        color: Qt.alpha(Accent.accent, 0.22)
        RowLayout {
            id: confirm
            anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: Tokens.spacing3 }
            Text {
                renderType: Text.CurveRendering
                Layout.fillWidth: true
                text: "Manter esta configuração? Volta ao que era em " + HyprSettings.countdown + " s."
                wrapMode: Text.WordWrap
                font.family: Tokens.fontUi
                font.pixelSize: Tokens.textSm
                color: Tokens.text
            }
            Button { text: "Desfazer"; onClicked: HyprSettings.revert() }
            Button { text: "Manter"; primary: true; onClicked: HyprSettings.keep() }
        }
    }
    Text {
        renderType: Text.CurveRendering
        Layout.fillWidth: true
        visible: text !== ""
        text: HyprSettings.error
        textFormat: Text.PlainText
        wrapMode: Text.WordWrap
        font.family: Tokens.fontUi
        font.pixelSize: Tokens.textXs
        color: Tokens.warning
    }

    Rectangle {
        id: canvas
        Layout.fillWidth: true
        implicitHeight: 220
        radius: Tokens.radiusMd
        color: Tokens.card
        clip: true

        readonly property var bounds: {
            let x0 = Infinity, y0 = Infinity, x1 = -Infinity, y1 = -Infinity;
            for (const m of root.enabledMonitors) {
                const size = root.logical(m);
                x0 = Math.min(x0, m.x); y0 = Math.min(y0, m.y);
                x1 = Math.max(x1, m.x + size.w); y1 = Math.max(y1, m.y + size.h);
            }
            return x1 > x0 ? { x: x0, y: y0, w: x1 - x0, h: y1 - y0 } : { x: 0, y: 0, w: 1920, h: 1080 };
        }
        readonly property real zoom: Math.min((width - 64) / bounds.w, (height - 56) / bounds.h)
        readonly property real originX: (width - bounds.w * zoom) / 2
        readonly property real originY: (height - bounds.h * zoom) / 2

        Repeater {
            model: root.enabledMonitors
            Rectangle {
                id: tile
                required property var modelData
                readonly property var size: root.logical(modelData)
                readonly property bool current: root.monitor?.name === modelData.name
                readonly property bool movable: root.enabledMonitors.length > 1
                readonly property real homeX: canvas.originX + (modelData.x - canvas.bounds.x) * canvas.zoom
                readonly property real homeY: canvas.originY + (modelData.y - canvas.bounds.y) * canvas.zoom
                x: homeX
                y: homeY
                z: drag.active ? 1 : 0
                width: size.w * canvas.zoom - 4
                height: size.h * canvas.zoom - 4
                radius: Tokens.radiusSm
                antialiasing: true
                color: current ? Qt.alpha(Accent.accent, 0.30) : Tokens.control
                border.width: current || activeFocus ? 2 : 1
                border.color: activeFocus ? Tokens.text : current ? Accent.accent : Tokens.hairline
                activeFocusOnTab: true
                Accessible.role: Accessible.Button
                Accessible.name: "Monitor " + modelData.label
                Accessible.onPressAction: root.selected = modelData.name
                Keys.onReturnPressed: root.selected = modelData.name
                Keys.onSpacePressed: root.selected = modelData.name

                // Drop flush against the nearest edge of another display: a gap
                // is somewhere the pointer cannot cross.
                function drop() {
                    let x = canvas.bounds.x + (tile.x - canvas.originX) / canvas.zoom;
                    let y = canvas.bounds.y + (tile.y - canvas.originY) / canvas.zoom;
                    let best = null;
                    for (const other of root.enabledMonitors) {
                        if (other.name === modelData.name) continue;
                        const o = root.logical(other);
                        const near = (v, targets) => targets.reduce((a, b) => Math.abs(b - v) < Math.abs(a - v) ? b : a);
                        const alongY = Math.max(other.y - size.h + 1, Math.min(other.y + o.h - 1, y));
                        const alongX = Math.max(other.x - size.w + 1, Math.min(other.x + o.w - 1, x));
                        const snap = (v, targets) => { const t = near(v, targets); return Math.abs(t - v) * canvas.zoom < 14 ? t : v; };
                        const ys = snap(alongY, [other.y, other.y + o.h - size.h]);
                        const xs = snap(alongX, [other.x, other.x + o.w - size.w]);
                        for (const spot of [[other.x - size.w, ys], [other.x + o.w, ys], [xs, other.y - size.h], [xs, other.y + o.h]]) {
                            const distance = Math.hypot(spot[0] - x, spot[1] - y);
                            if (!best || distance < best.distance) best = { x: spot[0], y: spot[1], distance: distance };
                        }
                    }
                    tile.x = Qt.binding(() => tile.homeX);
                    tile.y = Qt.binding(() => tile.homeY);
                    if (best && (Math.round(best.x) !== modelData.x || Math.round(best.y) !== modelData.y))
                        HyprSettings.apply(modelData.name, { x: best.x, y: best.y });
                }

                TapHandler { onTapped: root.selected = tile.modelData.name }
                HoverHandler { cursorShape: tile.movable ? Qt.SizeAllCursor : Qt.PointingHandCursor }
                DragHandler {
                    id: drag
                    enabled: tile.movable
                    onActiveChanged: { root.selected = tile.modelData.name; if (!active) tile.drop(); }
                }

                ColumnLayout {
                    anchors.centerIn: parent
                    width: parent.width - Tokens.spacing2
                    spacing: Tokens.spacingHair
                    Glyph {
                        Layout.alignment: Qt.AlignHCenter
                        text: "\u{f0379}"
                        size: Tokens.iconLg
                        color: tile.current ? Accent.accentOnChrome : Tokens.muted
                    }
                    Text {
                        renderType: Text.CurveRendering
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        text: tile.modelData.name
                        elide: Text.ElideRight
                        font.family: Tokens.fontUi
                        font.pixelSize: Tokens.textSm
                        font.weight: Tokens.weightSemibold
                        color: Tokens.text
                    }
                    Text {
                        renderType: Text.CurveRendering
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        text: tile.modelData.width + " × " + tile.modelData.height
                        elide: Text.ElideRight
                        font.family: Tokens.fontUi
                        font.pixelSize: Tokens.text2xs
                        color: Tokens.muted
                    }
                }
            }
        }
    }

    Segmented {
        Layout.fillWidth: true
        visible: root.monitors.length > 1
        options: root.monitors.map(m => m.name + (m.disabled ? " (desligado)" : ""))
        values: root.monitors.map(m => m.name)
        current: root.monitor?.name ?? ""
        accessibleName: "Monitor selecionado"
        onPicked: value => root.selected = value
    }

    SettingCard {
        visible: root.monitor !== null
        title: root.monitor?.label ?? ""

        SettingRow {
            visible: root.monitors.length > 1
            label: "Usar este monitor"
            enabled: root.monitor?.disabled || root.enabledMonitors.length > 1
            description: enabled ? "" : "É o único monitor ligado."
            Toggle {
                accessibleName: "Usar este monitor"
                checked: !(root.monitor?.disabled ?? false)
                onToggled: value => HyprSettings.apply(root.monitor.name, { disabled: !value })
            }
        }
        SettingRow {
            label: "Resolução e taxa"
            enabled: !(root.monitor?.disabled ?? true)
            Dropdown {
                values: root.monitor?.modes ?? []
                options: values.map(mode => mode.replace("x", " × ").replace("@", " · ").replace(/\.00$/, "") + " Hz")
                current: root.monitor?.mode ?? ""
                accessibleName: "Resolução e taxa de atualização"
                onPicked: value => {
                    const [w, h] = value.split(/[x@]/).map(Number);
                    const allowed = root.scalesFor({ width: w, height: h });
                    const scale = root.monitor.scale;
                    // The old scale may not divide the new mode evenly.
                    HyprSettings.apply(root.monitor.name, { mode: value,
                        scale: allowed.reduce((a, b) => Math.abs(b - scale) < Math.abs(a - scale) ? b : a) });
                }
            }
        }
        SettingRow {
            label: "Escala"
            description: "Aumenta textos e janelas"
            enabled: !(root.monitor?.disabled ?? true)
            Stepper {
                value: root.monitor?.scale ?? 1
                choices: root.monitor?.width > 0 ? root.scalesFor(root.monitor) : [1]
                display: Math.round(value * 100) + "%"
                accessibleName: "escala"
                onMoved: value => HyprSettings.apply(root.monitor.name, { scale: value })
            }
        }
        SettingRow {
            label: "Orientação"
            enabled: !(root.monitor?.disabled ?? true)
            Segmented {
                options: ["Normal", "90°", "180°", "270°"]
                values: ["0", "1", "2", "3"]
                current: String((root.monitor?.transform ?? 0) % 4)
                accessibleName: "Orientação do monitor"
                onPicked: value => HyprSettings.apply(root.monitor.name, { transform: Number(value) })
            }
        }
    }

    BrightnessSection { Layout.fillWidth: true; framed: false }

    SettingCard {
        title: "Painéis"
        SettingRow {
            label: "Abrir menus em"
            description: "Launcher, painel rápido, calendário e esta janela"
            Segmented {
                options: ["Monitor em foco"].concat(Quickshell.screens.map(s => s.name ?? "?"))
                values: ["focused"].concat(Quickshell.screens.map(s => s.name ?? "?"))
                current: Settings.preferences.popupMonitor ?? "focused"
                accessibleName: "Monitor para abrir os menus"
                onPicked: value => Settings.set({ preferences: { popupMonitor: value } })
            }
        }
    }
}
