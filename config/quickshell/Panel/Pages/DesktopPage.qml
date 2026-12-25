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
    property var sceneNames: []
    readonly property string scenes: Quickshell.env("HOME") + "/.config/hypr/scripts/scenes.sh"
    spacing: Tokens.spacing3

    function runScenes(args) {
        if (sceneWriter.running) return;
        sceneWriter.command = [root.scenes].concat(args);
        sceneWriter.running = true;
    }
    function saveScene() {
        const name = sceneName.text.trim();
        if (name === "") return;
        root.runScenes(["save", name]);
        sceneName.text = "";
    }
    Component.onCompleted: lister.running = true

    Process {
        id: lister
        command: [root.scenes, "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { root.sceneNames = JSON.parse(text); } catch (_) { root.sceneNames = []; }
            }
        }
    }
    Process { id: sceneWriter; onExited: lister.running = true }

    SettingCard {
        title: "Barra superior"
        SettingRow {
            label: "Estilo"
            Segmented {
                options: ["Ilhas", "Inteira"]
                values: ["islands", "continuous"]
                current: Settings.bar.layout ?? "islands"
                accessibleName: "Estilo da barra"
                onPicked: value => Settings.set({ bar: { layout: value } })
            }
        }
        SettingRow {
            label: "Áreas de trabalho"
            Segmented {
                options: ["Dinâmicas", "Fixas 1–5"]
                values: ["dynamic", "fixed"]
                current: Settings.bar.workspacesMode ?? "dynamic"
                accessibleName: "Exibição das áreas de trabalho"
                onPicked: value => Settings.set({ bar: { workspacesMode: value } })
            }
        }
    }
    SettingCard {
        title: "Dock"
        SettingRow {
            label: "Ocultar automaticamente"
            description: "Reaparece ao encostar o ponteiro na borda"
            Toggle {
                accessibleName: "Ocultar dock automaticamente"
                checked: Settings.dock.autohide ?? false
                onToggled: value => Settings.set({ dock: { autohide: value } })
            }
        }
        SettingRow {
            label: "Adiantar a abertura dos aplicativos"
            description: "Ao entrar, deixa os da dock prontos na memória livre"
            Toggle {
                accessibleName: "Adiantar a abertura dos aplicativos da dock"
                checked: Settings.dock.preload ?? true
                onToggled: value => Settings.set({ dock: { preload: value } })
            }
        }
        Repeater {
            model: Quickshell.screens.length > 1 ? Quickshell.screens : []
            SettingRow {
                id: output
                required property var modelData
                label: "Ocultar em " + (modelData.name ?? "monitor")
                Toggle {
                    accessibleName: output.label
                    checked: Settings.dockAutohideFor(output.modelData.name ?? "")
                    onToggled: value => Settings.setMonitorOverride(output.modelData.name ?? "", { dockAutohide: value })
                }
            }
        }
        SettingRow {
            label: "Aplicativos fixados"
            Button { text: "Escolher…"; onClicked: root.shell?.openDockPins() }
        }
    }
    SettingCard {
        title: "O que o launcher procura"
        Repeater {
            model: [["calculator", "Calculadora", "Digite uma conta, como 12*7"], ["files", "Arquivos", "Procura na sua pasta pessoal"], ["emoji", "Emoji", ""]]
            SettingRow {
                id: provider
                required property var modelData
                label: modelData[1]
                description: modelData[2]
                Toggle {
                    accessibleName: provider.label + " no launcher"
                    checked: Settings.modules.launcherProviders?.[provider.modelData[0]] ?? false
                    onToggled: value => Settings.set({ modules: { launcherProviders: { [provider.modelData[0]]: value } } })
                }
            }
        }
    }
    SettingCard {
        title: "Cenas"
        SettingRow {
            visible: root.sceneNames.length === 0
            label: "Nenhuma cena salva"
            description: "Uma cena guarda dock, launcher, modo calmo e origem da cor para trocar tudo de uma vez."
        }
        Repeater {
            model: root.sceneNames
            SettingRow {
                id: scene
                required property string modelData
                label: modelData
                Button { quiet: true; text: "Excluir"; accessibleName: "Excluir cena " + scene.modelData; onClicked: root.runScenes(["remove", scene.modelData]) }
                Button { text: "Aplicar"; accessibleName: "Aplicar cena " + scene.modelData; onClicked: root.runScenes(["apply", scene.modelData]) }
            }
        }
        SettingRow {
            label: "Salvar ajustes atuais"
            TextBox { id: sceneName; placeholder: "Nome da cena"; maximumLength: 40; onAccepted: root.saveScene() }
            Button { text: "Salvar"; enabled: sceneName.text.trim() !== ""; onClicked: root.saveScene() }
        }
        SettingRow {
            visible: Settings.scenes.previous !== null && Settings.scenes.previous !== undefined
            label: "Desfazer a última cena aplicada"
            Button { text: "Desfazer"; onClicked: root.runScenes(["revert"]) }
        }
    }
}
