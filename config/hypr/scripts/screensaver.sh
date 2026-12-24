#!/usr/bin/env bash
# Show or hide the resting screen. hypridle calls this; it is decoration, so a
# missing shell is not an error. Locking is lock.sh's job and never waits here.
set -uo pipefail
case "${1:-}" in
    open|close) ;;
    *) printf 'Usage: screensaver.sh open|close\n' >&2; exit 2 ;;
esac
config="${HYPRVEIL_CONFIG_HOME:-${XDG_CONFIG_HOME:-$HOME/.config}}/quickshell/shell.qml"
QS_CONFIG_PATH="$config" timeout 5 env -u QS_CONFIG_NAME -u QS_MANIFEST \
    "${HYPRVEIL_QS_BIN:-qs}" ipc call screensaver "$1" >/dev/null 2>&1 || true
