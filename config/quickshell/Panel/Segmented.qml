// A segmented control: two or more mutually exclusive choices in one pill.
//
// `options` is what the user reads, `values` is what the caller acts on, kept
// separate so a monitor named HDMI-A-1 can display as itself while "All
// monitors" maps to the empty string wallpaper.sh expects.
import QtQuick
import QtQuick.Layouts
import ".."

Rectangle {
    id: root

    property var options: []
    property var values: []
    property string current: ""
    property string accessibleName: "Options"

    signal picked(string value)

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

        RowLayout {
            id: row
            x: Math.max(0, (strip.width - implicitWidth) / 2)
            anchors.verticalCenter: parent.verticalCenter
            spacing: Tokens.spacingHair

            Repeater {
                id: choices
                model: Math.min(root.options.length, root.values.length)
                onItemAdded: Qt.callLater(root.revealSelection)

                Rectangle {
                    required property int index
                    readonly property string value: root.values[index] ?? ""
                    readonly property bool active: root.current === value

                    implicitWidth: label.implicitWidth + Tokens.spacing2h * 2
                    implicitHeight: Math.max(34, label.implicitHeight + Tokens.spacing1h * 2)
                    radius: Tokens.radiusXs
                    antialiasing: true
                    Accessible.role: Accessible.RadioButton
                    Accessible.name: label.text
                    Accessible.checkable: true
                    Accessible.checked: active
                    Accessible.onPressAction: root.picked(value)
                    color: active ? Accent.accentSoft
                         : segMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.06)
                         : "transparent"

                    Text {
                        id: label
                        renderType: Text.NativeRendering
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
