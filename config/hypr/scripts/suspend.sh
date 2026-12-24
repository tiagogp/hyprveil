#!/usr/bin/env bash
# Suspend, except in a virtual machine: hypervisors such as VMware never wake the
# guest again, which looks like a crash. There it locks the session instead.
set -euo pipefail

if systemd-detect-virt --quiet --vm 2>/dev/null; then
    "$(dirname "${BASH_SOURCE[0]}")/lock.sh"
    notify-send -a Hyprveil "Tela bloqueada" \
        "Máquinas virtuais não acordam da suspensão. Suspenda pelo programa que roda a VM." || true
    exit 0
fi
exec systemctl suspend
