#version 440
// The veil: folds of cloth with light walking behind them, in the ordered dots of
// the glass. Drawn into a small texture, one pixel per dot, so it costs little.
// Rebuild after an edit, then redraw the stills with assets/veil/render.py:
//   qsb --qt6 -o veil.frag.qsb veil.frag
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float time;    // seconds
    float glow;    // light following the pointer, 0 to 1
    float reveal;  // 0 gone, 1 whole; in between it is dissolving in dots
    float dotted;  // 1 in dots, 0 a smooth gradient
    float shine;   // how near to white the brightest folds get
    vec2 grid;     // dots across and down
    vec2 pointer;  // 0 to 1, from the bottom left
    vec4 accent;
    vec4 deep;
};

const int order[16] = int[16](0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5);

void main() {
    ivec2 at = ivec2(floor(qt_TexCoord0 * grid));
    float limit = (float(order[(at.y & 3) * 4 + (at.x & 3)]) + 0.5) / 16.0;
    vec2 uv = vec2(qt_TexCoord0.x, 1.0 - qt_TexCoord0.y);
    float wide = grid.x / grid.y;
    // Hangs at the tilt of the mark.
    vec2 p = mat2(0.985, 0.174, -0.174, 0.985) * vec2(uv.x * wide, uv.y);
    float t = time * 0.16;
    float drift = sin(p.y * 2.3 + t * 1.3 + p.x * 0.6) * 0.4 + sin(p.y * 1.1 - t + p.x * 1.3) * 0.75;
    float x = p.x * 2.3 + p.y * 0.55 + drift;
    float fold = 0.5 + 0.5 * sin(x * 2.2 + sin(x * 0.9 + t) * 1.5);
    float fine = 0.5 + 0.5 * sin(x * 6.1 + p.y * 1.1 - t * 1.7 + fold * 2.0);
    float cloth = pow(fold, 1.7) * 0.78 + pow(fine, 3.0) * 0.2 * fold;
    float sweep = 0.5 + 0.5 * sin(p.x * 1.15 + p.y * 0.75 - t * 2.1);
    float v = cloth * (0.62 + 0.5 * sweep);
    vec2 m = (uv - pointer) * vec2(wide, 1.0);
    v += glow * 0.3 * exp(-dot(m, m) * 9.0) * (0.35 + fold);
    v = clamp(v * 0.84 + 0.06, 0.0, 1.0);
    float q = mix(v, floor(v * 11.0 + limit) / 11.0, dotted);
    vec3 c = mix(vec3(0.071, 0.075, 0.086), deep.rgb, smoothstep(0.0, 0.38, q));
    c = mix(c, accent.rgb, smoothstep(0.3, 0.86, q));
    c = mix(c, vec3(1.0, 0.985, 0.96), smoothstep(0.84, 1.05, q) * 0.6 * shine);
    float here = reveal >= 1.0 ? 1.0
        : step(limit, reveal * 2.1 - (qt_TexCoord0.x * 0.75 + qt_TexCoord0.y * 0.35));
    fragColor = vec4(c, 1.0) * here * qt_Opacity;
}
