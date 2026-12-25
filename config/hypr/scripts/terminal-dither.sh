#!/usr/bin/env bash
# Ordered dither for the glass, as a Hyprland 0.56.2 surface shader. glass.sh
# owns the on/off choice; this only prepares and loads the shader.
set -euo pipefail
umask 077

COMMIT=efb50993780079460b0cbed1363e2166a2de1d9f
SOURCE_SHA=26fb659bf56460aa051b28ee8b3ce9fed4ced34fcc836aede291058dd8195970
STATE_HOME=${HYPRVEIL_STATE_HOME:-${XDG_STATE_HOME:-$HOME/.local/state}/hyprveil}
SHADER_DIR="$STATE_HOME/terminal-dither"
UPSTREAM="$SHADER_DIR/upstream.frag"

error() { printf 'Terminal dither: %s\n' "$*" >&2; exit 1; }

genuine() { printf '%s  %s\n' "$SOURCE_SHA" "$1" | sha256sum --check --status 2>/dev/null; }

prepare() (
    ! genuine "$UPSTREAM" || exit 0
    mkdir -p "$SHADER_DIR"
    scratch=$(mktemp "$SHADER_DIR/.upstream.XXXXXX")
    trap 'rm -f -- "$scratch"' EXIT
    curl --proto '=https' --fail --silent --show-error --location --max-time 30 \
        "https://raw.githubusercontent.com/hyprwm/Hyprland/$COMMIT/src/render/shaders/glsl/surface.frag" \
        -o "$scratch"
    genuine "$scratch" || error 'the upstream shader hash did not match'
    mv -f -- "$scratch" "$UPSTREAM"
    # Versions before the style choice kept a finished shader here.
    rm -f -- "$SHADER_DIR/surface.frag"
)

# generate DESTINATION CELL STRENGTH SPAN BAR_CELL BAR_HEIGHT OPACITY FOCUSED
generate() {
    python3 - "$UPSTREAM" "$@" <<'PY'
import sys
from pathlib import Path

upstream, destination, cell, strength, span, bar_cell, bar_height, opacity, focused = sys.argv[1:]
source = Path(upstream).read_text()
helpers = """
#if USE_BLUR
// Bayer 4x4 with square cells. The backdrop is read once per cell, so each one
// is a flat pixel, and its brightness snaps to one of a few tones.
const int   HYPRVEIL_CELL     = @CELL@;
// Surfaces no taller than this (the bar, the dock) have their own cell; 0 is none.
const int   HYPRVEIL_BAR_CELL = @BAR_CELL@;
const float HYPRVEIL_BAR      = @BAR@;
const float HYPRVEIL_TONES    = 4.0;
const float HYPRVEIL_STRENGTH = @STRENGTH@;
// Pixels between two bright bands of the light below.
const float HYPRVEIL_SPAN     = @SPAN@;

float hyprveilThreshold(ivec2 cell) {
    const int order[16] = int[16](
        0,  8,  2, 10,
        12, 4, 14,  6,
        3, 11,  1,  9,
        15, 7, 13,  5
    );
    cell &= ivec2(3);
    return (float(order[cell.y * 4 + cell.x]) + 0.5) / 16.0;
}

vec3 hyprveilDither(vec2 uv, bool markedBackground) {
    vec2 across   = dFdx(uv);
    vec2 down     = dFdy(uv);
    float height  = 1.0 / max(length(vec2(dFdx(v_texcoord.y), dFdy(v_texcoord.y))), 0.00001);
    vec3 backdrop = texture(blurredBG, uv).rgb;
    int  size     = height <= HYPRVEIL_BAR ? HYPRVEIL_BAR_CELL : HYPRVEIL_CELL;
    if (!markedBackground || size == 0)
        return backdrop;

    ivec2 cell   = ivec2(gl_FragCoord.xy) / size;
    vec2  centre = (vec2(cell) + 0.5) * float(size) - gl_FragCoord.xy;
    vec3  color  = clamp(textureLod(blurredBG, uv + across * centre.x + down * centre.y, 0.0).rgb, 0.0, 1.0);
    float light  = dot(color, vec3(0.2126, 0.7152, 0.0722));
    // One flat tone dithers to one repeated dot, a grid instead of a texture. A
    // broad diagonal light, fixed to the screen, always gives it a gradient.
    float slope  = dot(gl_FragCoord.xy, vec2(0.6, 0.8)) / HYPRVEIL_SPAN;
    float shade  = 1.0 - 0.55 * (0.5 - 0.5 * cos(6.2831853 * slope));
    float shades = light * shade * HYPRVEIL_TONES;
    float tone   = (floor(shades) + step(hyprveilThreshold(cell), fract(shades))) / HYPRVEIL_TONES;
    // Scaling keeps the hue, the way a small palette would.
    vec3 ordered = clamp(color * min(tone / max(light, 0.001), 4.0), 0.0, 1.0);
    return mix(backdrop, ordered, HYPRVEIL_STRENGTH * smoothstep(0.01, 0.06, light));
}
#endif
""".replace("@CELL@", str(int(cell))).replace("@STRENGTH@", f"{float(strength):.3f}").replace("@SPAN@", f"{float(span):.1f}").replace("@BAR_CELL@", str(int(bar_cell))).replace("@BAR@", f"{float(bar_height):.1f}")
# The glass color, $bg-glass (neutrals.conf), and the opacity kept by glass.sh.
marker = """
#if USE_BLUR
    const vec3 glassTint = vec3(21.0, 22.0, 25.0) / 255.0;
    vec3 rgb = pixColor.rgb / max(pixColor.a, 0.0001);
    bool markedBackground = min(abs(pixColor.a - @ALPHA@ / 255.0), abs(pixColor.a - @FOCUSED@ / 255.0)) < 0.006
        && (distance(rgb, glassTint) < 0.025 || distance(pixColor.rgb, glassTint) < 0.025);
#endif
""".replace("@ALPHA@", f"{round(float(opacity) * 2.55):.1f}").replace("@FOCUSED@", f"{round(float(focused) * 2.55):.1f}")
marker_position = "#if USE_DISCARD && !USE_BLUR"
blur_uv = "v_texcoord * uvSize + uvOffset"
blur_sample = f"texture(blurredBG, {blur_uv}).rgb"
if (
    source.count("void main() {") != 1
    or source.count(marker_position) != 1
    or source.count(blur_sample) != 6
):
    raise SystemExit("Unexpected surface shader structure")

source = source.replace(blur_sample, f"hyprveilDither({blur_uv}, markedBackground)")
source = source.replace("void main() {", helpers + "\nvoid main() {")
source = source.replace(marker_position, marker + marker_position)
Path(destination).write_text(source)
PY
}

# Hyprland redraws only what changes, so after a shader reload the still parts of
# the bar and dock would keep the old look. Setting any decoration value, even to
# itself, makes it repaint every monitor.
repaint() {
    local passes
    passes=$(hyprctl -j getoption decoration:blur:passes | jq -r '.int // empty' 2>/dev/null) || return 0
    [ -z "$passes" ] || hyprctl keyword decoration:blur:passes "$passes" >/dev/null || true
}

apply() {
    local percent=${1:-} cell=${2:-} bar=${3:-} opacity=${4:-80} focused=${5:-90} strength scale instance_dir runtime_dir
    if [ -z "$percent" ]; then
        # A bare "apply" in local.conf predates glass.sh; follow its choice.
        exec "$(dirname "${BASH_SOURCE[0]}")/glass.sh" apply
    fi
    [[ "$percent $cell $bar $opacity $focused" =~ ^[0-9]{1,3}\ [0-9]\ [0-9]\ [0-9]{2,3}\ [0-9]{2,3}$ ]] || error 'invalid strength or dot size'
    strength=$(awk -v p="$percent" 'BEGIN { printf "%.3f", p / 100 }')
    if ! hyprctl -j version | jq -e --arg commit "$COMMIT" '.commit == $commit' >/dev/null; then
        error 'the running Hyprland build is not 0.56.2 upstream'
    fi
    prepare || error 'could not prepare the shader'
    # Cells are physical pixels; keep their visible size on a scaled monitor.
    scale=$(hyprctl monitors -j | jq -r '[.[].scale] | max // 1' 2>/dev/null || printf '1\n')
    scaled() { awk -v c="$1" -v s="${scale:-1}" 'BEGIN { printf "%d", c * (s > 1 ? s : 1) + 0.5 }'; }

    instance_dir="${XDG_RUNTIME_DIR:?}/hypr/${HYPRLAND_INSTANCE_SIGNATURE:?}"
    [ -d "$instance_dir" ] || error 'missing Hyprland instance directory'
    runtime_dir="$instance_dir/hyprveil-terminal-dither"
    mkdir -p "$runtime_dir"
    generate "$runtime_dir/surface.frag.$$" "$(scaled "$cell")" "$strength" "$(scaled 900)" \
        "$(scaled "$bar")" "$(scaled 110)" "$opacity" "$focused"
    mv -f -- "$runtime_dir/surface.frag.$$" "$runtime_dir/surface.frag"
    hyprctl -j reloadshaders "$runtime_dir" | jq -e '.ok' >/dev/null \
        || error 'Hyprland did not load the shader'
    [ "$(hyprctl keyword render:use_shader_blur_blend true)" = ok ] \
        || error 'Hyprland did not enable shader blur blending'
    repaint
}

off() {
    local loaded="${XDG_RUNTIME_DIR:?}/hypr/${HYPRLAND_INSTANCE_SIGNATURE:?}/hyprveil-terminal-dither"
    [ -d "$loaded" ] || return 0
    hyprctl keyword render:use_shader_blur_blend false >/dev/null
    hyprctl reloadshaders >/dev/null
    repaint
    rm -f -- "$loaded/surface.frag"
    rmdir -- "$loaded" 2>/dev/null || true
}

case ${1:-} in
    prepare) prepare ;;
    apply) apply "${@:2}" ;;
    off) off ;;
    *) printf 'Usage: %s prepare|apply [STRENGTH DOT BAR_DOT [OPACITY FOCUSED]]|off\n' "${0##*/}" >&2; exit 2 ;;
esac
