#!/usr/bin/env bash
# Modern Blueman manages its authentication agent through D-Bus on demand.
set -euo pipefail
if [ "$#" -ne 1 ] || [ "$1" != manager ]; then
    printf 'Usage: bluetooth-tools.sh manager\n' >&2
    exit 2
fi
if ! command -v blueman-manager >/dev/null 2>&1; then
    printf 'Install blueman to manage Bluetooth pairing.\n' >&2
    exit 127
fi
exec blueman-manager
