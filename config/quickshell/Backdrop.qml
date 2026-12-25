// The full-screen backdrop of the lock, the login and the screensaver: the
// wallpaper blurred and darkened, with the same dither as the glass panels. A veil
// is already soft, so it keeps its dots and its movement and is only darkened.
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
    // 1 is the bare wallpaper, 0 the resting backdrop. The lock comes from and goes
    // back to the desktop through it.
    property real clear: 0
    readonly property real veil: 1 - clear
    clip: true
    // For the login, whose copy of the picture has lost its name.
    property string veilName: ""
    readonly property var living: !gpu ? null : Services.Veils.known[veilName] ?? Services.Veils.at(decodeURIComponent(String(source)))
    readonly property bool gpu: GraphicsInfo.api !== GraphicsInfo.Software

    Rectangle { anchors.fill: parent; color: "#060607" }

    Item {
        anchors.fill: parent
        layer.enabled: root.gpu && !root.living && Services.Glass.dotted
        layer.effect: ShaderEffect {
            property real cell: Services.Glass.activeDot
            // The default stays a little fainter here than on the panels.
            property real strength: Services.Glass.activeStrength / 100 * 0.73 * root.veil
            property real tones: 10
            property size size: Qt.size(width, height)
            fragmentShader: Qt.resolvedUrl("shaders/dither.frag.qsb")
        }

        Image {
            id: wallpaper
            anchors.fill: parent
            fillMode: Image.PreserveAspectCrop
            // Decoded small, since it is about to be blurred, and before the first
            // frame: arriving later it would pop in over an empty screen.
            asynchronous: false
            sourceSize.width: 960
            visible: !root.gpu
        }
        MultiEffect {
            anchors.fill: wallpaper
            source: wallpaper
            visible: root.gpu && !root.living
            blurEnabled: true
            blurMax: 64
            blur: root.veil
            // Settles as it goes out of focus.
            scale: 1 + 0.04 * root.veil
            autoPaddingEnabled: false
        }
        Loader {
            anchors.fill: parent
            active: root.living !== null
            sourceComponent: Veil {
                accent: root.living?.accent ?? "black"
                deep: root.living?.deep ?? "black"
                running: Services.Veils.moving
                shine: root.clear
            }
        }
        Rectangle { anchors.fill: parent; color: root.living ? Qt.rgba(0.02, 0.02, 0.025, 0.5 * root.veil) : Qt.alpha(Tokens.glass, root.wash * root.veil) }
        // Grounds the bottom row and gives a flat wallpaper some depth.
        Rectangle {
            anchors.fill: parent
            opacity: root.veil
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.rgba(0, 0, 0, 0.12) }
                GradientStop { position: 0.45; color: "transparent" }
                GradientStop { position: 1; color: Qt.rgba(0, 0, 0, 0.42) }
            }
        }
    }
}
