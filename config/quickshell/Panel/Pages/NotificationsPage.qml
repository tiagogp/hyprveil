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
    readonly property var notifications: shell?.notifications ?? null
    spacing: Tokens.spacing3

    SettingCard {
        SettingRow {
            label: "Não perturbe"
            description: "Nada aparece na tela; tudo continua no histórico"
            Toggle {
                accessibleName: "Não perturbe"
                enabled: root.notifications !== null
                checked: root.notifications?.dontDisturb ?? false
                onToggled: value => root.notifications.dontDisturb = value
            }
        }
        SettingRow {
            label: "Modo calmo"
            description: CalmMode.reason === "battery" ? "Ativo agora por causa da bateria baixa"
                : "Só avisos urgentes, sem animações e com a barra mais limpa"
            Toggle {
                accessibleName: "Modo calmo"
                checked: CalmMode.manualOn
                onToggled: CalmMode.toggleManual()
            }
        }
    }
    NotificationSection { Layout.fillWidth: true; showHeader: false; showDnd: false; notifications: root.notifications }
}
