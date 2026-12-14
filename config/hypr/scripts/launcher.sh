#!/usr/bin/env bash
# Native Spotlight-style search, with a bounded Rofi fallback if the shell died.
set -uo pipefail
qs_bin=${HYPRVEIL_QS_BIN:-qs}
rofi_bin=${HYPRVEIL_ROFI_BIN:-rofi}
qs_config="${HYPRVEIL_CONFIG_HOME:-${XDG_CONFIG_HOME:-$HOME/.config}}/quickshell/shell.qml"
if command -v "$qs_bin" >/dev/null 2>&1; then
    state=$(QS_CONFIG_PATH="$qs_config" timeout 2 env -u QS_CONFIG_NAME -u QS_MANIFEST \
        "$qs_bin" ipc call launcher toggle 2>/dev/null) || state=
    case "$state" in open|closed) exit 0 ;; esac
fi
if command -v "$rofi_bin" >/dev/null 2>&1; then
    exec "$rofi_bin" -show drun
fi
printf 'Hyprveil: search is unavailable (Quickshell and Rofi did not respond).\n' >&2
exit 1
