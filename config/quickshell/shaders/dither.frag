#version 440
// The glass dither for surfaces the compositor's own shader never sees: the
// lock, the login and the screensaver draw their own backdrop. Same 4x4 Bayer
// order as terminal-dither.sh. Rebuild after an edit:
//   qsb --qt6 -o dither.frag.qsb dither.frag
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float cell;
    float strength;
    float tones;
    vec2 size;
};
layout(binding = 1) uniform sampler2D source;

const int order[16] = int[16](0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5);

void main() {
    vec4 plain = texture(source, qt_TexCoord0);
    ivec2 at = ivec2(floor(qt_TexCoord0 * size / cell));
    vec3 color = texture(source, (vec2(at) + 0.5) * cell / size).rgb;
    float light = dot(color, vec3(0.2126, 0.7152, 0.0722));
    float shades = light * tones;
    float limit = (float(order[(at.y & 3) * 4 + (at.x & 3)]) + 0.5) / 16.0;
    float tone = (floor(shades) + step(limit, fract(shades))) / tones;
    vec3 ordered = clamp(color * min(tone / max(light, 0.001), 4.0), 0.0, 1.0);
    fragColor = vec4(mix(plain.rgb, ordered, strength), 1.0) * plain.a * qt_Opacity;
}
