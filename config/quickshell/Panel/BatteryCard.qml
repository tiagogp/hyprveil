// The battery with the time left; only shown on machines that have one.
import QtQuick
import QtQuick.Layouts
import Quickshell.Services.UPower
import ".."

Rectangle {
    id: root
    readonly property var battery: UPower.displayDevice
    readonly property real level: battery?.percentage ?? 0
    readonly property bool charging: battery?.state === UPowerDeviceState.Charging
    readonly property color tone: charging ? Tokens.success
        : level <= 0.1 ? Tokens.error : level <= 0.2 ? Tokens.warning : Accent.accent
    readonly property string remaining: {
        const s = charging ? battery?.timeToFull : battery?.timeToEmpty;
        if (battery?.state === UPowerDeviceState.FullyCharged) return "Carregada";
        if (!(s > 0)) return charging ? "Carregando" : "Na bateria";
        const h = Math.floor(s / 3600), m = Math.floor(s % 3600 / 60);
        return (charging ? "Completa em " : "Restam ") + (h > 0 ? h + " h " : "") + m + " min";
    }

    visible: battery?.isLaptopBattery ?? false
    implicitHeight: column.implicitHeight + Tokens.spacing3 * 2
    radius: Tokens.radiusMd
    color: Tokens.card

    component Label: Text {
        renderType: Text.CurveRendering
        font.family: Tokens.fontUi
        font.pixelSize: Tokens.textXs
        color: Tokens.muted
    }
    ColumnLayout {
        id: column
        anchors.fill: parent
        anchors.margins: Tokens.spacing3
        spacing: Tokens.spacing2
        RowLayout {
            spacing: Tokens.spacing2
            Glyph { text: root.charging ? "\u{f0084}" : "\u{f0079}"; size: Tokens.iconSm; color: root.tone }
            Label { text: "Bateria"; color: Tokens.text; font.pixelSize: Tokens.textSm; font.weight: Tokens.weightMedium }
            Label { Layout.fillWidth: true; text: root.remaining; elide: Text.ElideRight }
            Label { text: Math.round(root.level * 100) + "%"; color: Tokens.text; font.pixelSize: Tokens.textSm; font.weight: Tokens.weightSemibold }
        }
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 6
            radius: height / 2
            color: Tokens.control
            Rectangle { width: parent.width * root.level; height: parent.height; radius: parent.radius; color: root.tone }
        }
    }
}
