// The password field of the lock and the login. Drawing only: the surface that
// owns the keyboard owns the text and hands over how many characters it has.
import QtQuick
import QtQuick.Layouts
import "Services"

Rectangle {
    id: root

    property int count: 0
    property bool busy: false
    property bool live: false
    property string failure: ""
    property string busyText: "Verificando"
    property string prompt: "Digite a senha"
    signal submitted()
    function shake(): void { wobble.restart(); }

    implicitWidth: 300
    implicitHeight: 46
    radius: Tokens.radiusMd
    color: Qt.alpha(Tokens.glass, 0.55)
    border.width: 1
    border.color: failure !== "" ? Tokens.error : live ? Accent.accent : Qt.rgba(1, 1, 1, 0.12)
    Behavior on border.color { ColorAnimation { duration: Motion.duration(Tokens.dur2) } }

    // A Translate, because x belongs to the layout around it.
    transform: Translate { id: offset }
    SequentialAnimation {
        id: wobble
        loops: 2
        NumberAnimation { target: offset; property: "x"; to: -8; duration: Tokens.dur1; easing.type: Easing.OutQuad }
        NumberAnimation { target: offset; property: "x"; to: 8; duration: Tokens.dur1 * 2; easing.type: Easing.InOutQuad }
        NumberAnimation { target: offset; property: "x"; to: 0; duration: Tokens.dur1; easing.type: Easing.InQuad }
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: Tokens.spacing4
        anchors.rightMargin: Tokens.spacing1h
        spacing: Tokens.spacing2

        Text {
            visible: root.count === 0 || root.busy || root.failure !== ""
            Layout.maximumWidth: 220
            renderType: Text.CurveRendering
            text: root.busy ? root.busyText : root.failure || root.prompt
            font.family: Tokens.fontUi
            font.pixelSize: Tokens.textSm
            color: root.failure !== "" && !root.busy ? Tokens.error : Tokens.dim
            elide: Text.ElideRight
        }
        // Capped, so the field never shows more than "long enough".
        Row {
            visible: root.count > 0 && !root.busy && root.failure === ""
            spacing: Tokens.spacing1h
            Repeater {
                model: Math.min(root.count, 18)
                Rectangle {
                    width: 7
                    height: 7
                    radius: width / 2
                    color: Tokens.text
                    NumberAnimation on scale { from: 0.3; to: 1; duration: Motion.duration(Tokens.dur2); easing.type: Easing.OutCubic }
                }
            }
        }
        // Accent border: the field is live. Caret: it is waiting on you.
        Rectangle {
            id: caret
            implicitWidth: 2
            implicitHeight: Tokens.textSm + 4
            radius: 1
            color: Accent.accent
            visible: root.live && !root.busy && root.failure === ""
            SequentialAnimation {
                running: caret.visible
                loops: Animation.Infinite
                onStopped: caret.opacity = 1
                PropertyAction { target: caret; property: "opacity"; value: 1 }
                PauseAnimation { duration: 500 }
                NumberAnimation { target: caret; property: "opacity"; to: 0; duration: Tokens.dur2 }
                PauseAnimation { duration: 300 }
                NumberAnimation { target: caret; property: "opacity"; to: 1; duration: Tokens.dur2 }
            }
        }
        Item { Layout.fillWidth: true }

        Rectangle {
            readonly property bool ready: root.count > 0 && !root.busy
            implicitWidth: 34
            implicitHeight: 34
            radius: Tokens.inner(root.radius, Tokens.spacing1h)
            color: ready ? Accent.accent : Tokens.control
            Behavior on color { ColorAnimation { duration: Motion.duration(Tokens.dur2) } }
            Glyph {
                anchors.centerIn: parent
                visible: !root.busy
                text: "\u{f0054}"
                size: Tokens.iconSm
                color: parent.ready ? Accent.accentFg : Tokens.dim
            }
            Row {
                anchors.centerIn: parent
                visible: root.busy
                spacing: 3
                Repeater {
                    model: 3
                    Rectangle {
                        required property int index
                        width: 3
                        height: 3
                        radius: height / 2
                        color: Tokens.text
                        opacity: 0.35
                        SequentialAnimation on opacity {
                            running: root.busy
                            loops: Animation.Infinite
                            PauseAnimation { duration: index * 110 }
                            NumberAnimation { to: 1; duration: Tokens.dur2h }
                            NumberAnimation { to: 0.35; duration: Tokens.dur3 }
                            PauseAnimation { duration: 220 - index * 55 }
                        }
                    }
                }
            }
            MouseArea {
                anchors.fill: parent
                enabled: parent.ready
                cursorShape: Qt.PointingHandCursor
                onClicked: root.submitted()
            }
        }
    }
}
