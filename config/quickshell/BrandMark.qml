import QtQuick

Item {
    property color color: Tokens.text
    implicitWidth: 18
    implicitHeight: 18

    Rectangle {
        x: 2; y: 1
        width: 6; height: 16
        radius: 2
        rotation: -10
        color: parent.color
    }
    Rectangle {
        x: 11; y: 6
        width: 6; height: 11
        radius: 2
        rotation: -10
        color: parent.color
    }
}
