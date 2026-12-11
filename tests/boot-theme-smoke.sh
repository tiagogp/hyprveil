#!/usr/bin/env bash
# Exercise the transaction library against a disposable filesystem and commands.
# Never invokes sudo, host dracut, the host bootloader, or system installation.
set -euo pipefail
REPO="$(cd "$(dirname "$0")/.." && pwd)"
exec python3 "$REPO/tests/boot-installer-smoke.py"
