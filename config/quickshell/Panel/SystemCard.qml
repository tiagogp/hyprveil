// Load at a glance: processor, memory and disk, every core, and the
// temperature where the machine has a sensor.
import QtQuick
import QtQuick.Layouts
import ".."
import "../Services"

Rectangle {
    id: root
    property bool watching: false
    onWatchingChanged: watching ? SysInfo.watch() : SysInfo.unwatch()
    Component.onDestruction: if (watching) SysInfo.unwatch()

    function gb(mb) { return (mb / 1024).toLocaleString(Qt.locale("pt_BR"), "f", mb < 102400 ? 1 : 0); }

    implicitHeight: column.implicitHeight + Tokens.spacing3 * 2
    radius: Tokens.radiusMd
    color: Tokens.card

    ColumnLayout {
        id: column
        anchors.fill: parent
        anchors.margins: Tokens.spacing3
        spacing: Tokens.spacing3

        RowLayout {
            Layout.fillWidth: true
            uniformCellSizes: true
            Ring {
                Layout.fillWidth: true
                label: "CPU"
                value: SysInfo.cpu
                detail: SysInfo.cores.length + (SysInfo.cores.length === 1 ? " núcleo" : " núcleos")
            }
            Ring {
                Layout.fillWidth: true
                label: "Memória"
                value: SysInfo.memory
                detail: root.gb(SysInfo.memUsedMb) + " de " + root.gb(SysInfo.memTotalMb) + " GB"
            }
            Ring {
                Layout.fillWidth: true
                label: "Disco"
                value: SysInfo.disk
                detail: root.gb(SysInfo.diskFreeMb) + " GB livres"
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: Tokens.spacing3

            RowLayout {
                visible: SysInfo.hasTemperature
                spacing: Tokens.spacing1
                Glyph {
                    text: "\u{f050f}"
                    size: Tokens.iconSm
                    color: SysInfo.temperature >= 85 ? Tokens.error : SysInfo.temperature >= 75 ? Tokens.warning : Tokens.muted
                }
                Text {
                    renderType: Text.CurveRendering
                    text: Math.round(SysInfo.temperature) + " °C"
                    font.family: Tokens.fontUi
                    font.pixelSize: Tokens.textXs
                    font.weight: Tokens.weightMedium
                    color: Tokens.text
                }
            }
            // One bar per core, quiet until it has something to say.
            RowLayout {
                Layout.fillWidth: true
                spacing: SysInfo.cores.length > 16 ? 2 : Tokens.spacing1
                uniformCellSizes: true
                Accessible.name: "Uso por núcleo"
                Repeater {
                    model: SysInfo.cores.length
                    Rectangle {
                        id: core
                        required property int index
                        readonly property real load: SysInfo.cores[index] ?? 0
                        Layout.fillWidth: true
                        implicitHeight: 22
                        radius: 2
                        color: Tokens.control
                        Rectangle {
                            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                            height: Math.max(2, parent.height * core.load)
                            radius: 2
                            color: core.load > 0.9 ? Tokens.warning : Accent.accent
                            Behavior on height { NumberAnimation { duration: Motion.duration(Tokens.dur4); easing.type: Easing.OutCubic } }
                        }
                    }
                }
            }
        }
    }
}
