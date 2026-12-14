#!/usr/bin/env bash
# Prepare and load the opt-in Kitty backdrop shader for Hyprland 0.56.2.
set -euo pipefail
umask 077

COMMIT=efb50993780079460b0cbed1363e2166a2de1d9f
SOURCE_SHA=26fb659bf56460aa051b28ee8b3ce9fed4ced34fcc836aede291058dd8195970
STATE_HOME=${HYPRVEIL_STATE_HOME:-${XDG_STATE_HOME:-$HOME/.local/state}/hyprveil}
SHADER_DIR="$STATE_HOME/terminal-dither"

error() { printf 'Terminal dither: %s\n' "$*" >&2; exit 1; }

prepare() (
    mkdir -p "$SHADER_DIR"
    local scratch
    scratch=$(mktemp -d "$SHADER_DIR/.prepare.XXXXXX")
    trap 'rm -f -- "$scratch/upstream.frag" "$scratch/surface.frag"; rmdir -- "$scratch"' EXIT
    curl --proto '=https' --fail --silent --show-error --location --max-time 30 \
        "https://raw.githubusercontent.com/hyprwm/Hyprland/$COMMIT/src/render/shaders/glsl/surface.frag" \
        -o "$scratch/upstream.frag"
    printf '%s  %s\n' "$SOURCE_SHA" "$scratch/upstream.frag" | sha256sum --check --status \
        || error 'the upstream shader hash did not match'

    python3 - "$scratch/upstream.frag" "$scratch/surface.frag" <<'PY'
import sys
from pathlib import Path

upstream, destination = map(Path, sys.argv[1:])
source = upstream.read_text()
helpers = """
#if USE_BLUR
float hyprveilThreshold(ivec2 pixel) {
    const int order[16] = int[16](
        0,  8,  2, 10,
        12, 4, 14,  6,
        3, 11,  1,  9,
        15, 7, 13,  5
    );
    ivec2 cell = pixel & ivec2(3);
    return (float(order[cell.y * 4 + cell.x]) + 0.5) / 16.0;
}

vec3 hyprveilDither(vec3 backdrop, bool markedBackground) {
    if (!markedBackground)
        return backdrop;

    vec3 color = clamp(backdrop, 0.0, 1.0);
    float light = dot(color, vec3(0.2126, 0.7152, 0.0722));
    const float levels = 4.0;
    float shades = light * levels;
    float tone = (floor(shades) + step(hyprveilThreshold(ivec2(gl_FragCoord.xy)), fract(shades))) / levels;
    vec3 ordered = clamp(vec3(tone) + 0.86 * (color - vec3(light)), 0.0, 1.0);
    float strength = 0.68 * smoothstep(0.035, 0.2, light);
    return mix(color, ordered, strength);
}
#endif
"""
marker = """
#if USE_BLUR
    const vec3 terminalTint = vec3(29.0, 30.0, 33.0) / 255.0;
    vec3 rgb = pixColor.rgb / max(pixColor.a, 0.0001);
    bool markedBackground = abs(pixColor.a - 173.0 / 255.0) < 0.006
        && (distance(rgb, terminalTint) < 0.025 || distance(pixColor.rgb, terminalTint) < 0.025);
#endif
"""
marker_position = "#if USE_DISCARD && !USE_BLUR"
blur_sample = "texture(blurredBG, v_texcoord * uvSize + uvOffset).rgb"
if (
    source.count("void main() {") != 1
    or source.count(marker_position) != 1
    or source.count(blur_sample) != 6
):
    raise SystemExit("Unexpected surface shader structure")

source = source.replace("void main() {", helpers + "\nvoid main() {")
source = source.replace(marker_position, marker + marker_position)
source = source.replace(blur_sample, f"hyprveilDither({blur_sample}, markedBackground)")
destination.write_text(source)
PY
    mv -f -- "$scratch/surface.frag" "$SHADER_DIR/surface.frag"
)

apply() {
    [ -r "$SHADER_DIR/surface.frag" ] || error 'run prepare first'
    if ! hyprctl -j version | jq -e --arg commit "$COMMIT" '.commit == $commit' >/dev/null; then
        error 'the running Hyprland build is not 0.56.2 upstream'
    fi
    local instance_dir runtime_dir
    instance_dir="${XDG_RUNTIME_DIR:?}/hypr/${HYPRLAND_INSTANCE_SIGNATURE:?}"
    [ -d "$instance_dir" ] || error 'missing Hyprland instance directory'
    runtime_dir="$instance_dir/hyprveil-terminal-dither"
    mkdir -p "$runtime_dir"
    install -m 600 -- "$SHADER_DIR/surface.frag" "$runtime_dir/surface.frag"
    hyprctl -j reloadshaders "$runtime_dir" | jq -e '.ok' >/dev/null \
        || error 'Hyprland did not load the shader'
    [ "$(hyprctl keyword render:use_shader_blur_blend true)" = ok ] \
        || error 'Hyprland did not enable shader blur blending'
}

case ${1:-} in
    prepare) prepare ;;
    apply) apply ;;
    *) printf 'Usage: %s prepare|apply\n' "${0##*/}" >&2; exit 2 ;;
esac
