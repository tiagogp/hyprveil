// A titled group of rows in the Settings window.
import QtQuick
import QtQuick.Layouts
import ".."

ColumnLayout {
    id: root
    property string title: ""
    default property alias content: rows.data

    Layout.fillWidth: true
    spacing: Tokens.spacing3

    // The groups of a page arrive from top to bottom.
    property int position: 0
    opacity: cascade.at(position)
    transform: Translate { y: cascade.offset(root.position) }
    Cascade { id: cascade }
    Component.onCompleted: {
        position = Math.max(0, Array.prototype.indexOf.call(parent?.children ?? [], root));
        cascade.play();
    }

    SectionLabel {
        visible: root.title !== ""
        text: root.title
        color: Tokens.text
        font.pixelSize: Tokens.textLg
        font.weight: Tokens.weightMedium
    }
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: rows.implicitHeight + Tokens.spacing2 * 2
        radius: Tokens.radiusMd
        antialiasing: true
        color: Tokens.card
        ColumnLayout {
            id: rows
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: Tokens.spacing2 }
            spacing: 0
        }
    }
}
