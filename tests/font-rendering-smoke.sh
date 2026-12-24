#!/usr/bin/env bash
# Font rendering: isolated HOME, fake session tools, no compositor needed.
set -euo pipefail

REPO="$(cd "$(dirname "$0")/.." && pwd)"
TMP=$(mktemp -d "${TMPDIR:-/tmp}/hyprveil-fonts.XXXXXX")
trap 'rm -rf "$TMP"' EXIT
export HOME="$TMP/home" XDG_CONFIG_HOME="$TMP/config" XDG_DATA_HOME="$TMP/data"
export HYPRVEIL_STATE_HOME="$TMP/state" CALLS="$TMP/calls" PATH="$TMP/bin:$PATH" DISPLAY=:99
unset HYPRVEIL_CONFIG_HOME HYPRLAND_INSTANCE_SIGNATURE
mkdir -p "$HOME" "$XDG_CONFIG_HOME" "$TMP/bin" "$XDG_DATA_HOME/flatpak/overrides"
cp -a "$REPO"/config/{hypr,fontconfig,gtk-3.0,gtk-4.0} "$XDG_CONFIG_HOME/"
TOOL="$XDG_CONFIG_HOME/hypr/scripts/font-rendering.sh"

fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }
has() { grep -qF -- "$1" "$2" || fail "$3"; }

for name in gsettings flatpak dbus-update-activation-environment; do
    # shellcheck disable=SC2016 # expands in the fake program, not here
    printf '#!/usr/bin/env bash\nprintf "%%s %%s\\n" "%s" "$*" >> "$CALLS"\n' "$name" > "$TMP/bin/$name"
done
cat > "$TMP/bin/hyprctl" <<'FAKE'
#!/usr/bin/env bash
printf 'hyprctl %s\n' "$*" >> "$CALLS"
[ "$1" != monitors ] || printf '[{"scale":1.00},{"scale":1.50}]\n'
FAKE
# shellcheck disable=SC2016 # expands in the fake program, not here
printf '#!/usr/bin/env bash\ncat >> "$CALLS"\n' > "$TMP/bin/xrdb"
chmod +x "$TMP/bin/"*

"$TOOL" --ensure >/dev/null
[ "$("$TOOL" get)" = smooth ] || fail "the default is not smooth"
# The repository ships exactly what the tool writes, so a bare copy also works.
diff <(tr -d '\r' < "$REPO/config/fontconfig/rendering.conf") "$XDG_CONFIG_HOME/fontconfig/rendering.conf" \
    || fail "rendering.conf in the repository is stale"
diff <(tr -d '\r' < "$REPO/config/hypr/font-rendering.conf") "$XDG_CONFIG_HOME/hypr/font-rendering.conf" \
    || fail "font-rendering.conf in the repository is stale"
grep -q xrdb "$CALLS" && fail "touched X resources outside a session"

export HYPRLAND_INSTANCE_SIGNATURE=test
: > "$CALLS"
"$TOOL" apply
has 'Xft.dpi: 144' "$CALLS" "X11 apps did not get the monitor scale"
has 'font-antialiasing grayscale' "$CALLS" "GTK did not get grayscale"

"$TOOL" sharp >/dev/null
has '<const>rgb</const>' "$XDG_CONFIG_HOME/fontconfig/rendering.conf" "sharp is not subpixel"
has 'gtk-xft-rgba = rgb' "$XDG_CONFIG_HOME/gtk-3.0/settings.ini" "GTK file disagrees with fontconfig"
grep -q darkening "$XDG_CONFIG_HOME/hypr/font-rendering.conf" && fail "sharp kept stem darkening"
"$TOOL" --ensure >/dev/null
[ "$("$TOOL" get)" = sharp ] || fail "an update forgot the choice"
printf 'nonsense\n' > "$HYPRVEIL_STATE_HOME/font-rendering"
[ "$("$TOOL" get)" = smooth ] || fail "an invalid state did not fall back"

if command -v fc-match >/dev/null 2>&1; then
    "$TOOL" smooth >/dev/null
    [ "$(fc-match -f '%{rgba}' sans-serif)" = 5 ] || fail "fontconfig does not read the choice"
fi

OVERRIDE="$XDG_DATA_HOME/flatpak/overrides/global"
printf '[Context]\nfilesystems=home;xdg-config/fontconfig:ro;\n\n[Environment]\nMINE=1\nFREETYPE_PROPERTIES=x\n' > "$OVERRIDE"
"$TOOL" --remove
has 'filesystems=home;' "$OVERRIDE" "uninstall dropped someone else's permission"
has 'MINE=1' "$OVERRIDE" "uninstall dropped someone else's variable"
grep -q 'fontconfig\|FREETYPE' "$OVERRIDE" && fail "uninstall left the override"
[ ! -e "$XDG_CONFIG_HOME/environment.d/60-hyprveil-fonts.conf" ] || fail "uninstall left the environment file"

printf 'OK: one font choice reaches fontconfig, GTK, X11, Flatpak and FreeType\n'
