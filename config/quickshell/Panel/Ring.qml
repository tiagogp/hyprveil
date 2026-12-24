// A share of something, as an arc with its number inside.
import QtQuick
import QtQuick.Shapes
import ".."
import "../Services"

Item {
    id: root
    property real value: 0
    property string label: ""
    property string detail: ""
    property real warnAt: 0.9
    readonly property bool high: value >= warnAt
    property real shown: Math.max(0, Math.min(1, value))
    Behavior on shown { NumberAnimation { duration: Motion.duration(Tokens.dur4); easing.type: Easing.OutCubic } }

    implicitWidth: 84
    implicitHeight: column.implicitHeight
    Accessible.role: Accessible.StaticText
    Accessible.name: label + " " + Math.round(value * 100) + "%, " + detail

    component Line: Text {
        anchors.horizontalCenter: parent.horizontalCenter
        renderType: Text.CurveRendering
        font.family: Tokens.fontUi
        font.pixelSize: Tokens.text2xs
        color: Tokens.dim
    }

    Column {
        id: column
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: Tokens.spacingHair

        Item {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 58
            height: 58
            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeColor: Tokens.control
                    strokeWidth: 5
                    fillColor: "transparent"
                    PathAngleArc { centerX: 29; centerY: 29; radiusX: 26; radiusY: 26; startAngle: 0; sweepAngle: 360 }
                }
                ShapePath {
                    strokeColor: root.high ? Tokens.warning : Accent.accent
                    strokeWidth: 5
                    capStyle: ShapePath.RoundCap
                    fillColor: "transparent"
                    PathAngleArc { centerX: 29; centerY: 29; radiusX: 26; radiusY: 26; startAngle: -90; sweepAngle: 360 * root.shown }
                }
            }
            Text {
                anchors.centerIn: parent
                renderType: Text.CurveRendering
                text: Math.round(root.value * 100) + "%"
                font.family: Tokens.fontTitle
                font.pixelSize: Tokens.textLg
                font.weight: Tokens.weightSemibold
                font.features: { "tnum": 1 }
                color: root.high ? Tokens.warning : Tokens.text
            }
        }
        Line { text: root.label; font.pixelSize: Tokens.textXs; font.weight: Tokens.weightMedium; color: Tokens.text; topPadding: Tokens.spacing1 }
        Line { text: root.detail; visible: text !== "" }
    }
}
