#!/usr/bin/env bash
# Optional system-level exception: Plymouth only, on conventional Fedora GRUB.
set -euo pipefail
REPO="$(cd "$(dirname "$0")/.." && pwd)"
usage() {
    cat <<'HELP'
Usage: ./hyprveil boot [--preview | --install | --restore | --status]
  --preview  Read-only preflight and plan (default).
  --install  Install the theme and rebuild only the running/default kernel.
  --restore  Restore verified original initramfs/config without rebuilding.
  --status   Show selected theme and transaction markers.
Installation/restoration require root. No automatic sudo or reboot.
Supported: conventional Fedora 43/44, GRUB + BLS + separate initramfs.
Atomic/OSTree/bootc, UKI and systemd-boot are refused.
HELP
}
[ "$#" -le 1 ] || { usage >&2; exit 2; }
mode=${1:---preview}
case "$mode" in --help|-h) usage; exit 0 ;; --preview|--install|--restore|--status) ;; *) usage >&2; exit 2 ;; esac
# Never honor user PATH, XDG/HYPRVEIL roots or DRACUT_* arguments for a privileged
# boot operation. Tests exercise the functions directly in a temporary fixture.
export PATH=/usr/sbin:/usr/bin:/sbin:/bin
if [ "$mode" = --install ] || [ "$mode" = --restore ]; then
    [ "$EUID" -eq 0 ] || { printf 'Run this explicit operation with sudo.\n' >&2; exit 1; }
    # Always enter the privileged library with a clean environment. No
    # caller-controlled marker can skip this boundary or redirect the root.
    # The positional parameters belong to the inner bash command.
    # shellcheck disable=SC2016
    exec env -i PATH="$PATH" HOME=/root LANG=C TERM="${TERM:-dumb}" \
        /bin/bash -c '
            set -euo pipefail
            umask 077
            source "$1"
            boot_configure / "$2"
            case "$3" in
                --install) boot_install ;;
                --restore) boot_restore ;;
                *) exit 2 ;;
            esac
        ' hyprveil-boot "$REPO/scripts/lib/boot-theme.sh" "$REPO" "$mode"
fi
# shellcheck source=scripts/lib/boot-theme.sh
. "$REPO/scripts/lib/boot-theme.sh"
boot_configure / "$REPO"
case "$mode" in
    --preview) boot_preview ;;
    --install) boot_install ;;
    --restore) boot_restore ;;
    --status) boot_status ;;
esac
