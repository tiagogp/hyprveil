// Clips its children to rounded corners. The clipping is a shader, which Qt
// Quick's software backend silently leaves undrawn, children included; there
// the content is shown with square corners instead of not at all.
import QtQuick
import Quickshell.Widgets

Item {
    id: root

    default property alias content: holder.data
    property real radius: 0
    property color color: "transparent"
    property alias border: shape.border
    readonly property bool gpu: GraphicsInfo.api !== GraphicsInfo.Software

    Rectangle {
        id: plain
        anchors.fill: parent
        visible: !root.gpu
        clip: true
        radius: root.radius
        color: root.color
        border.width: shape.border.width
        border.color: shape.border.color
    }
    ClippingRectangle {
        id: shape
        anchors.fill: parent
        visible: root.gpu
        radius: root.radius
        color: root.color
    }
    Item {
        id: holder
        parent: root.gpu ? shape.contentItem : plain
        anchors.fill: parent
    }
}
