#!/usr/bin/env bash
# The capability doctor: one script, two callers.
#
# Run directly (`doctor.sh`) it is Silere's check.sh idea — a human-readable
# report of every OPTIONAL integration Hyprveil can use, what state it is in,
# and the one command that would fix it. Run as `doctor.sh --json` it is the
# same data for Services/Capabilities.qml's "Sistema > Integrações" panel, so
# the script stays the single source of truth for what "available" means
# rather than the shell re-implementing each probe in QML.
#
# A missing OPTIONAL dependency is not a failure — the exit code only reflects
# whether the report itself could be produced, matching this file's job
# (report state), not install.sh's (make state correct).
set -uo pipefail

have() { command -v "$1" >/dev/null 2>&1; }
# The pairing agent and network-tools.py talk to D-Bus through PyGObject.
have_gi() { have python3 && python3 -c "from gi.repository import Gio" >/dev/null 2>&1; }

# Never wait indefinitely for a driver or D-Bus service. NameHasOwner is a
# read-only lookup and does not start an absent system service.
bounded() { have timeout && timeout 3 "$@"; }
bus_owned() {
    have gdbus && bounded gdbus call --system \
        --dest org.freedesktop.DBus --object-path /org/freedesktop/DBus \
        --method org.freedesktop.DBus.NameHasOwner "$1" 2>/dev/null \
        | grep -F 'true' >/dev/null
}

# id|label|available(0/1)|degraded(0/1)|hint
checks=()

add() {
    checks+=("$1|$2|$3|$4|$5")
}

# --- Backlight -------------------------------------------------------------
if have brightnessctl; then
    shopt -s nullglob
    backlights=("${HYPRVEIL_SYSFS_ROOT:-/sys}"/class/backlight/*)
    if [ "${#backlights[@]}" -gt 0 ]; then
        add backlight "Brilho da tela interna" 1 0 ""
    else
        add backlight "Brilho da tela interna" 0 0 "Nenhuma tela interna com brilho ajustável — normal em computador de mesa"
    fi
else
    add backlight "Brilho da tela interna" 0 0 "sudo dnf install brightnessctl"
fi

# --- DDC (external monitor brightness) -------------------------------------
if have ddcutil; then
    if bounded ddcutil detect --brief >/dev/null 2>&1; then
        add ddc "Brilho do monitor externo (DDC)" 1 0 ""
    else
        add ddc "Brilho do monitor externo (DDC)" 0 0 "Nenhum monitor respondeu — confira se o módulo i2c-dev está carregado"
    fi
else
    add ddc "Brilho do monitor externo (DDC)" 0 0 "sudo dnf install ddcutil (e carregue o módulo i2c-dev)"
fi

# --- Connectivity ----------------------------------------------------------
if ! have nmcli; then
    add wifi "Wi-Fi" 0 0 "sudo dnf install NetworkManager"
elif ! bus_owned org.freedesktop.NetworkManager; then
    add wifi "Wi-Fi" 0 1 "O NetworkManager não está rodando; confira qual gerenciador de rede você usa antes de iniciá-lo"
elif ! bounded nmcli -t -f TYPE device status 2>/dev/null | grep -Fx wifi >/dev/null; then
    add wifi "Wi-Fi" 0 0 "Nenhum adaptador Wi-Fi encontrado; confira driver, rfkill e hardware"
elif ! have_gi; then
    add wifi "Wi-Fi" 1 1 "sudo dnf install python3-gobject para redes ocultas e detalhes da conexão"
else
    add wifi "Wi-Fi" 1 0 ""
fi

if ! have bluetoothctl; then
    add bluetooth "Bluetooth" 0 0 "sudo dnf install bluez"
elif ! bus_owned org.bluez; then
    add bluetooth "Bluetooth" 0 1 "O serviço de Bluetooth não está rodando; confira o bluetooth.service"
elif [ -z "$(bounded bluetoothctl list 2>/dev/null)" ]; then
    add bluetooth "Bluetooth" 0 0 "Nenhum adaptador Bluetooth encontrado; confira driver, rfkill e hardware"
elif ! have_gi; then
    add bluetooth "Bluetooth" 1 1 "sudo dnf install python3-gobject para parear com código"
else
    add bluetooth "Bluetooth" 1 0 ""
fi

# --- Night light -------------------------------------------------------------
if have hyprsunset; then
    add nightlight "Luz noturna" 1 0 ""
else
    add nightlight "Luz noturna" 0 0 "sudo dnf install hyprsunset"
fi

# --- Power profiles ------------------------------------------------------
if have powerprofilesctl; then
    add powerprofiles "Perfis de energia" 1 0 ""
else
    add powerprofiles "Perfis de energia" 0 0 "sudo dnf install power-profiles-daemon"
fi

# --- Clipboard -----------------------------------------------------------
if have cliphist && have wl-copy; then
    add clipboard "Histórico da área de transferência" 1 0 ""
elif have wl-copy; then
    add clipboard "Histórico da área de transferência" 0 1 "sudo dnf install cliphist (o wl-clipboard já está instalado)"
else
    add clipboard "Histórico da área de transferência" 0 0 "sudo dnf install cliphist wl-clipboard"
fi

# --- Screenshot / OCR ------------------------------------------------------
if have grim && have slurp; then
    add screenshot "Captura de tela" 1 0 ""
else
    add screenshot "Captura de tela" 0 0 "sudo dnf install grim slurp"
fi
if have tesseract; then
    add ocr "Texto a partir da captura (OCR)" 1 0 ""
else
    add ocr "Texto a partir da captura (OCR)" 0 0 "sudo dnf install tesseract"
fi

# --- Wallpaper-derived accent (Matugen, optional alternative provider) -----
if have matugen; then
    add matugen "Matugen (cor alternativa)" 1 0 ""
else
    add matugen "Matugen (cor alternativa)" 0 0 "cargo install matugen — opcional; o cálculo de cor do Hyprveil já funciona sozinho"
fi

# --- Eventos do calendário (EDS) --------------------------------------------------
if have gdbus && bounded gdbus call --session \
        --dest org.gnome.evolution.dataserver.Calendar8 \
        --object-path /org/gnome/evolution/dataserver/CalendarFactory \
        --method org.freedesktop.DBus.Peer.Ping >/dev/null 2>&1; then
    add calendar-events "Eventos do calendário (EDS)" 1 0 ""
else
    add calendar-events "Eventos do calendário (EDS)" 0 0 "sudo dnf install evolution-data-server e adicione uma conta no gnome-online-accounts"
fi

# --- Notification backend ---------------------------------------------------
if pgrep -x quickshell >/dev/null 2>&1 || pgrep -x qs >/dev/null 2>&1; then
    add notifications "Notificações" 1 0 ""
else
    add notifications "Notificações" 0 0 "$HOME/.config/hypr/scripts/notification-daemon.sh start"
fi

emit_text() {
    local id label available degraded hint status
    printf 'Hyprveil doctor — optional integrations\n\n'
    for row in "${checks[@]}"; do
        IFS='|' read -r id label available degraded hint <<<"$row"
        if [ "$available" = 1 ]; then status="available"
        elif [ "$degraded" = 1 ]; then status="degraded"
        else status="missing"; fi
        printf '[%-9s] %s\n' "$status" "$label"
        [ -z "$hint" ] || printf '            %s\n' "$hint"
    done
}

emit_json() {
    local id label available degraded hint first=1
    printf '['
    for row in "${checks[@]}"; do
        IFS='|' read -r id label available degraded hint <<<"$row"
        [ "$first" = 1 ] || printf ','
        first=0
        printf '{"id":"%s","label":"%s","available":%s,"degraded":%s,"hint":"%s"}' \
            "$id" "$label" \
            "$([ "$available" = 1 ] && echo true || echo false)" \
            "$([ "$degraded" = 1 ] && echo true || echo false)" \
            "$(printf '%s' "$hint" | sed 's/\\/\\\\/g; s/"/\\"/g')"
    done
    printf ']\n'
}

case "${1:-}" in
    --json) emit_json ;;
    *)      emit_text ;;
esac
