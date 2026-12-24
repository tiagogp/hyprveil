// One row of the shortcuts window: what it does, and what to press.
//
// The action is on the left and fills, the keys sit right and size to their
// content, so the eye scans one straight column of actions. An action with more
// than one shortcut stays one row, with the combos side by side.
import QtQuick
import QtQuick.Layouts
import ".."

Item {
    id: root

    // [ [key, ...], ... ]
    property var combos: []
    property string action: ""
    property bool divided: false

    implicitHeight: Tokens.rowHeight

    // One sentence for a screen reader, not a list of key caps.
    Accessible.role: Accessible.StaticText
    Accessible.name: root.action + ", " + root.combos.map(keys => keys.join(" ")).join(" ou ")

    Rectangle {
        visible: root.divided
        width: parent.width
        height: 1
        color: Qt.rgba(1, 1, 1, Tokens.elev0Border)
    }
    RowLayout {
        anchors.fill: parent
        spacing: Tokens.spacing4

        Text {
            renderType: Text.CurveRendering
            Layout.fillWidth: true
            text: root.action
            textFormat: Text.PlainText
            font.family: Tokens.fontUi
            font.pixelSize: Tokens.textSm
            color: Tokens.text
            // Elided, not wrapped: a bind with no description shows its command,
            // and three lines of shell would break the scan down the column.
            elide: Text.ElideRight
        }

        Row {
            spacing: Tokens.spacing2
            Repeater {
                model: root.combos
                Row {
                    id: combo
                    required property var modelData
                    required property int index
                    spacing: Tokens.spacing1
                    Text {
                        visible: combo.index > 0
                        height: parent.height
                        rightPadding: Tokens.spacing1
                        verticalAlignment: Text.AlignVCenter
                        renderType: Text.CurveRendering
                        text: "ou"
                        font.family: Tokens.fontUi
                        font.pixelSize: Tokens.text2xs
                        color: Tokens.muted
                    }
                    Repeater {
                        model: combo.modelData
                        // A key: a lit face on a darker edge, so it reads as
                        // something to press and not as a tag.
                        Rectangle {
                            required property string modelData
                            width: Math.max(height, cap.implicitWidth + Tokens.spacing2 * 2)
                            height: 26
                            radius: Tokens.radiusXs
                            antialiasing: true
                            color: Qt.rgba(0, 0, 0, 0.35)
                            Rectangle {
                                anchors.fill: parent
                                anchors.bottomMargin: 2
                                radius: Tokens.radiusXs
                                antialiasing: true
                                color: Tokens.controlHover
                                Text {
                                    id: cap
                                    anchors.centerIn: parent
                                    renderType: Text.CurveRendering
                                    text: modelData
                                    font.family: Tokens.fontUi
                                    font.pixelSize: Tokens.textXs
                                    font.weight: Tokens.weightMedium
                                    color: Tokens.text
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
