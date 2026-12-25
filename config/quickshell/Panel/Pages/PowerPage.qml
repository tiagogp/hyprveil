import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../.."
import ".."
import Quickshell.Services.UPower
import "../../Services"

ColumnLayout {
    id: root
    property var shell: null
    readonly property var battery: UPower.displayDevice
    spacing: Tokens.spacing3
    Component.onCompleted: HyprSettings.refresh()

    function span(seconds) {
        if (!(seconds > 0)) return "";
        const h = Math.floor(seconds / 3600), m = Math.round(seconds % 3600 / 60);
        return h > 0 ? h + " h " + m + " min" : m + " min";
    }

    component IdleRow: SettingRow {
        id: idle
        required property string key
        readonly property int seconds: HyprSettings.values[key] ?? 0
        readonly property var minutes: [0, 1, 2, 3, 5, 8, 10, 15, 20, 30, 45, 60, 120]
        Dropdown {
            implicitWidth: 150
            // Keep a value set by hand in `hyprveil setup` visible.
            values: Array.from(new Set(idle.minutes.map(m => m * 60).concat([idle.seconds])))
                .sort((a, b) => (a || Infinity) - (b || Infinity)).map(String)
            options: values.map(v => v === "0" ? "Nunca" : Number(v) < 60 ? v + " s" : root.span(Number(v)))
            current: String(idle.seconds)
            accessibleName: idle.label
            onPicked: value => HyprSettings.set(idle.key, value)
        }
    }

    SettingCard {
        visible: root.battery?.isLaptopBattery ?? false
        title: "Bateria"
        SettingRow {
            label: Math.round((root.battery?.percentage ?? 0) * 100) + "%"
            description: root.battery?.state === UPowerDeviceState.Charging
                ? "Carregando" + (root.battery.timeToFull > 0 ? " · completa em " + root.span(root.battery.timeToFull) : "")
                : root.battery?.timeToEmpty > 0 ? "Restam cerca de " + root.span(root.battery.timeToEmpty) : ""
            glyph: "\u{f0079}"
        }
    }
    SettingCard {
        title: "Perfil de energia"
        PowerProfileSection { Layout.fillWidth: true; Layout.margins: Tokens.spacing1; showHeader: false }
    }
    SettingCard {
        title: "Quando eu me afastar"
        IdleRow {
            key: "idle_screensaver"
            label: "Tela de descanso após"
            description: "Relógio sobre o papel de parede. Aparece antes de bloquear"
        }
        IdleRow { key: "idle_lock"; label: "Bloquear a tela após" }
        IdleRow { key: "idle_dpms"; label: "Desligar a tela após" }
        IdleRow { key: "idle_suspend"; label: "Suspender após" }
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
    LinkRow {
        Layout.fillWidth: true
        text: "Desligar, reiniciar ou sair"
        onClicked: root.shell?.openSession()
    }
}
