#!/usr/bin/env bash
# Safe mocks only: never contact the host compositor or display a launcher.
set -euo pipefail
REPO="$(cd "$(dirname "$0")/.." && pwd)"
TMP=$(mktemp -d "${TMPDIR:-/tmp}/hyprveil-session.XXXXXX")
trap 'rm -rf "$TMP"' EXIT
fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }
export XDG_RUNTIME_DIR="$TMP/runtime" HYPRVEIL_STATE_HOME="$TMP/state"
export HYPRLAND_INSTANCE_SIGNATURE=isolated-test-session
mkdir -p "$XDG_RUNTIME_DIR" "$HYPRVEIL_STATE_HOME"
INTRO="$REPO/config/hypr/scripts/session-intro.sh"
[ "$("$INTRO")" = welcome ] || fail "first session did not introduce itself"
[ -z "$("$INTRO")" ] || fail "hot reload repeated the introduction"
export HYPRLAND_INSTANCE_SIGNATURE=next-test-session
[ "$("$INTRO")" = welcome ] || fail "a new compositor session did not introduce itself"
export HYPRLAND_INSTANCE_SIGNATURE=reduced-test-session
printf reduced > "$HYPRVEIL_STATE_HOME/motion-profile"
[ -z "$("$INTRO")" ] || fail "reduced motion still showed an introduction"
rm "$HYPRVEIL_STATE_HOME/motion-profile"
[ -z "$("$INTRO")" ] || fail "reduced introduction repeated after a reload"
[ -z "$(XDG_RUNTIME_DIR='' "$INTRO")" ] || fail "introduction wrote state without a runtime directory"
# Stress fresh claims instead of depending on one lucky two-process race.
# An introduction is allowed exactly once even on runners with a broken
# concurrent mkdir exit status; flock must serialize the marker creation.
for round in {1..10}; do
    export HYPRLAND_INSTANCE_SIGNATURE="concurrent-test-session-$round"
    pids=()
    for worker in {1..8}; do
        "$INTRO" > "$TMP/concurrent-$round-$worker" &
        pids+=("$!")
    done
    for pid in "${pids[@]}"; do wait "$pid"; done
    output=$(cat "$TMP/concurrent-$round-"*)
    [ "$output" = welcome ] || fail "concurrent round $round expected one introduction, got: $output"
    [ -z "$("$INTRO")" ] || fail "hot reload repeated after concurrent round $round"
done
printf 'OK: session introduction is once per compositor, reduced-motion aware and atomic\n'

export HYPRVEIL_QS_BIN="$TMP/qs" HYPRVEIL_ROFI_BIN="$TMP/rofi"
LAUNCHER="$REPO/config/hypr/scripts/launcher.sh"
printf '#!/usr/bin/env bash\nprintf ROFI_RAN\n' > "$HYPRVEIL_ROFI_BIN"
chmod +x "$HYPRVEIL_ROFI_BIN"
for response in open closed; do
    printf '#!/usr/bin/env bash\nprintf %s\n' "$response" > "$HYPRVEIL_QS_BIN"
    chmod +x "$HYPRVEIL_QS_BIN"
    [ -z "$("$LAUNCHER")" ] || fail "native launcher $response stacked a fallback"
done
printf '#!/usr/bin/env bash\nprintf unexpected\n' > "$HYPRVEIL_QS_BIN"
[ "$("$LAUNCHER")" = ROFI_RAN ] || fail "unconfirmed launcher did not fall back"
rm "$HYPRVEIL_QS_BIN"
[ "$("$LAUNCHER")" = ROFI_RAN ] || fail "missing native launcher did not fall back"
printf '#!/usr/bin/env bash\nsleep 30\n' > "$HYPRVEIL_QS_BIN"
chmod +x "$HYPRVEIL_QS_BIN"
start=$(date +%s)
[ "$("$LAUNCHER")" = ROFI_RAN ] || fail "hung launcher did not fall back"
[ "$(( $(date +%s) - start ))" -lt 7 ] || fail "launcher fallback exceeded its time budget"
rm "$HYPRVEIL_QS_BIN" "$HYPRVEIL_ROFI_BIN"
if "$LAUNCHER" 2>/dev/null; then fail "missing launchers reported success"; fi
printf 'OK: launcher native open/close, missing, invalid, hung and absent fallback paths\n'
