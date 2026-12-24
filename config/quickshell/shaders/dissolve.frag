#version 440
// A surface forming out of ordered dots, and going back into them: how the site
// and the boot animation change scenes. Whole dots only, so the compositor blurs
// behind what is already there and leaves the rest alone. Rebuild after an edit:
//   qsb --qt6 -o dissolve.frag.qsb dissolve.frag
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float cell;    // dot size, in the same unit as size
    float reveal;  // 0 gone, 1 whole
    float dotted;  // 1 in dots, 0 a soft edge
    vec2 size;
    vec2 from;     // the corner it starts at, 0 to 1
};
layout(binding = 1) uniform sampler2D source;

const int order[16] = int[16](0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5);

void main() {
    ivec2 at = ivec2(floor(qt_TexCoord0 * size / cell));
    float limit = (float(order[(at.y & 3) * 4 + (at.x & 3)]) + 0.5) / 16.0;
    vec2 way = abs((vec2(at) + 0.5) * cell / size - from);
    float edge = reveal * 2.1 - (way.x * 0.45 + way.y * 0.65);
    float here = reveal >= 1.0 ? 1.0 : mix(clamp(edge, 0.0, 1.0), step(limit, edge), dotted);
    fragColor = texture(source, qt_TexCoord0) * here * qt_Opacity;
}
