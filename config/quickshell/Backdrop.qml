// The full-screen backdrop of the lock, the login and the screensaver: the
// wallpaper blurred and darkened, with the same dither as the glass panels.
// Every step degrades to something plainer; none of them can leave text
// unreadable, because the wash is drawn either way.
import QtQuick
import QtQuick.Effects
import "Services" as Services

Item {
    id: root

    property alias source: wallpaper.source
    readonly property alias status: wallpaper.status
    property real wash: 0.58
    readonly property bool gpu: GraphicsInfo.api !== GraphicsInfo.Software

    Rectangle { anchors.fill: parent; color: "#060607" }

    Item {
        anchors.fill: parent
        layer.enabled: root.gpu && Services.Glass.dotted
        layer.effect: ShaderEffect {
            property real cell: Services.Glass.activeDot
            // The default stays a little fainter here than on the panels.
            property real strength: Services.Glass.activeStrength / 100 * 0.73
            property real tones: 10
            property size size: Qt.size(width, height)
            fragmentShader: Qt.resolvedUrl("shaders/dither.frag.qsb")
        }

        Image {
            id: wallpaper
            anchors.fill: parent
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            // It is about to be blurred; decoding every pixel only costs time.
            sourceSize.width: 960
            visible: !root.gpu
        }
        MultiEffect {
            anchors.fill: wallpaper
            source: wallpaper
            visible: root.gpu
            blurEnabled: true
            blurMax: 64
            blur: 1.0
            autoPaddingEnabled: false
        }
        Rectangle { anchors.fill: parent; color: Qt.alpha(Tokens.glass, root.wash) }
        // Grounds the bottom row and gives a flat wallpaper some depth.
        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.rgba(0, 0, 0, 0.12) }
                GradientStop { position: 0.45; color: "transparent" }
                GradientStop { position: 1; color: Qt.rgba(0, 0, 0, 0.42) }
            }
        }
    }
}
