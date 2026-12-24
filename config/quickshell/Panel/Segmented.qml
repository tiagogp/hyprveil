// A segmented control: two or more mutually exclusive choices in one pill.
//
// `options` is what the user reads, `values` is what the caller acts on, kept
// separate so a monitor named HDMI-A-1 can display as itself while "All
// monitors" maps to the empty string wallpaper.sh expects.
import QtQuick
import QtQuick.Layouts
import ".."
import "../Services"

Rectangle {
    id: root

    property var options: []
    property var values: []
    property string current: ""
    property string accessibleName: "Options"

    signal picked(string value)

    // The delegate the thumb rests on, and whether it may travel yet: the
    // first layout places it, only later changes glide.
    property Item activeItem: null
    property bool settled: false
    Timer { running: true; interval: 200; onTriggered: root.settled = true }

    implicitWidth: row.implicitWidth + Tokens.spacing1
    implicitHeight: row.implicitHeight + Tokens.spacing1
    radius: Tokens.radiusSm
    color: Qt.rgba(1, 1, 1, 0.06)
    activeFocusOnTab: true
    border.width: activeFocus ? 2 : 0
    border.color: Tokens.text
    Accessible.role: Accessible.Grouping
    Accessible.name: accessibleName
    Accessible.description: options[currentIndex()] ?? ""
    onCurrentChanged: Qt.callLater(root.revealSelection)
    onWidthChanged: Qt.callLater(root.revealSelection)

    function currentIndex() {
        const index = values.indexOf(current);
        return index >= 0 ? index : 0;
    }

    function pickOffset(delta) {
        if (values.length === 0)
            return;
        const next = (currentIndex() + delta + values.length) % values.length;
        root.picked(values[next] ?? "");
    }

    function revealSelection() {
        const item = choices.itemAt(values.indexOf(current));
        if (!item || strip.width <= 0) return;
        const left = row.x + item.x;
        const right = left + item.width;
        const offset = left < strip.contentX ? left
            : right > strip.contentX + strip.width ? right - strip.width : strip.contentX;
        strip.contentX = Math.max(0, Math.min(offset, strip.contentWidth - strip.width));
    }

    Keys.onLeftPressed: root.pickOffset(-1)
    Keys.onRightPressed: root.pickOffset(1)
    Keys.onPressed: event => {
        if (values.length === 0) return;
        if (event.key === Qt.Key_Home) root.picked(values[0]);
        else if (event.key === Qt.Key_End) root.picked(values[values.length - 1]);
        else return;
        event.accepted = true;
    }
    Keys.onSpacePressed: {
        if (values.length > 0)
            root.picked(values[currentIndex()] ?? "");
    }
    Keys.onReturnPressed: {
        if (values.length > 0)
            root.picked(values[currentIndex()] ?? "");
    }

    Flickable {
        id: strip
        anchors.fill: parent
        anchors.margins: Tokens.spacingHair
        contentWidth: Math.max(width, row.implicitWidth)
        contentHeight: height
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.HorizontalFlick

        Rectangle {
            visible: root.activeItem !== null
            x: row.x + (root.activeItem?.x ?? 0)
            y: row.y + (root.activeItem?.y ?? 0)
            width: root.activeItem?.width ?? 0
            height: root.activeItem?.height ?? 0
            radius: Tokens.inner(root.radius, Tokens.spacingHair)
            antialiasing: true
            color: Accent.accentSoft
            Behavior on x {
                enabled: root.settled
                NumberAnimation {
                    duration: Motion.duration(Tokens.dur2h)
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Tokens.easeOut
                }
            }
            Behavior on width {
                enabled: root.settled
                NumberAnimation {
                    duration: Motion.duration(Tokens.dur2h)
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Tokens.easeOut
                }
            }
        }

        RowLayout {
            id: row
            // Segments share a wider track instead of huddling in its middle.
            width: Math.max(implicitWidth, strip.width)
            anchors.verticalCenter: parent.verticalCenter
            spacing: Tokens.spacingHair

            Repeater {
                id: choices
                model: Math.min(root.options.length, root.values.length)
                onItemAdded: Qt.callLater(root.revealSelection)

                Rectangle {
                    id: segment
                    required property int index
                    Layout.fillWidth: true
                    readonly property string value: root.values[index] ?? ""
                    readonly property bool active: root.current === value
                    onActiveChanged: if (active) root.activeItem = segment
                    Component.onCompleted: if (active) root.activeItem = segment

                    implicitWidth: label.implicitWidth + Tokens.spacing2h * 2
                    implicitHeight: Math.max(Tokens.controlHeight - Tokens.spacing1, label.implicitHeight + Tokens.spacing1h * 2)
                    radius: Tokens.inner(root.radius, Tokens.spacingHair)
                    antialiasing: true
                    Accessible.role: Accessible.RadioButton
                    Accessible.name: label.text
                    Accessible.checkable: true
                    Accessible.checked: active
                    Accessible.onPressAction: root.picked(value)
                    color: !active && segMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.06) : "transparent"

                    Text {
                        id: label
                        renderType: Text.CurveRendering
                        anchors.centerIn: parent
                        text: root.options[parent.index] ?? ""
                        textFormat: Text.PlainText
                        font.family: Tokens.fontUi
                        font.pixelSize: Tokens.textXs
                        font.weight: parent.active ? Tokens.weightSemibold : Tokens.weightRegular
                        color: parent.active ? Tokens.text : Tokens.muted
                    }

                    MouseArea {
                        id: segMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.forceActiveFocus();
                            root.picked(parent.value);
                        }
                    }
                }
            }
        }
    }
}
