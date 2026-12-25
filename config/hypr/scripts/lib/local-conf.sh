# shellcheck shell=bash
# Generators for the machine-local Hyprland files, shared by `hyprveil setup`
# and the Settings window (hypr-settings.sh) so neither can write a file the
# other would undo. Sourced, never executed. Callers provide:
#   KB_LAYOUT KB_VARIANT, INPUT_EXTRA (associative), MONITORS (TSV rows),
#   IDLE_SCREENSAVER IDLE_LOCK IDLE_DPMS IDLE_SUSPEND.

# Optional pointer/keyboard choices: state key -> allowed value.
# shellcheck disable=SC2034 # read by the scripts that source this file
HV_INPUT_KEYS=(sensitivity accel_profile natural_scroll tap_to_click repeat_rate repeat_delay)

hv_input_valid() {
    case "$1" in
        kb_layout)      [[ "$2" =~ ^[a-z]{2,8}(,[a-z]{2,8})*$ ]] ;;
        kb_variant)     [[ "$2" =~ ^[A-Za-z0-9_,-]*$ ]] ;;
        sensitivity)    [[ "$2" =~ ^-?(0(\.[0-9]{1,2})?|1(\.0{1,2})?)$ ]] ;;
        accel_profile)  [[ "$2" == flat || "$2" == adaptive ]] ;;
        natural_scroll|tap_to_click) [[ "$2" == true || "$2" == false ]] ;;
        repeat_rate)    [[ "$2" =~ ^[0-9]{1,3}$ ]] && [ "$2" -ge 1 ] && [ "$2" -le 100 ] ;;
        repeat_delay)   [[ "$2" =~ ^[0-9]{3,4}$ ]] && [ "$2" -ge 100 ] && [ "$2" -le 2000 ] ;;
        idle_screensaver|idle_lock|idle_dpms|idle_suspend) [[ "$2" =~ ^[0-9]{1,6}$ ]] ;;
        *) return 1 ;;
    esac
}

# The layout Fedora was installed with, as "layout variant"; us when unknown.
# A fresh desktop that assumed us would mistype the password on other keyboards.
hv_system_keyboard() {
    local file=${HYPRVEIL_KEYBOARD_FILE:-/etc/X11/xorg.conf.d/00-keyboard.conf} layout='' variant=''
    if [ -r "$file" ]; then
        layout=$(sed -n 's/^[[:space:]]*Option[[:space:]]*"XkbLayout"[[:space:]]*"\([^"]*\)".*/\1/p' "$file" | head -n 1)
        variant=$(sed -n 's/^[[:space:]]*Option[[:space:]]*"XkbVariant"[[:space:]]*"\([^"]*\)".*/\1/p' "$file" | head -n 1)
    fi
    hv_input_valid kb_layout "$layout" || { layout=us; variant=''; }
    hv_input_valid kb_variant "$variant" || variant=''
    printf '%s %s\n' "$layout" "$variant"
}

emit_local_conf() {
    cat <<CONF
# Machine-local overrides, sourced last so they win over the managed defaults.
# GENERATED from saved state by hyprveil setup and the Settings window. The
# input block and monitor lines are rewritten; any other line is kept.

input {
    kb_layout = $KB_LAYOUT
CONF
    if [ -n "$KB_VARIANT" ]; then
        printf '    kb_variant = %s\n' "$KB_VARIANT"
    else
        printf '    kb_variant =\n'
    fi
    local key
    for key in sensitivity accel_profile repeat_rate repeat_delay; do
        [ -z "${INPUT_EXTRA[$key]:-}" ] || printf '    %s = %s\n' "$key" "${INPUT_EXTRA[$key]}"
    done
    if [ -n "${INPUT_EXTRA[natural_scroll]:-}${INPUT_EXTRA[tap_to_click]:-}" ]; then
        printf '    touchpad {\n'
        [ -z "${INPUT_EXTRA[natural_scroll]:-}" ] || printf '        natural_scroll = %s\n' "${INPUT_EXTRA[natural_scroll]}"
        [ -z "${INPUT_EXTRA[tap_to_click]:-}" ] || printf '        tap-to-click = %s\n' "${INPUT_EXTRA[tap_to_click]}"
        printf '    }\n'
    fi
    printf '}\n'
    local name mode pos scale transform primary row
    if [ "${#MONITORS[@]}" -gt 0 ]; then
        printf '\n'
        for row in "${MONITORS[@]}"; do
            IFS=$'\t' read -r name mode pos scale transform primary <<<"$row"
            [ "$primary" = primary ] && printf '# primary display\n'
            if [ "$mode" = disable ]; then
                printf 'monitor = %s, disable\n' "$name"
            elif [ "$transform" != 0 ]; then
                printf 'monitor = %s, %s, %s, %s, transform, %s\n' "$name" "$mode" "$pos" "$scale" "$transform"
            else
                printf 'monitor = %s, %s, %s, %s\n' "$name" "$mode" "$pos" "$scale"
            fi
        done
    fi
}

# Whatever a person (or a VM workaround such as QT_QUICK_BACKEND) added to the
# current local.conf, minus the parts emit_local_conf writes again.
local_conf_extras() { # file
    [ -r "$1" ] || return 0
    awk '
        !started && (/^#/ || /^[[:space:]]*$/) { next }
        { started = 1 }
        !kept && /^input[[:space:]]*\{/ { depth = 1; next }
        depth { depth += gsub(/\{/, "{") - gsub(/\}/, "}"); next }
        /^# primary display$/ || /^monitor[[:space:]]*=/ { next }
        /^[[:space:]]*$/ { blank = 1; next }
        { if (blank || !kept) print ""; blank = 0; kept = 1; print }
    ' "$1"
}

emit_hypridle_conf() {
    cat <<'CONF'
# Idle daemon. GENERATED from saved state by hyprveil setup and the Settings
# window (Energia). Command line: `hyprveil setup --idle-screensaver/--idle-lock/--idle-dpms/--idle-suspend`;
# manual edits here are replaced on the next deploy or `setup --ensure`.

general {
    lock_cmd = pidof hyprlock || ~/.config/hypr/scripts/lock.sh
    before_sleep_cmd = ~/.config/hypr/scripts/lock.sh; ~/.config/hypr/scripts/hardware-action.sh brightness-save
    after_sleep_cmd = ~/.config/hypr/scripts/hardware-action.sh brightness-restore; hyprctl dispatch dpms on
}
CONF
    # Pointless once the lock is up, so a later timer writes no listener.
    if [ "$IDLE_SCREENSAVER" -gt 0 ] && { [ "$IDLE_LOCK" -eq 0 ] || [ "$IDLE_SCREENSAVER" -lt "$IDLE_LOCK" ]; }; then
        printf '\nlistener {\n    timeout = %s\n    on-timeout = ~/.config/hypr/scripts/screensaver.sh open\n    on-resume = ~/.config/hypr/scripts/screensaver.sh close\n}\n' "$IDLE_SCREENSAVER"
    fi
    if [ "$IDLE_LOCK" -gt 0 ]; then
        printf '\nlistener {\n    timeout = %s\n    on-timeout = ~/.config/hypr/scripts/lock.sh\n}\n' "$IDLE_LOCK"
    fi
    if [ "$IDLE_DPMS" -gt 0 ]; then
        printf '\nlistener {\n    timeout = %s\n    on-timeout = hyprctl dispatch dpms off\n    on-resume = hyprctl dispatch dpms on\n}\n' "$IDLE_DPMS"
    fi
    if [ "$IDLE_SUSPEND" -gt 0 ]; then
        printf '\nlistener {\n    timeout = %s\n    on-timeout = ~/.config/hypr/scripts/suspend.sh\n}\n' "$IDLE_SUSPEND"
    fi
}
