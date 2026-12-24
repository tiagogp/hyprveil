#!/usr/bin/env bash
# Glass settings: isolated HOME, fake compositor, no download.
set -euo pipefail

REPO="$(cd "$(dirname "$0")/.." && pwd)"
TMP=$(mktemp -d "${TMPDIR:-/tmp}/hyprveil-glass.XXXXXX")
trap 'rm -rf "$TMP"' EXIT
export HOME="$TMP/home" XDG_CONFIG_HOME="$TMP/config" HYPRVEIL_STATE_HOME="$TMP/state"
export XDG_RUNTIME_DIR="$TMP/run" CALLS="$TMP/calls" PATH="$TMP/bin:$PATH"
unset HYPRVEIL_CONFIG_HOME HYPRLAND_INSTANCE_SIGNATURE
mkdir -p "$HOME" "$XDG_CONFIG_HOME" "$TMP/bin" "$TMP/run/hypr/test"
cp -a "$REPO/config/hypr" "$XDG_CONFIG_HOME/"
TOOL="$XDG_CONFIG_HOME/hypr/scripts/glass.sh"
CONF="$XDG_CONFIG_HOME/hypr/glass.conf"

fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }

"$TOOL" --ensure
[ "$("$TOOL" get)" = 'medium off 55 3 3' ] || fail "unexpected defaults: $("$TOOL" get)"
diff <(tr -d '\r' < "$REPO/config/hypr/glass.conf") "$CONF" || fail "glass.conf in the repository is stale"

"$TOOL" blur strong
grep -q 'passes = 3' "$CONF" || fail "blur choice did not reach glass.conf"
if "$TOOL" blur huge 2>/dev/null; then fail "accepted an unknown blur"; fi
[ "$("$TOOL" get)" = 'strong off 55 3 3' ] || fail "blur was not saved"

# A compositor the shader was not written for: refuse, and keep the old choice.
# shellcheck disable=SC2016 # expands in the fake program, not here
printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$*" >> "$CALLS"\n[ "$2" != version ] || printf "{\\"commit\\":\\"other\\"}\\n"\n' > "$TMP/bin/hyprctl"
chmod +x "$TMP/bin/hyprctl"
export HYPRLAND_INSTANCE_SIGNATURE=test
if "$TOOL" dither custom 80 4 1 2>/dev/null; then fail "loaded the shader into an unknown Hyprland"; fi
[ "$("$TOOL" get)" = 'strong off 55 3 3' ] || fail "a refused shader was saved"
grep -q reloadshaders "$CALLS" && fail "touched the shaders of an unknown Hyprland"

# An old "terminal-dither.sh apply" in local.conf respects the off choice.
: > "$CALLS"
"$XDG_CONFIG_HOME/hypr/scripts/terminal-dither.sh" apply
[ ! -s "$CALLS" ] || fail "the old login line turned the dither back on"

# Someone who prepared the shader before the setting existed keeps the effect.
rm "$HYPRVEIL_STATE_HOME/glass"; mkdir -p "$HYPRVEIL_STATE_HOME/terminal-dither"
[ "$("$TOOL" get)" = 'medium default 55 3 3' ] || fail "an existing dither user lost it"

# Earlier names keep their look, and custom values survive another choice.
echo 'light strong' > "$HYPRVEIL_STATE_HOME/glass"
[ "$("$TOOL" get)" = 'light custom 100 4 4' ] || fail "the old strong style changed"
unset HYPRLAND_INSTANCE_SIGNATURE
"$TOOL" dither custom 70 5 0
"$TOOL" dither default
[ "$("$TOOL" get)" = 'light default 70 5 0' ] || fail "custom values were not remembered: $("$TOOL" get)"
for bad in '' '101 3 3' '4 3 3' '50 0 3' '50 9 3' '50 3 9' '50 3' '5x 3 3' '-5 3 3'; do
    # shellcheck disable=SC2086
    if "$TOOL" dither custom $bad 2>/dev/null; then fail "accepted custom values: $bad"; fi
done
echo 'medium custom 50;x 3 3' > "$HYPRVEIL_STATE_HOME/glass"
[ "$("$TOOL" get)" = 'medium custom 55 3 3' ] || fail "damaged custom values were used"

# The shader finds the glass by color and opacity: every copy has to agree.
python3 - "$REPO/config" <<'PY'
import re, sys
from pathlib import Path
config = Path(sys.argv[1])
def find(path, pattern):
    match = re.search(pattern, (config / path).read_text(), re.M)
    assert match, f"{path}: {pattern}"
    return match
shader = "hypr/scripts/terminal-dither.sh"
tint = "".join(f"{int(float(v)):02x}" for v in find(shader, r"glassTint = vec3\(([\d.]+), ([\d.]+), ([\d.]+)\)").groups())
alpha = float(find(shader, r"pixColor\.a - ([\d.]+) / 255").group(1)) / 255
for path, pattern in {
    "hypr/neutrals.conf": r"^\$bg-glass\s*= rgba\((\w{6})ff\)",
    "quickshell/Tokens.qml": r'color glass:\s*"#(\w{6})"',
    "quickshell/Tokens.qml.in": r'color glass:\s*"#(\w{6})"',
    "kitty/kitty.conf": r"^background\s+#(\w{6})",
    "kitty/dither-tonal.conf": r"^background\s+#(\w{6})",
}.items():
    assert find(path, pattern).group(1) == tint, f"glass tint differs in {path}"
for path, pattern in {
    "hypr/tokens.conf": r"^\$glass-alpha = ([\d.]+)",
    "quickshell/Tokens.qml": r"glassAlpha: ([\d.]+)",
    "kitty/kitty.conf": r"^background_opacity\s+([\d.]+)",
    "kitty/dither-tonal.conf": r"^background_opacity\s+([\d.]+)",
}.items():
    assert abs(float(find(path, pattern).group(1)) - alpha) < 1e-6, f"glass opacity differs in {path}"
PY

printf 'OK: blur and dither choices persist, refuse unknown builds and share one glass color\n'
