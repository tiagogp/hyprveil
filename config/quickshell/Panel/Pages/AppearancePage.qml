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
    readonly property string scripts: Quickshell.env("HOME") + "/.config/hypr/scripts/"
    readonly property bool matugen: (Settings.accent.provider ?? "hyprveil") === "matugen"
    readonly property bool matugenAvailable:
        (Capabilities.rows.find(r => r.id === "matugen")?.available) ?? false
    property string fontMode: "smooth"
    // What the controls show; saved a moment after the last change.
    property string blur: Glass.blur
    property string dither: Glass.dither
    property int strength: Glass.strength
    property int dot: Glass.dot
    property int barDot: Glass.barDot
    property int glassOpacity: Glass.opacityPercent
    property bool ditherFailed: false
    spacing: Tokens.spacing3

    Process {
        running: true
        command: [root.scripts + "font-rendering.sh", "get"]
        stdout: StdioCollector { onStreamFinished: if (text.trim() !== "") root.fontMode = text.trim() }
    }

    function pickDither(mode: string): void { root.dither = mode; ditherSettle.restart(); }
    // Each change rebuilds a shader, so a run of clicks becomes one.
    Timer {
        id: ditherSettle
        interval: 350
        onTriggered: {
            if (ditherWriter.running) { restart(); return; }
            ditherWriter.command = [root.scripts + "glass.sh", "dither", root.dither]
                .concat(root.dither === "custom" ? [root.strength, root.dot, root.barDot].map(String) : []);
            ditherWriter.running = true;
        }
    }
    Process {
        id: ditherWriter
        onExited: code => {
            root.ditherFailed = code !== 0;
            // A refused shader is not saved, so show what is really in use.
            if (code !== 0) root.dither = Glass.dither;
        }
    }

    Timer {
        id: opacitySettle
        interval: 250
        onTriggered: Quickshell.execDetached([root.scripts + "glass.sh", "opacity", String(root.glassOpacity)])
    }

    function reapplyAccent() {
        Quickshell.execDetached(["sh", "-c",
            'path=$("$1/wallpaper.sh" list | jq -r ".fallback.path // empty"); [ -n "$path" ] || exit 0; ' +
            'exec "$1/$2" from-wallpaper "$path"', "sh", root.scripts,
            root.matugen ? "matugen-adapter.sh" : "accent.sh"]);
    }

    SettingCard {
        title: "Papel de parede"
        SettingRow {
            label: "Imagem de fundo"
            description: "Uma por monitor ou a mesma em todos"
            Button { text: "Escolher…"; onClicked: root.shell?.openWallpapers() }
        }
    }
    SettingCard {
        title: "Cor de destaque"
        AccentSection { Layout.margins: Tokens.spacing2; Layout.fillWidth: true; showHeader: false }
        SettingRow {
            label: "Usar a cor do papel de parede"
            description: "Recalcula a partir da imagem atual"
            Button { text: "Aplicar"; onClicked: root.reapplyAccent() }
        }
        SettingRow {
            label: "Quem calcula a cor"
            description: root.matugen && !root.matugenAvailable
                ? "O Matugen não está instalado; o Hyprveil continua calculando." : ""
            Segmented {
                options: ["Hyprveil", "Matugen"]
                values: ["hyprveil", "matugen"]
                current: Settings.accent.provider ?? "hyprveil"
                accessibleName: "Quem calcula a cor de destaque"
                onPicked: value => Settings.set({ accent: { provider: value } })
            }
        }
    }
    SettingCard {
        title: "Vidro"
        SettingRow {
            label: "Desfoque"
            description: "Atrás do terminal, dos menus e dos painéis"
            Segmented {
                options: ["Nenhum", "Leve", "Médio", "Forte"]
                values: ["none", "light", "medium", "strong"]
                current: root.blur
                accessibleName: "Desfoque atrás das janelas"
                onPicked: value => { root.blur = value; Quickshell.execDetached([root.scripts + "glass.sh", "blur", value]); }
            }
        }
        SettingRow {
            label: "Opacidade"
            description: "O terminal em uso fica 10 pontos mais sólido. O padrão é 80%"
            Stepper {
                from: 50; to: 100; step: 5
                value: root.glassOpacity
                display: root.glassOpacity + "%"
                accessibleName: "opacidade do vidro"
                onMoved: value => { root.glassOpacity = value; opacitySettle.restart(); }
            }
        }
        SettingRow {
            label: "Pontilhado (dither)"
            description: root.ditherFailed
                ? "Não deu para ligar. Precisa do Hyprland 0.56.2 e, na primeira vez, de internet."
                : "Quadradinhos de poucos tons sobre o desfoque"
            Segmented {
                options: ["Desligado", "Padrão", "Personalizar"]
                values: ["off", "default", "custom"]
                current: root.dither
                accessibleName: "Pontilhado sobre o desfoque"
                onPicked: value => root.pickDither(value)
            }
        }
        SettingRow {
            visible: root.dither === "custom"
            label: "Intensidade"
            description: "Quanto o pontilhado aparece. O padrão é 45%"
            Stepper {
                from: 5; to: 100; step: 5
                value: root.strength
                display: root.strength + "%"
                accessibleName: "intensidade do pontilhado"
                onMoved: value => { root.strength = value; root.pickDither("custom"); }
            }
        }
        SettingRow {
            visible: root.dither === "custom"
            label: "Tamanho dos pontos"
            description: "Terminal, menus, painéis e bloqueio"
            Stepper {
                from: 1; to: 8
                value: root.dot
                display: root.dot + " px"
                accessibleName: "tamanho dos pontos"
                onMoved: value => { root.dot = value; root.pickDither("custom"); }
            }
        }
        SettingRow {
            visible: root.dither === "custom"
            label: "Pontos na barra e na dock"
            description: "Em peças finas, pontos menores ficam mais discretos"
            Stepper {
                from: 0; to: 8
                value: root.barDot
                display: root.barDot === 0 ? "Sem pontos" : root.barDot + " px"
                accessibleName: "tamanho dos pontos na barra e na dock"
                onMoved: value => { root.barDot = value; root.pickDither("custom"); }
            }
        }
    }
    SettingCard {
        title: "Texto"
        SettingRow {
            label: "Desenho das letras"
            description: root.fontMode === "sharp"
                ? "Mais recortado em tela LCD comum, com leve contorno colorido. Vale para os próximos aplicativos abertos."
                : "Bordas suaves e traço mais cheio, igual em qualquer tela. Vale para os próximos aplicativos abertos."
            Segmented {
                options: ["Suave", "Nítido"]
                values: ["smooth", "sharp"]
                current: root.fontMode
                accessibleName: "Desenho das letras nos aplicativos"
                onPicked: value => { root.fontMode = value; Quickshell.execDetached([root.scripts + "font-rendering.sh", value]); }
            }
        }
    }
    SettingCard {
        title: "Movimento e tela"
        SettingRow {
            label: "Reduzir animações"
            description: "Os menus aparecem sem deslizar"
            Toggle {
                accessibleName: "Reduzir animações"
                checked: Motion.reduced
                onToggled: value => Quickshell.execDetached([root.scripts + "motion-profile.sh", value ? "reduced" : "standard"])
            }
        }
        NightLightSection { Layout.fillWidth: true }
    }
}
