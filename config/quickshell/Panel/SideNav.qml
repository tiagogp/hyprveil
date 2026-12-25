// The column of destinations on the left of a window: one is current, and the
// highlight glides to it.
import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."
import "../Services"

Item {
    id: root

    // [ { id, title, glyph } ]
    property var entries: []
    property string current: ""
    property bool compact: false
    // Off while the window opens, so the highlight does not travel on arrival.
    property bool animated: true
    signal picked(string id)

    Layout.fillWidth: true
    implicitHeight: column.implicitHeight

    Rectangle {
        readonly property int index: root.entries.findIndex(e => e.id === root.current)
        visible: index >= 0
        width: parent.width
        height: Tokens.rowHeight
        y: Math.max(0, index) * (Tokens.rowHeight + column.spacing)
        radius: Tokens.radiusSm
        antialiasing: true
        color: Qt.alpha(Accent.accent, 0.22)
        Behavior on y {
            enabled: root.animated
            NumberAnimation {
                duration: Motion.duration(Tokens.dur3)
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Tokens.easeOut
            }
        }
    }
    ColumnLayout {
        id: column
        width: parent.width
        spacing: Tokens.spacing1
        Repeater {
            model: ScriptModel { values: root.entries; objectProp: "id" }
            Rectangle {
                id: entry
                required property var modelData
                readonly property bool current: root.current === modelData.id
                Layout.fillWidth: true
                implicitHeight: Tokens.rowHeight
                radius: Tokens.radiusSm
                antialiasing: true
                activeFocusOnTab: true
                border.width: activeFocus ? 2 : 0
                border.color: Tokens.text
                color: !current && mouse.containsMouse ? Tokens.controlHover : "transparent"
                Behavior on color { ColorAnimation { duration: Motion.duration(Tokens.dur1) } }
                Accessible.role: Accessible.PageTab
                Accessible.name: modelData.title
                Accessible.selected: current
                Accessible.onPressAction: root.picked(modelData.id)
                Keys.onReturnPressed: root.picked(modelData.id)
                Keys.onSpacePressed: root.picked(modelData.id)
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: root.compact ? 0 : Tokens.spacing3
                    anchors.rightMargin: root.compact ? 0 : Tokens.spacing3
                    spacing: Tokens.spacing3
                    Glyph {
                        Layout.fillWidth: root.compact
                        Layout.preferredWidth: Tokens.spacing5
                        horizontalAlignment: Text.AlignHCenter
                        text: entry.modelData.glyph
                        size: Tokens.iconMd
                        color: entry.current ? Accent.accentOnChrome : Tokens.muted
                    }
                    Text {
                        visible: !root.compact
                        Layout.fillWidth: true
                        renderType: Text.CurveRendering
                        text: entry.modelData.title
                        elide: Text.ElideRight
                        font.family: Tokens.fontUi
                        font.pixelSize: Tokens.textSm
                        font.weight: entry.current ? Tokens.weightSemibold : Tokens.weightMedium
                        color: Tokens.text
                    }
                }
                MouseArea {
                    id: mouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.picked(entry.modelData.id)
                }
            }
        }
    }
}
