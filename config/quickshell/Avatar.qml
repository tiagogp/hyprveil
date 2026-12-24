// The user's photo in a circle, or their initial when there is none.
import QtQuick

Clip {
    id: root

    property string photo: ""
    property string name: ""
    property int revision: 0
    property real size: Tokens.iconHit

    implicitWidth: size
    implicitHeight: size
    radius: size / 2
    color: Accent.accentSoft

    Text {
        anchors.centerIn: parent
        visible: picture.status !== Image.Ready
        text: (root.name || "?").charAt(0).toUpperCase()
        font.family: Tokens.fontUi
        font.pixelSize: Math.round(root.size * 0.42)
        font.weight: Tokens.weightSemibold
        color: Accent.accentOnChrome
        renderType: Text.CurveRendering
    }
    Image {
        id: picture
        anchors.fill: parent
        source: root.photo === "" ? ""
            : "file://" + root.photo.split("/").map(encodeURIComponent).join("/") + "?" + root.revision
        sourceSize: Qt.size(root.size * 2, root.size * 2)
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        mipmap: true
    }
}
