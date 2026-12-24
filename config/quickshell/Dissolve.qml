// The layer effect of anything that arrives in dots. See shaders/dissolve.frag.
import QtQuick
import "Services" as Services

ShaderEffect {
    property real reveal: 1
    property point from: Qt.point(0, 0)
    property real cell: Services.Glass.dotted ? Services.Glass.activeDot : 3
    property real dotted: Services.Glass.dotted ? 1 : 0
    property size size: Qt.size(width, height)
    fragmentShader: Qt.resolvedUrl("shaders/dissolve.frag.qsb")
}
