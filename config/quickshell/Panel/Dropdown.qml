// A choice from a list too long for Segmented.
import QtQuick
import QtQuick.Controls.Basic as Controls
import ".."

Controls.ComboBox {
    id: root
    property var options: []
    property var values: []
    property string current: ""
    property string accessibleName: ""
    signal picked(string value)

    model: options
    currentIndex: values.indexOf(current)
    displayText: currentIndex >= 0 ? options[currentIndex] : current
    onActivated: index => {
        const value = values[index];
        // Selecting breaks the binding above; the setting stays the source.
        currentIndex = Qt.binding(() => root.values.indexOf(root.current));
        if (value !== root.current) root.picked(value);
    }

    implicitWidth: 220
    implicitHeight: Tokens.controlHeight
    font.family: Tokens.fontUi
    font.pixelSize: Tokens.textSm
    Accessible.name: accessibleName

    background: Rectangle {
        radius: Tokens.radiusSm
        color: root.hovered || root.popup.visible ? Tokens.controlHover : Tokens.control
        border.width: root.activeFocus ? 2 : 0
        border.color: Tokens.text
    }
    contentItem: Text {
        leftPadding: Tokens.spacing3
        rightPadding: Tokens.spacing6
        text: root.displayText
        renderType: Text.CurveRendering
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
        font: root.font
        color: Tokens.text
    }
    indicator: Glyph {
        x: root.width - width - Tokens.spacing3
        anchors.verticalCenter: parent.verticalCenter
        text: "\u{f0140}"
        size: Tokens.iconSm
        color: Tokens.muted
        rotation: root.popup.visible ? 180 : 0
    }
    delegate: Controls.ItemDelegate {
        id: option
        required property int index
        required property string modelData
        width: ListView.view?.width ?? 0
        height: 34
        highlighted: root.highlightedIndex === index
        background: Rectangle {
            radius: Tokens.inner(Tokens.radiusMd, Tokens.spacing1)
            color: option.highlighted ? Tokens.controlHover : "transparent"
        }
        contentItem: Text {
            text: option.modelData
            renderType: Text.CurveRendering
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
            font.family: Tokens.fontUi
            font.pixelSize: Tokens.textSm
            font.weight: root.currentIndex === option.index ? Tokens.weightSemibold : Tokens.weightRegular
            color: root.currentIndex === option.index ? Accent.accentOnChrome : Tokens.text
        }
    }
    popup: Controls.Popup {
        y: root.height + Tokens.spacing1
        width: root.width
        height: Math.min(contentItem.implicitHeight + padding * 2, 270)
        padding: Tokens.spacing1
        background: Rectangle {
            radius: Tokens.radiusMd
            color: Tokens.elevated
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, Tokens.elev3Border)
        }
        contentItem: ListView {
            clip: true
            implicitHeight: contentHeight
            model: root.popup.visible ? root.delegateModel : null
            currentIndex: root.highlightedIndex
            boundsBehavior: Flickable.StopAtBounds
            Controls.ScrollBar.vertical: Controls.ScrollBar { width: 6 }
        }
    }
}
