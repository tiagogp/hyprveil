#!/usr/bin/env bash
# Stage 1: Fedora-aware Hyprland core installation.
set -euo pipefail

REPO="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck disable=SC1091
. "$REPO/scripts/lib/install-common.sh"

hv_section "Stage 1: Fedora and repository detection"
hv_load_fedora
hv_check_supported_release || true
hv_show_enabled_repos

# Official Fedora repositories always win. The Hyprland COPR is offered only
# for individual required packages that the enabled official repos do not have.
STAGE_FAIL=0
hv_install_group required "Hyprland 0.56 compositor" "$HV_HYPRLAND_COPR" \
    "hyprland-$HV_HYPRLAND_SERIES.*" || STAGE_FAIL=1

hv_install_group optional "Hyprland development headers" "$HV_HYPRLAND_COPR" \
    "hyprland-devel-$HV_HYPRLAND_SERIES.*"

hv_install_group required "core desktop utilities" - \
    kitty mate-polkit xdg-desktop-portal-gtk qt5-qtwayland qt6-qtwayland || STAGE_FAIL=1
hv_install_group required "Hyprland desktop portal and dialogs" "$HV_HYPRLAND_COPR" \
    xdg-desktop-portal-hyprland hyprland-guiutils || STAGE_FAIL=1

echo
hv_ok "Stage 1 complete. Package choices were recorded in $HV_SOURCE_LOG"
exit "$STAGE_FAIL"
