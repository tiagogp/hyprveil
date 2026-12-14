#!/usr/bin/env bash
# Exercise additive settings migration and partial patches in isolated state.
set -euo pipefail

REPO="$(cd "$(dirname "$0")/.." && pwd)"
TMP=$(mktemp -d "${TMPDIR:-/tmp}/hyprveil-settings.XXXXXX")
trap 'rm -rf "$TMP"' EXIT
export HYPRVEIL_STATE_HOME="$TMP/state"
STORE="$REPO/config/hypr/scripts/settings-store.sh"

fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }

"$STORE" get | jq -e '.bar.layout == "islands"' >/dev/null \
    || fail "first-run bar layout is not islands"

# A v1 settings file predating the new bar choice keeps its other preferences.
cat > "$HYPRVEIL_STATE_HOME/settings.json" <<'JSON'
{"version":1,"bar":{"workspacesMode":"fixed"},"dock":{"autohide":true},"accent":{"provider":"matugen"},"monitors":{"DP-2":{"dockAutohide":true}},"scenes":{"profiles":{"work":{"dock":{"autohide":true}}},"previous":null}}
JSON
"$STORE" get | jq -e '
    .bar.layout == "islands" and .bar.workspacesMode == "fixed"
    and .dock.autohide and .accent.provider == "matugen"
    and .monitors["DP-2"].dockAutohide
    and .scenes.profiles.work.dock.autohide' >/dev/null \
    || fail "adding bar.layout reset existing preferences"

"$STORE" set '{"bar":{"layout":"continuous"}}'
"$STORE" set '{"modules":{"calmMode":true}}'
"$STORE" get | jq -e '
    .bar.layout == "continuous" and .bar.workspacesMode == "fixed"
    and .dock.autohide and .accent.provider == "matugen"
    and .modules.calmMode' >/dev/null \
    || fail "a partial patch or reload reset the saved bar layout"

before=$(cat "$HYPRVEIL_STATE_HOME/settings.json")
if "$STORE" set '{"bar":{"layout":"unsupported"}}' 2>/dev/null; then
    fail "invalid bar layout was accepted"
fi
[ "$before" = "$(cat "$HYPRVEIL_STATE_HOME/settings.json")" ] \
    || fail "a rejected patch changed the settings file"

if "$STORE" set '{"bar":null}' 2>/dev/null; then
    fail "a patch that erases the bar settings was accepted"
fi
[ "$before" = "$(cat "$HYPRVEIL_STATE_HOME/settings.json")" ] \
    || fail "a malformed bar patch changed unrelated settings"

"$STORE" set '{"bar":{"layout":"islands"}}'
"$STORE" get | jq -e '.bar.layout == "islands" and .modules.calmMode' >/dev/null \
    || fail "switching back to islands lost an unrelated preference"

# Independent writers must merge under the same lock, rather than replacing
# unrelated keys with defaults read before the other writer finished.
"$STORE" set '{"bar":{"layout":"continuous"}}' &
first=$!
"$STORE" set '{"dock":{"autohide":false}}' &
second=$!
wait "$first"
wait "$second"
"$STORE" get | jq -e '.bar.layout == "continuous" and (.dock.autohide | not)
    and .modules.calmMode' >/dev/null \
    || fail "concurrent writers lost a preference"

"$STORE" get | jq -e '.lock.wallpaperPath == ""' >/dev/null \
    || fail "lock wallpaper default no longer follows desktop"
"$STORE" set '{"lock":{"wallpaperPath":"/tmp/Ateliê image.png"}}'
"$STORE" set '{"bar":{"layout":"islands"}}'
"$STORE" get | jq -e '.lock.wallpaperPath == "/tmp/Ateliê image.png" and .bar.layout == "islands"' >/dev/null \
    || fail "an unrelated setting lost the custom lock wallpaper"
before=$(cat "$HYPRVEIL_STATE_HOME/settings.json")
for patch in '{"lock":null}' '{"lock":{"wallpaperPath":12}}' '{"lock":{"wallpaperPath":"relative.png"}}' '{"lock":{"wallpaperPath":"/tmp/a\nb"}}'; do
    if "$STORE" set "$patch" 2>/dev/null; then fail "invalid lock wallpaper patch was accepted: $patch"; fi
    [ "$before" = "$(cat "$HYPRVEIL_STATE_HOME/settings.json")" ] || fail "invalid lock patch mutated settings"
done
"$STORE" set '{"lock":{"wallpaperPath":""}}'
"$STORE" get | jq -e '.lock.wallpaperPath == ""' >/dev/null || fail "lock wallpaper reset failed"
for legacy in 'null' '"old"' '{"wallpaperPath":12}'; do
    jq --argjson lock "$legacy" '.lock = $lock' "$HYPRVEIL_STATE_HOME/settings.json" > "$TMP/legacy.json"
    mv "$TMP/legacy.json" "$HYPRVEIL_STATE_HOME/settings.json"
    "$STORE" get | jq -e '.lock.wallpaperPath == "" and .bar.layout == "islands"' >/dev/null \
        || fail "legacy malformed lock settings were not normalized"
done
printf 'Settings smoke tests passed.\n'
