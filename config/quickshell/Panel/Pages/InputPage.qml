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
    readonly property var values: HyprSettings.values
    // "br" alone is ABNT2; the variants are the ones a Brazilian desk sees.
    readonly property var layouts: [
        ["Português (Brasil, ABNT2)", "br", ""], ["Inglês (EUA, internacional)", "us", "intl"],
        ["Inglês (EUA)", "us", ""], ["Inglês (Reino Unido)", "gb", ""], ["Português (Portugal)", "pt", ""],
        ["Espanhol", "es", ""], ["Espanhol (América Latina)", "latam", ""], ["Francês", "fr", ""],
        ["Alemão", "de", ""], ["Italiano", "it", ""], ["Japonês", "jp", ""], ["Russo", "ru", ""]]

    Component.onCompleted: HyprSettings.refresh()
    spacing: Tokens.spacing3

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
    SettingCard {
        title: "Teclado"
        SettingRow {
            label: "Layout"
            Dropdown {
                implicitWidth: 260
                options: root.layouts.map(l => l[0])
                values: root.layouts.map(l => l[1] + ":" + l[2])
                current: (root.values.kb_layout ?? "us") + ":" + (root.values.kb_variant ?? "")
                accessibleName: "Layout do teclado"
                onPicked: value => {
                    const [layout, variant] = value.split(":");
                    HyprSettings.setMany({ kb_layout: layout, kb_variant: variant });
                }
            }
        }
        SettingRow {
            label: "Testar"
            TextBox { implicitWidth: 260; placeholder: "Digite ç ã é ? /"; accessibleName: "Campo de teste do teclado" }
        }
        SettingRow {
            label: "Espera para repetir a tecla"
            Stepper {
                value: root.values.repeat_delay ?? 600
                from: 200; to: 1000; step: 50
                display: value + " ms"
                accessibleName: "espera para repetir"
                onMoved: value => HyprSettings.set("repeat_delay", value)
            }
        }
        SettingRow {
            label: "Velocidade da repetição"
            Stepper {
                value: root.values.repeat_rate ?? 25
                from: 10; to: 80; step: 5
                display: value + "/s"
                accessibleName: "velocidade da repetição"
                onMoved: value => HyprSettings.set("repeat_rate", value)
            }
        }
    }
    SettingCard {
        title: "Mouse e touchpad"
        SettingRow {
            label: "Velocidade do ponteiro"
            Stepper {
                value: root.values.sensitivity ?? 0
                from: -1; to: 1; step: 0.1
                display: (value > 0 ? "+" : "") + Math.round(value * 100) + "%"
                accessibleName: "velocidade do ponteiro"
                onMoved: value => HyprSettings.set("sensitivity", value)
            }
        }
        SettingRow {
            label: "Aceleração"
            description: "Movimentos rápidos percorrem mais tela"
            Toggle {
                accessibleName: "Aceleração do ponteiro"
                checked: root.values.accel_profile === "adaptive"
                onToggled: value => HyprSettings.set("accel_profile", value ? "adaptive" : "flat")
            }
        }
        SettingRow {
            label: "Rolagem natural no touchpad"
            description: "O conteúdo acompanha os dedos"
            Toggle {
                accessibleName: "Rolagem natural no touchpad"
                checked: root.values.natural_scroll ?? true
                onToggled: value => HyprSettings.set("natural_scroll", value)
            }
        }
        SettingRow {
            label: "Tocar para clicar"
            Toggle {
                accessibleName: "Tocar para clicar"
                checked: root.values.tap_to_click ?? true
                onToggled: value => HyprSettings.set("tap_to_click", value)
            }
        }
    }
    LinkRow {
        Layout.fillWidth: true
        text: "Ver atalhos de teclado"
        onClicked: root.shell?.openCheatsheet()
    }
}
