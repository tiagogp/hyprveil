#!/usr/bin/env bash
# Settings window writes: isolated HOME and a fake hyprctl, no session needed.
set -euo pipefail

REPO="$(cd "$(dirname "$0")/.." && pwd)"
TMP=$(mktemp -d "${TMPDIR:-/tmp}/hyprveil-hypr-settings.XXXXXX")
trap 'rm -rf "$TMP"' EXIT
export HOME="$TMP/home" XDG_CONFIG_HOME="$TMP/config" HYPRVEIL_STATE_HOME="$TMP/state"
export HYPRVEIL_SYSFS_ROOT="$TMP/sys" HYPRCTL_LOG="$TMP/hyprctl.log"
export PATH="$TMP/bin:$PATH"
mkdir -p "$HOME" "$XDG_CONFIG_HOME/hypr" "$TMP/bin"
TOOL="$REPO/config/hypr/scripts/hypr-settings.sh"
LOCAL="$XDG_CONFIG_HOME/hypr/local.conf"

fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }

cat > "$TMP/bin/hyprctl" <<'FAKE'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$HYPRCTL_LOG"
case "$1" in
    monitors) printf '%s\n' '[{"name":"DP-1","disabled":false,"width":2560,"height":1440,"refreshRate":143.998,"x":0,"y":0,"scale":1.25,"transform":0,"focused":true}]' ;;
    *) printf 'ok\n' ;;
esac
FAKE
# hypridle is never restarted by the test, whatever the host is running.
printf '#!/usr/bin/env bash\nexit 1\n' > "$TMP/bin/pgrep"
chmod +x "$TMP/bin/hyprctl" "$TMP/bin/pgrep"

cat > "$LOCAL" <<'CONF'
# Machine-local overrides
input {
    kb_layout = de
}

monitor = OLD-1, preferred, auto, 1

env = QT_QUICK_BACKEND,software
device {
    name = my-mouse
    sensitivity = 0.5
}
CONF

export HYPRVEIL_KEYBOARD_FILE="$TMP/00-keyboard.conf"
"$TOOL" get | jq -e '.kb_layout == "us" and .idle_lock == 600' >/dev/null || fail "defaults"
printf 'Section "InputClass"\n        Option "XkbLayout" "br"\n        Option "XkbVariant" "abnt2"\nEndSection\n' > "$HYPRVEIL_KEYBOARD_FILE"
"$TOOL" get | jq -e '.kb_layout == "br" and .kb_variant == "abnt2"' >/dev/null || fail "the system's keyboard is ignored"
"$TOOL" ensure
"$TOOL" set kb_layout us
"$TOOL" ensure
"$TOOL" get | jq -e '.kb_layout == "us"' >/dev/null || fail "ensure replaced a saved layout"
"$TOOL" set kb_layout br kb_variant abnt2 repeat_rate 40 natural_scroll false
"$TOOL" get | jq -e '.kb_layout == "br" and .repeat_rate == 40 and .natural_scroll == false' >/dev/null \
    || fail "saved input values are not read back"
grep -q 'kb_layout = br' "$LOCAL" || fail "layout not written"
grep -q 'kb_layout = de' "$LOCAL" && fail "old input block kept"
grep -q 'env = QT_QUICK_BACKEND,software' "$LOCAL" || fail "hand-written env line lost"
grep -q 'name = my-mouse' "$LOCAL" || fail "hand-written device block lost"

# Writing twice must not grow or reorder the file.
first=$(cat "$LOCAL")
"$TOOL" set repeat_rate 40
[ "$first" = "$(cat "$LOCAL")" ] || fail "rewriting local.conf is not stable"

for bad in 'repeat_rate 0' 'kb_layout us;exec' 'sensitivity 5' 'unknown 1' 'idle_lock -1'; do
    # shellcheck disable=SC2086 # key and value are two arguments
    if "$TOOL" set repeat_delay 300 $bad 2>/dev/null; then fail "accepted: $bad"; fi
done
"$TOOL" get | jq -e '.repeat_delay == 600' >/dev/null || fail "a rejected set was partly saved"

"$TOOL" set idle_screensaver 120
grep -q 'on-timeout = ~/.config/hypr/scripts/screensaver.sh open' "$XDG_CONFIG_HOME/hypr/hypridle.conf" || fail "resting screen not written"
"$TOOL" set idle_screensaver 900 idle_lock 600
grep -q 'screensaver.sh' "$XDG_CONFIG_HOME/hypr/hypridle.conf" && fail "a resting screen later than the lock has a listener"
"$TOOL" set idle_lock 0 idle_dpms 1200
grep -q 'timeout = 1200' "$XDG_CONFIG_HOME/hypr/hypridle.conf" || fail "idle timer not written"
grep -q 'on-timeout = ~/.config/hypr/scripts/lock.sh' "$XDG_CONFIG_HOME/hypr/hypridle.conf" \
    && fail "a disabled idle lock still has a listener"

"$TOOL" monitor DP-1 2560x1440@144 0x0 1.25 0
grep -q 'keyword monitor DP-1,2560x1440@144,0x0,1.25,transform,0' "$HYPRCTL_LOG" || fail "preview not sent"
[ ! -e "$HYPRVEIL_STATE_HOME/monitors.tsv" ] || fail "a preview was saved before confirmation"
if "$TOOL" monitor DP-1 disable 2>/dev/null; then fail "the only display could be turned off"; fi
"$TOOL" monitors-save
grep -q 'monitor = DP-1, 2560x1440@144, 0x0, 1.25' "$LOCAL" || fail "confirmed display not saved"
grep -q 'QT_QUICK_BACKEND' "$LOCAL" || fail "saving a display lost hand-written lines"

printf 'OK: input, idle and display choices persist, reject bad values and keep hand-written lines\n'
