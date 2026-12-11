#!/usr/bin/env bash
set -euo pipefail
REPO="$(cd "$(dirname "$0")/.." && pwd)"
TMP=$(mktemp -d "${TMPDIR:-/tmp}/hyprveil-bluetooth.XXXXXX")
trap 'rm -rf "$TMP"' EXIT
mkdir "$TMP/bin"
cat > "$TMP/bin/blueman-manager" <<'MOCK'
#!/bin/sh
printf '%s\n' "$#" > "$HYPRVEIL_TEST_CALL"
exit "${HYPRVEIL_TEST_STATUS:-0}"
MOCK
chmod +x "$TMP/bin/blueman-manager"
export HYPRVEIL_TEST_CALL="$TMP/call"
PATH="$TMP/bin:$PATH" "$REPO/config/hypr/scripts/bluetooth-tools.sh" manager
[ "$(cat "$TMP/call")" = 0 ] || { printf 'FAIL: unsupported manager CLI arguments\n' >&2; exit 1; }
rm "$TMP/call"
for arg in 'pair' '--device=AA:BB:CC:DD:EE:FF' 'manager;touch unsafe'; do
    status=0
    PATH="$TMP/bin:$PATH" "$REPO/config/hypr/scripts/bluetooth-tools.sh" "$arg" 2>/dev/null || status=$?
    [ "$status" = 2 ] && [ ! -e "$TMP/call" ] || exit 1
done
status=0
PATH="$TMP/bin:$PATH" "$REPO/config/hypr/scripts/bluetooth-tools.sh" manager extra 2>/dev/null || status=$?
[ "$status" = 2 ] || exit 1
status=0
PATH="$TMP/bin" HYPRVEIL_TEST_STATUS=9 /bin/bash "$REPO/config/hypr/scripts/bluetooth-tools.sh" manager || status=$?
[ "$status" = 9 ] || exit 1
rm "$TMP/bin/blueman-manager"
status=0
PATH="$TMP/bin" /bin/bash "$REPO/config/hypr/scripts/bluetooth-tools.sh" manager 2>/dev/null || status=$?
[ "$status" = 127 ] || exit 1
printf 'OK: Bluetooth manager launches without invented flags, rejects unsafe/extra arguments and propagates failure\n'
