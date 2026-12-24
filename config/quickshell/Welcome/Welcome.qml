// A brief session signature. No spinner, keyboard grab, or recurring animation.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import ".."
import "../Services"

Scope {
    id: root
    property bool showing: false

    Process {
        running: true
        command: [Quickshell.env("HOME") + "/.config/hypr/scripts/session-intro.sh"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (text.trim() !== "welcome" || Motion.duration(1) === 0) return;
                root.showing = true;
                entrance.restart();
            }
        }
    }

    PanelWindow {
        screen: Displays.popupScreen
        visible: root.showing
        implicitWidth: 260
        implicitHeight: 112
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: "hyprveil-welcome"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        // Empty input region keeps desktop, launcher and shortcuts usable.
        mask: Region { width: 0; height: 0 }

        Surface {
            id: card
            anchors.centerIn: parent
            width: 236
            height: 88
            elevation: 1
            glass: true
            opacity: 0
            radius: Tokens.radiusMd

            RowLayout {
                anchors.centerIn: parent
                spacing: Tokens.spacing3
                BrandMark { implicitWidth: 23; implicitHeight: 23 }
                Text {
                    renderType: Text.CurveRendering
                    text: "hyprveil"
                    font.family: Tokens.fontTitle
                    font.pixelSize: Tokens.textLg
                    font.weight: Tokens.weightSemibold
                    color: Tokens.text
                }
            }
        }
    }

    SequentialAnimation {
        id: entrance
        NumberAnimation { target: card; property: "opacity"; from: 0; to: 1; duration: Motion.duration(140) }
        PauseAnimation { duration: Motion.duration(260) }
        NumberAnimation { target: card; property: "opacity"; to: 0; duration: Motion.duration(180) }
        onFinished: root.showing = false
    }
}
