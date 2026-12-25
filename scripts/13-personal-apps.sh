#!/usr/bin/env bash
# Optional: the apps a finished machine should have, Brave in Firefox's place,
# and the graphics driver for the card that is actually there. Nothing here runs
# unless it was chosen, and one failure never stops the others.
set -uo pipefail

REPO="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck disable=SC1091
. "$REPO/scripts/lib/install-common.sh"
LIST="${HYPRVEIL_APPS_LIST:-$REPO/scripts/data/personal-apps.tsv}"
DOCK="$HV_CONFIG_HOME/hypr/scripts/dock-manager.sh"
FAILED=()

usage() { printf 'Usage: ./hyprveil apps [--preview]\nChoose apps, the default browser and the graphics driver to install.\n'; }

# nvidia|nvidia-580|nvidia-470|nvidia-old|amd|intel|none, from `lspci -nn` on
# stdin. A laptop with two chips answers with the one that needs a driver.
graphics() {
    local cards chip
    cards=$(grep -E '\[03(00|02|80)\]' || true)
    case "$cards" in
        *'[10de:'*)
            chip=$(grep -F '[10de:' <<<"$cards" | grep -oE '\b(TU|GA|AD|GB|GV|GP|GM|GK|GF|GT|G)[0-9]{2,3}[A-Z]*\b' | head -1)
            case "$chip" in
                GV*|GP*|GM*) echo nvidia-580 ;;
                GK*) echo nvidia-470 ;;
                TU*|GA*|AD*|GB*|'') echo nvidia ;; # no name yet means newer than the list
                *) echo nvidia-old ;;
            esac ;;
        *'[1002:'*) echo amd ;;
        *'[8086:'*) echo intel ;;
        *) echo none ;;
    esac
}

enable_rpmfusion() {
    local section release url=() release_number
    release_number=$(rpm -E %fedora)
    for section in free nonfree; do
        release="rpmfusion-$section-release"
        rpm -q "$release" >/dev/null 2>&1 \
            || url+=("https://mirrors.rpmfusion.org/$section/fedora/$release-$release_number.noarch.rpm")
    done
    [ "${#url[@]}" -eq 0 ] || hv_root dnf install -y "${url[@]}"
}

install_graphics() {
    local suffix=''
    case "$1" in
        nvidia|nvidia-580|nvidia-470)
            [ "$1" = nvidia ] || suffix="-${1#nvidia-}xx"
            enable_rpmfusion || return 1
            hv_root dnf install -y "akmod-nvidia$suffix" "xorg-x11-drv-nvidia$suffix" \
                "xorg-x11-drv-nvidia$suffix-cuda" libva-nvidia-driver || return 1
            hv_note "Building the NVIDIA module for this kernel; it can take five minutes."
            hv_root akmods --force || return 1
            if mokutil --sb-state 2>/dev/null | grep -i 'enabled' >/dev/null; then
                hv_warn "Secure Boot is on, so the driver will not load until its key is accepted. Run:"
                hv_note "sudo kmodgenca -a; sudo mokutil --import /etc/pki/akmods/certs/public_key.der"
                hv_note "It asks for a password of your choice, and for the same one on the blue screen at the next boot."
            fi ;;
        amd)
            # The driver itself is part of the kernel and Mesa. This adds the video
            # formats Fedora leaves out.
            enable_rpmfusion || return 1
            if rpm -q mesa-va-drivers >/dev/null 2>&1; then
                hv_root dnf swap -y mesa-va-drivers mesa-va-drivers-freeworld
            else
                hv_root dnf install -y --allowerasing mesa-va-drivers-freeworld
            fi ;;
        intel) enable_rpmfusion && hv_root dnf install -y intel-media-driver ;;
    esac
}

install_app() { # kind package repo-file repo-id
    if [ "$1" = flatpak ]; then
        command -v flatpak >/dev/null 2>&1 || hv_root dnf install -y flatpak || return 1
        hv_root flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo || return 1
        hv_root flatpak install -y --noninteractive --system flathub "$2"
        return
    fi
    rpm -q "$2" >/dev/null 2>&1 && return 0
    if ! dnf repolist --enabled 2>/dev/null | awk '{ print $1 }' | grep -Fx "$4" >/dev/null; then
        hv_root dnf config-manager addrepo --from-repofile="$3" || return 1
    fi
    hv_root dnf install -y "$2"
}

default_browser() { # command desktop-id
    local state="$HV_STATE_HOME/setup.conf" apps="$HV_CONFIG_HOME/hypr/apps.conf" kind
    for kind in x-scheme-handler/http x-scheme-handler/https text/html application/xhtml+xml; do
        xdg-mime default "$2" "$kind" || return 1
    done
    # Saved for `setup`, which owns apps.conf, and written there for right now.
    if [ -f "$state" ]; then sed -i "s|^browser=.*|browser=$1|" "$state"; fi
    # shellcheck disable=SC2016 # $browser is Hyprland's variable, not ours
    if [ -f "$apps" ]; then sed -i 's|^\$browser = .*|$browser = '"$1"'|' "$apps"; fi
}

# Only Firefox goes. A plain remove also takes the packages that came along with
# it, some of which unlock encrypted disks. DNF shows the list and asks.
remove_firefox() {
    rpm -q firefox >/dev/null 2>&1 || return 0
    # DNF also reports an error when the answer is no, so look at the result.
    hv_root dnf remove --no-autoremove firefox || true
    if rpm -q firefox >/dev/null 2>&1; then hv_note "Firefox was kept."; return 0; fi
    hv_note "Bookmarks and passwords stay in ~/.mozilla in case you want them back."
}

# Brave takes Firefox's place; the others go to the end while there is room.
update_dock() {
    local pins id
    [ -x "$DOCK" ] || return 0
    if [ "$NO_FIREFOX" -eq 1 ]; then
        mapfile -t pins < <(jq -r '.[].desktop_id' "$HV_STATE_HOME/dock-pins.json" 2>/dev/null \
            | sed 's/^\(org\.mozilla\.\)\?firefox\.desktop$/brave-browser.desktop/')
        [ "${#pins[@]}" -eq 0 ] || "$DOCK" set "${pins[@]}" || true
    fi
    for id in "$@"; do "$DOCK" add "$id" >/dev/null 2>&1 || true; done
}

mode=${1:-}
case "$mode" in
    ''|--preview) ;;
    --graphics) graphics; exit 0 ;; # for the tests
    -h|--help) usage; exit 0 ;;
    *) usage >&2; exit 2 ;;
esac

mapfile -t rows < <(tr -d '\r' < "$LIST" | grep -vE '^(#|$)')
options=()
for row in "${rows[@]}"; do options+=("$(cut -d'|' -f2 <<<"$row")"); done
card=$(lspci -nn 2>/dev/null | graphics)
case "$card" in
    nvidia*|amd|intel) options+=("Graphics driver ($card)") ;;
    none) hv_note "No NVIDIA, AMD or Intel card found; the graphics driver is left out." ;;
esac
[ "$card" != nvidia-old ] || { unset 'options[-1]'; hv_note "This NVIDIA card is too old for a supported driver; the one in Fedora stays."; }
options+=("Make Brave the default browser" "Remove Firefox")

if [ "$mode" = --preview ]; then
    printf '%s\n' "${options[@]}"
    printf 'Choose and install: ./hyprveil apps\n'
    exit 0
fi
[ "$(id -u)" -ne 0 ] || { hv_bad "Run this from your own account; it asks for sudo when needed."; exit 1; }
ui_is_interactive || { hv_bad "This needs a terminal, because it asks what to install."; exit 1; }

chosen=$(select_multiple "What should this machine have?" "${options[@]}") || exit 0
[ -n "$chosen" ] || { hv_note "Nothing chosen."; exit 0; }
has() { grep -Fx "$1" <<<"$chosen" >/dev/null; }

# A desktop left without a browser is worse than one with two.
NO_FIREFOX=0
new_pins=()
hv_section "Apps"
for row in "${rows[@]}"; do
    IFS='|' read -r kind label package repo_file repo_id desktop <<<"$row"
    has "$label" || continue
    if install_app "$kind" "$package" "$repo_file" "$repo_id"; then
        hv_ok "$label"
        new_pins+=("$desktop")
    else
        hv_bad "$label could not be installed."
        FAILED+=("$label")
    fi
done
if has "Make Brave the default browser"; then
    if ! command -v brave-browser >/dev/null 2>&1; then FAILED+=("default browser (Brave is not installed)")
    elif default_browser brave-browser brave-browser.desktop; then hv_ok "Brave opens links now."
    else FAILED+=("default browser"); fi
fi
if has "Remove Firefox"; then
    if ! command -v brave-browser >/dev/null 2>&1; then
        hv_warn "Firefox was kept, because Brave is not installed."
        FAILED+=("remove Firefox")
    else
        remove_firefox
        rpm -q firefox >/dev/null 2>&1 || NO_FIREFOX=1
    fi
fi
update_dock "${new_pins[@]}"
if has "Graphics driver ($card)"; then
    hv_section "Graphics driver" "$card"
    if install_graphics "$card"; then hv_ok "Graphics driver ready; restart to use it."
    else hv_bad "The graphics driver could not be installed; the current one stays."; FAILED+=("graphics driver"); fi
fi

if [ "${#FAILED[@]}" -gt 0 ]; then
    hv_warn "Not finished: $(IFS=,; printf '%s' "${FAILED[*]}")"
    exit 1
fi
hv_ok "Everything chosen is ready."
