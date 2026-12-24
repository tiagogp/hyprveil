// A number between two buttons. Steps through `choices` when given (display
// scales are not evenly spaced), otherwise by `step`.
import QtQuick
import QtQuick.Layouts
import ".."

RowLayout {
    id: root
    property real value: 0
    property real from: 0
    property real to: 100
    property real step: 1
    property var choices: null
    property string display: String(value)
    property string accessibleName: ""
    signal moved(real value)

    readonly property int choice: {
        if (!choices) return -1;
        let best = 0;
        for (let i = 1; i < choices.length; i++)
            if (Math.abs(choices[i] - value) < Math.abs(choices[best] - value)) best = i;
        return best;
    }
    readonly property bool canLower: choices ? choice > 0 : value > from + step / 100
    readonly property bool canRaise: choices ? choice < choices.length - 1 : value < to - step / 100
    function shift(direction) {
        if (direction < 0 ? !canLower : !canRaise) return;
        root.moved(choices ? choices[choice + direction]
            : Math.round(Math.max(from, Math.min(to, value + step * direction)) * 100) / 100);
    }

    spacing: Tokens.spacing1
    Button {
        glyph: "\u{f0374}"
        accessibleName: "Diminuir " + root.accessibleName
        enabled: root.canLower
        onClicked: root.shift(-1)
    }
    Text {
        Layout.minimumWidth: 64
        horizontalAlignment: Text.AlignHCenter
        text: root.display
        renderType: Text.CurveRendering
        font.family: Tokens.fontUi
        font.pixelSize: Tokens.textSm
        font.weight: Tokens.weightSemibold
        color: Tokens.text
    }
    Button {
        glyph: "\u{f0415}"
        accessibleName: "Aumentar " + root.accessibleName
        enabled: root.canRaise
        onClicked: root.shift(1)
    }
}
