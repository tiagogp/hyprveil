import QtQuick
import QtQuick.Dialogs as Dialogs
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../.."
import ".."
import "../../Services"

ColumnLayout {
    id: root
    property var shell: null
    property var facts: []
    spacing: Tokens.spacing3
    Component.onCompleted: { probe.running = true; Capabilities.refresh(); }

    Process {
        id: probe
        command: ["sh", "-c", '. /etc/os-release; printf "Sistema\\t%s\\n" "$PRETTY_NAME"; ' +
            'printf "Computador\\t%s\\n" "$(uname -n)"; printf "Kernel\\t%s\\n" "$(uname -r)"; ' +
            'printf "Hyprland\\t%s\\n" "$(hyprctl version -j | jq -r .version)"; ' +
            'printf "Processador\\t%s\\n" "$(sed -n "s/^model name[^:]*: //p" /proc/cpuinfo | head -n1)"; ' +
            'awk "/MemTotal/ {printf \\"Memória\\t%.1f GB\\n\\", \\$2/1048576}" /proc/meminfo; ' +
            'df -h --output=avail,size "$HOME" | awk "NR==2 {printf \\"Disco livre\\t%s de %s\\n\\", \\$1, \\$2}"']
        stdout: StdioCollector {
            onStreamFinished: root.facts = text.trim().split("\n").map(l => l.split("\t")).filter(f => f[1])
        }
    }

    SettingCard {
        title: "Você"
        SettingRow {
            label: User.name
            description: User.error || "A foto aparece na barra, no bloqueio e no login"
            RowLayout {
                spacing: Tokens.spacing3
                Avatar { size: 36; photo: User.photo; name: User.name; revision: User.revision }
                Button { text: "Escolher foto"; onClicked: picker.open() }
            }
        }
    }
    Dialogs.FileDialog {
        id: picker
        title: "Escolher foto"
        options: Dialogs.FileDialog.DontUseNativeDialog
        nameFilters: ["Imagens (*.png *.jpg *.jpeg *.webp)"]
        onAccepted: User.setPhoto(decodeURIComponent(selectedFile.toString().slice(7)))
    }
    SettingCard {
        title: "Este computador"
        Repeater {
            model: root.facts
            SettingRow {
                id: fact
                required property var modelData
                implicitHeight: 34
                label: modelData[0]
                Text {
                    renderType: Text.CurveRendering
                    text: fact.modelData[1]
                    textFormat: Text.PlainText
                    font.family: Tokens.fontUi
                    font.pixelSize: Tokens.textXs
                    color: Tokens.muted
                }
            }
        }
    }
    SettingCard {
        title: Capabilities.loading ? "Integrações · verificando…"
            : "Integrações · " + Capabilities.availableCount + " prontas, " + Capabilities.missingCount + " ausentes"
        Repeater {
            model: Capabilities.rows
            SettingRow {
                id: check
                required property var modelData
                label: modelData.label
                description: modelData.hint
                Rectangle {
                    implicitWidth: Tokens.spacing2
                    implicitHeight: Tokens.spacing2
                    radius: Tokens.radiusPill
                    color: check.modelData.available && !check.modelData.degraded ? Tokens.success
                        : check.modelData.degraded ? Tokens.warning : Tokens.muted
                }
            }
        }
    }
    Button {
        Layout.alignment: Qt.AlignRight
        glyph: "\u{f0450}"
        text: "Verificar novamente"
        enabled: !Capabilities.loading
        onClicked: Capabilities.refresh()
    }
}
