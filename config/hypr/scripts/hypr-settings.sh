#!/usr/bin/env bash
# Displays, input and idle timers for the Settings window.
#
# Shares its state (setup.conf, monitors.tsv) and generators with `hyprveil
# setup`, so a choice made in the window survives `hyprveil update`. A display
# change is applied live first and only saved after the user confirms it.
set -euo pipefail

STATE_HOME="${HYPRVEIL_STATE_HOME:-${XDG_STATE_HOME:-$HOME/.local/state}/hyprveil}"
HYPR_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/hypr"
SETUP_STATE="$STATE_HOME/setup.conf"
MONITOR_STATE="$STATE_HOME/monitors.tsv"
# shellcheck source=config/hypr/scripts/lib/local-conf.sh
. "$(dirname "$(readlink -f "$0")")/lib/local-conf.sh"

usage() {
    cat >&2 <<'USAGE'
Usage: hypr-settings.sh get
       hypr-settings.sh set KEY VALUE [KEY VALUE ...]
       hypr-settings.sh monitor NAME MODE POSITION SCALE TRANSFORM   (preview)
       hypr-settings.sh monitor NAME disable                         (preview)
       hypr-settings.sh monitors-save | monitors-revert
       hypr-settings.sh ensure   (first install: keep the system's keyboard)
USAGE
    exit 2
}

read -r KB_LAYOUT KB_VARIANT <<<"$(hv_system_keyboard)"
IDLE_SCREENSAVER=300 IDLE_LOCK=600 IDLE_DPMS=900 IDLE_SUSPEND=1800
# A battery shortens the never-configured timers, exactly like `hyprveil setup`.
if compgen -G "${HYPRVEIL_SYSFS_ROOT:-/sys}/class/power_supply/BAT*" >/dev/null; then
    IDLE_SCREENSAVER=180 IDLE_LOCK=300 IDLE_DPMS=480 IDLE_SUSPEND=900
fi
declare -A INPUT_EXTRA=()
declare -a MONITORS=()

load_state() {
    local key value row
    if [ -r "$SETUP_STATE" ]; then
        while IFS='=' read -r key value; do
            hv_input_valid "$key" "$value" || continue
            case "$key" in
                kb_layout) KB_LAYOUT=$value ;;
                kb_variant) KB_VARIANT=$value ;;
                idle_screensaver) IDLE_SCREENSAVER=$value ;;
                idle_lock) IDLE_LOCK=$value ;;
                idle_dpms) IDLE_DPMS=$value ;;
                idle_suspend) IDLE_SUSPEND=$value ;;
                *) INPUT_EXTRA[$key]=$value ;;
            esac
        done < "$SETUP_STATE"
    fi
    if [ -r "$MONITOR_STATE" ]; then
        while IFS= read -r row; do [ -z "$row" ] || MONITORS+=("$row"); done < "$MONITOR_STATE"
    fi
}

replace_file() { # target; content on stdin
    local tmp
    mkdir -p "$(dirname "$1")"
    tmp=$(mktemp "$(dirname "$1")/.hypr-settings.XXXXXX")
    cat > "$tmp"
    chmod 600 "$tmp"
    mv -f "$tmp" "$1"
}

store_key() {
    { [ ! -r "$SETUP_STATE" ] || grep -v "^$1=" "$SETUP_STATE" || true
      printf '%s=%s\n' "$1" "$2"; } | replace_file "$SETUP_STATE"
}

write_local_conf() {
    { emit_local_conf; local_conf_extras "$HYPR_DIR/local.conf"; } | replace_file "$HYPR_DIR/local.conf"
}

reload() { hyprctl reload >/dev/null; }

# setup --ensure only replays a layout when setup.conf exists.
ensure_setup_state() {
    [ -r "$SETUP_STATE" ] || { store_key kb_layout "$KB_LAYOUT"; store_key kb_variant "$KB_VARIANT"; }
}

cmd_get() {
    jq -nc --arg kb_layout "$KB_LAYOUT" --arg kb_variant "$KB_VARIANT" \
        --arg sensitivity "${INPUT_EXTRA[sensitivity]:-0}" \
        --arg accel_profile "${INPUT_EXTRA[accel_profile]:-flat}" \
        --arg natural_scroll "${INPUT_EXTRA[natural_scroll]:-true}" \
        --arg tap_to_click "${INPUT_EXTRA[tap_to_click]:-true}" \
        --arg repeat_rate "${INPUT_EXTRA[repeat_rate]:-25}" \
        --arg repeat_delay "${INPUT_EXTRA[repeat_delay]:-600}" \
        --arg idle_screensaver "$IDLE_SCREENSAVER" --arg idle_lock "$IDLE_LOCK" --arg idle_dpms "$IDLE_DPMS" --arg idle_suspend "$IDLE_SUSPEND" \
        '{$kb_layout, $kb_variant, sensitivity: ($sensitivity|tonumber), $accel_profile,
          natural_scroll: ($natural_scroll == "true"), tap_to_click: ($tap_to_click == "true"),
          repeat_rate: ($repeat_rate|tonumber), repeat_delay: ($repeat_delay|tonumber),
          idle_screensaver: ($idle_screensaver|tonumber),
          idle_lock: ($idle_lock|tonumber), idle_dpms: ($idle_dpms|tonumber),
          idle_suspend: ($idle_suspend|tonumber)}'
}

cmd_set() {
    [ "$#" -ge 2 ] && [ $(($# % 2)) -eq 0 ] || usage
    local -a pairs=("$@")
    local i idle=0 input=0
    # Validate every pair before the first write, so a bad one changes nothing.
    for ((i = 0; i < ${#pairs[@]}; i += 2)); do
        hv_input_valid "${pairs[i]}" "${pairs[i+1]}" \
            || { printf 'Invalid value for %s: %s\n' "${pairs[i]}" "${pairs[i+1]}" >&2; exit 1; }
    done
    for ((i = 0; i < ${#pairs[@]}; i += 2)); do
        store_key "${pairs[i]}" "${pairs[i+1]}"
        case "${pairs[i]}" in idle_*) idle=1 ;; *) input=1 ;; esac
    done
    MONITORS=()
    load_state
    if [ "$input" = 1 ]; then
        write_local_conf
        reload
    fi
    if [ "$idle" = 1 ]; then
        emit_hypridle_conf | replace_file "$HYPR_DIR/hypridle.conf"
        if pgrep -u "$(id -u)" -x hypridle >/dev/null; then
            pkill -u "$(id -u)" -x hypridle || true
            setsid hypridle >/dev/null 2>&1 < /dev/null &
        fi
    fi
}

cmd_monitor() {
    [[ "${1:-}" =~ ^[A-Za-z0-9_.-]+$ ]] || usage
    local rule
    if [ "$#" -eq 2 ] && [ "$2" = disable ]; then
        # Never let the preview turn off the screen it is shown on.
        [ "$(hyprctl monitors -j | jq --arg n "$1" '[.[] | select(.name != $n)] | length')" -gt 0 ] \
            || { printf 'At least one display must stay on\n' >&2; exit 1; }
        rule="$1,disable"
    else
        [ "$#" -eq 5 ] && [[ "$2" =~ ^([0-9]+x[0-9]+(@[0-9.]+)?|preferred)$ ]] \
            && [[ "$3" =~ ^(-?[0-9]+x-?[0-9]+|auto)$ ]] && [[ "$4" =~ ^[0-9]+(\.[0-9]+)?$ ]] \
            && [[ "$5" =~ ^[0-7]$ ]] || usage
        rule="$1,$2,$3,$4,transform,$5"
    fi
    local reply
    reply=$(hyprctl keyword monitor "$rule")
    [ "$reply" = ok ] || { printf '%s\n' "$reply" >&2; exit 1; }
}

cmd_monitors_save() {
    hyprctl monitors all -j | jq -r '.[] | [ .name,
        (if .disabled then "disable" else "\(.width)x\(.height)@\(.refreshRate * 100 | round / 100)" end),
        "\(.x)x\(.y)", (.scale * 1000000 | round / 1000000 | tostring), (.transform | tostring),
        (if .focused then "primary" else "" end) ] | @tsv' > "$STATE_HOME/.monitors.new"
    # A display that is unplugged right now keeps its saved arrangement.
    if [ -r "$MONITOR_STATE" ]; then
        awk -F'\t' 'NR == FNR { seen[$1] = 1; next } !($1 in seen)' \
            "$STATE_HOME/.monitors.new" "$MONITOR_STATE" > "$STATE_HOME/.monitors.old"
        cat "$STATE_HOME/.monitors.old" >> "$STATE_HOME/.monitors.new"
        rm -f "$STATE_HOME/.monitors.old"
    fi
    replace_file "$MONITOR_STATE" < "$STATE_HOME/.monitors.new"
    rm -f "$STATE_HOME/.monitors.new"
    # A new scale is a new DPI for X11 apps.
    "$(dirname "${BASH_SOURCE[0]}")/font-rendering.sh" apply >/dev/null 2>&1 || true
    ensure_setup_state
    MONITORS=()
    load_state
    write_local_conf
}

mkdir -p "$STATE_HOME"
exec 9>"$STATE_HOME/hypr-settings.lock"
flock 9
load_state
case "${1:-}" in
    get)             cmd_get ;;
    set)             shift; cmd_set "$@" 9>&- ;;
    monitor)         shift; cmd_monitor "$@" ;;
    monitors-save)   cmd_monitors_save ;;
    monitors-revert) reload ;;
    ensure)          ensure_setup_state ;;
    *)               usage ;;
esac
