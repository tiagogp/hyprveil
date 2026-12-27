#!/usr/bin/env bash
# Pick, apply, and restore persistent per-monitor wallpapers.
set -uo pipefail

STATE_HOME="${HYPRVEIL_STATE_HOME:-${XDG_STATE_HOME:-$HOME/.local/state}/hyprveil}"
STATE_FILE="$STATE_HOME/wallpapers.json"
LOCK_FILE="$STATE_HOME/wallpapers.lock"
WALLPAPER_DIR="${HYPRVEIL_WALLPAPER_DIR:-$HOME/Pictures/Wallpapers}"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
VEIL_DIR="${HYPRVEIL_VEIL_DIR:-$SCRIPT_DIR/../wallpapers}"
DEFAULT_WALLPAPER="${HYPRVEIL_DEFAULT_WALLPAPER:-$SCRIPT_DIR/../wallpaper-default.jpg}"
ACCENT_HELPER="${HYPRVEIL_ACCENT_HELPER:-$SCRIPT_DIR/accent.sh}"
BACKEND="${HYPRVEIL_WALLPAPER_BACKEND:-hyprpaper}"
if [ -z "${HYPRVEIL_WALLPAPER_BACKEND:-}" ] \
    && [ "$(systemd-detect-virt --vm 2>/dev/null)" = vmware ] \
    && command -v swaybg >/dev/null 2>&1; then
    BACKEND=swaybg
fi

usage() {
    cat <<'EOF'
Usage:
  wallpaper.sh pick
  wallpaper.sh apply PATH [MONITOR] [cover|contain]
  wallpaper.sh apply PATH [cover|contain]
  wallpaper.sh import PATH
  wallpaper.sh list
  wallpaper.sh start
  wallpaper.sh restore

An omitted monitor updates the fallback and applies it to every connected monitor.
`pick` opens the Quickshell grid when the shell is running and falls back to Rofi.
`list` prints the catalog the Quickshell picker renders, as JSON.
Selections are saved in $XDG_STATE_HOME/hyprveil/wallpapers.json.
Set HYPRVEIL_WALLPAPER_BACKEND=swaybg when the GPU cannot run Hyprpaper.
EOF
}

die() { printf 'Wallpaper: %s\n' "$*" >&2; exit 2; }
warn() { printf 'Wallpaper: %s\n' "$*" >&2; }
valid_fit() { [[ "$1" = cover || "$1" = contain ]]; }

default_state() {
    jq -n --arg path "$DEFAULT_WALLPAPER" \
        '{version: 1, fallback: {path: $path, fit: "cover"}, monitors: {}}'
}

valid_state() {
    jq -e '
        type == "object" and
        .version == 1 and
        (.fallback | type == "object") and
        (.fallback.path | type == "string") and
        (.fallback.fit == "cover" or .fallback.fit == "contain") and
        (.monitors | type == "object") and
        all(.monitors[];
            type == "object" and
            (.path | type == "string") and
            (.fit == "cover" or .fit == "contain"))
    ' "$STATE_FILE" >/dev/null 2>&1
}

write_json() {
    local input=$1 tmp
    mkdir -p "$STATE_HOME"
    tmp=$(mktemp "$STATE_HOME/.wallpapers.XXXXXX") || return 1
    if ! jq -c . "$input" > "$tmp"; then
        rm -f "$tmp"
        return 1
    fi
    chmod 600 "$tmp"
    mv -f "$tmp" "$STATE_FILE"
}

write_default_state() {
    local tmp
    tmp=$(mktemp "${TMPDIR:-/tmp}/hyprveil-wallpapers.XXXXXX") || return 1
    default_state > "$tmp"
    write_json "$tmp"
    rm -f "$tmp"
}

backup_invalid_state() {
    local stamp backup suffix=0
    stamp=$(date +%Y%m%d-%H%M%S)
    backup="$STATE_FILE.invalid-$stamp"
    while [ -e "$backup" ]; do
        suffix=$((suffix + 1))
        backup="$STATE_FILE.invalid-$stamp-$suffix"
    done
    cp -a "$STATE_FILE" "$backup"
    warn "malformed state preserved at $backup; using safe defaults"
}

ensure_state() {
    mkdir -p "$STATE_HOME"
    if [ ! -e "$STATE_FILE" ]; then
        write_default_state
    elif ! valid_state; then
        backup_invalid_state
        write_default_state
    fi
}

absolute_path() {
    local path=$1 dir base
    if [[ "$path" != /* ]]; then
        path="$PWD/$path"
    fi
    dir=$(dirname "$path")
    base=$(basename "$path")
    if [ -d "$dir" ]; then
        printf '%s/%s\n' "$(cd "$dir" && pwd -P)" "$base"
    else
        printf '%s\n' "$path"
    fi
}

connected_monitors() {
    local json
    json=$(hyprctl -j monitors 2>/dev/null) || return 1
    jq -er '. | if type == "array" then .[]?.name else error("not an array") end' \
        <<<"$json" 2>/dev/null
}

monitor_connected() {
    local wanted=$1 monitor
    while IFS= read -r monitor; do
        [ "$monitor" = "$wanted" ] && return 0
    done < <(connected_monitors || true)
    return 1
}

# True only when the running Hyprpaper daemon is answering IPC requests. `hyprctl
# hyprpaper --help` is static enough to print request names while the daemon is
# still missing, so restore must probe a harmless live request before applying.
hyprpaper_ready() {
    hyprctl hyprpaper listloaded >/dev/null 2>&1 \
        || hyprctl hyprpaper listactive >/dev/null 2>&1
}

# Prints Hyprpaper's request list, or fails when its IPC is not usable.
# Current Hyprpaper prints usage on stdout but exits non-zero, so capability
# detection is decided by whether the output advertises a wallpaper request.
hyprpaper_help() {
    local help
    help=$(hyprctl hyprpaper --help 2>&1) || true
    grep -Eq '(^|[[:space:]])(preload|wallpaper|reload)([[:space:]]|$)' <<<"$help" || return 1
    hyprpaper_ready || return 1
    printf '%s\n' "$help"
}

apply_ipc() {
    local monitor=$1 path=$2 fit=$3 help legacy_path
    [ -f "$path" ] || return 1
    help=$(hyprpaper_help) || return 1

    # Fit travels as a `contain:` path prefix; only the oldest IPC took it as a
    # separate field.
    legacy_path=$path
    [ "$fit" = cover ] || legacy_path="contain:$path"

    if grep -Eq '(^|[[:space:]])reload([[:space:]]|$)' <<<"$help"; then
        hyprctl hyprpaper reload "$monitor,$legacy_path" >/dev/null
    elif grep -Eq '(^|[[:space:]])preload([[:space:]]|$)' <<<"$help"; then
        # Current Hyprpaper: an image must be preloaded before it can be shown,
        # and `wallpaper` takes `monitor,[contain:]path` — appending a third
        # field makes it read "path,fit" as one filename and fail.
        hyprctl hyprpaper preload "$path" >/dev/null \
            && hyprctl hyprpaper wallpaper "$monitor,$legacy_path" >/dev/null
    elif grep -Eq '(^|[[:space:]])wallpaper([[:space:]]|$)' <<<"$help"; then
        hyprctl hyprpaper wallpaper "$monitor,$path,$fit" >/dev/null
    else
        warn "the running Hyprpaper exposes no supported wallpaper IPC request"
        return 1
    fi
}

runtime_path() {
    local selected=$1
    if [ -f "$selected" ]; then
        printf '%s\n' "$selected"
    elif [ -f "$DEFAULT_WALLPAPER" ]; then
        warn "saved file is missing: $selected; using bundled default"
        printf '%s\n' "$DEFAULT_WALLPAPER"
    else
        warn "saved file and bundled default are missing; leaving the current background unchanged"
        return 1
    fi
}

swaybg_mode() {
    case "$1" in
        contain) printf 'fit\n' ;;
        *) printf 'fill\n' ;;
    esac
}

# swaybg replaces its image by restarting. Serialize replacements and only stop
# the background process recorded for this Hyprland instance.
apply_swaybg() (
    local binary instance_dir pid_file previous monitor path fit runtime pid
    local -a options=() launch=()
    binary=$(command -v swaybg) || return 1
    # systemd gives a login session CAP_WAKE_ALARM, and everything Hyprland starts
    # inherits it. The sandbox that decodes images refuses to run with it, and the
    # wallpaper comes out black.
    if command -v setpriv >/dev/null 2>&1; then
        launch=(setpriv --ambient-caps=-all --inh-caps=-all)
    fi
    instance_dir="${XDG_RUNTIME_DIR:?}/hypr/${HYPRLAND_INSTANCE_SIGNATURE:?}"
    [ -d "$instance_dir" ] || return 1
    pid_file="$instance_dir/hyprveil-swaybg.pid"
    exec 8>"$instance_dir/hyprveil-swaybg.lock" || return 1
    flock 8 || return 1

    path=$(jq -er '.fallback.path' "$STATE_FILE") || return 1
    fit=$(jq -er '.fallback.fit' "$STATE_FILE") || return 1
    runtime=$(runtime_path "$path") || return 1
    options=(-i "$runtime" -m "$(swaybg_mode "$fit")")
    while IFS= read -r monitor; do
        path=$(jq -r --arg monitor "$monitor" '.monitors[$monitor].path // empty' "$STATE_FILE")
        [ -n "$path" ] || continue
        runtime=$(runtime_path "$path") || continue
        fit=$(jq -r --arg monitor "$monitor" '.monitors[$monitor].fit' "$STATE_FILE")
        options+=(-o "$monitor" -i "$runtime" -m "$(swaybg_mode "$fit")")
    done < <(connected_monitors || true)

    previous=$(cat "$pid_file" 2>/dev/null) || previous=
    "${launch[@]}" "$binary" "${options[@]}" </dev/null >/dev/null 2>&1 8>&- 9>&- &
    pid=$!
    sleep 0.15
    kill -0 "$pid" 2>/dev/null || return 1
    if ! printf '%s\n' "$pid" > "$pid_file"; then
        kill "$pid" 2>/dev/null
        return 1
    fi
    if [[ "$previous" =~ ^[1-9][0-9]+$ ]] \
        && [ "$(readlink "/proc/$previous/exe" 2>/dev/null)" = "$(readlink -f "$binary")" ] \
        && grep -zFxq "HYPRLAND_INSTANCE_SIGNATURE=$HYPRLAND_INSTANCE_SIGNATURE" "/proc/$previous/environ" 2>/dev/null; then
        kill "$previous" 2>/dev/null || true
    fi
)

apply_all_connected() {
    local path=$1 fit=$2 monitor found=0 failed=0
    while IFS= read -r monitor; do
        [ -n "$monitor" ] || continue
        found=1
        apply_ipc "$monitor" "$path" "$fit" || failed=1
    done < <(connected_monitors || true)
    if [ "$found" -eq 0 ]; then
        apply_ipc "" "$path" "$fit" || failed=1
    fi
    return "$failed"
}

save_selection() {
    local path=$1 monitor=$2 fit=$3 tmp
    ensure_state || return 1
    tmp=$(mktemp "${TMPDIR:-/tmp}/hyprveil-wallpapers.XXXXXX") || return 1
    if [ -n "$monitor" ]; then
        jq --arg monitor "$monitor" --arg path "$path" --arg fit "$fit" \
            '.monitors[$monitor] = {path: $path, fit: $fit}' "$STATE_FILE" > "$tmp"
    else
        jq --arg path "$path" --arg fit "$fit" \
            '.fallback = {path: $path, fit: $fit} | .monitors = {}' \
            "$STATE_FILE" > "$tmp"
    fi
    write_json "$tmp"
    local status=$?
    rm -f "$tmp"
    return "$status"
}

# Re-render the accent family from an image. Always warn-only: neither picking a
# wallpaper nor logging in may be blocked by a failed extraction, and `is-auto`
# failing is the documented opt-out rather than an error.
#
# The chrome alpha is refreshed OUTSIDE the is-auto check. `accent.sh auto off`
# opts out of the accent following the wallpaper, which is a taste preference;
# the bar's opacity is a legibility constraint measured from the same image, and
# leaving it pinned to whatever wallpaper was set before the opt-out is how you
# get an unreadable bar on a bright background. from-wallpaper solves both in
# one pass, so it is only the opted-out path that needs the extra call.
derive_accent() {
    local image=$1
    [ -n "$image" ] || return 0
    [ -x "$ACCENT_HELPER" ] || return 0
    if "$ACCENT_HELPER" is-auto >/dev/null 2>&1; then
        "$ACCENT_HELPER" from-wallpaper "$image" >/dev/null \
            || warn "the accent could not be derived from $image"
    else
        "$ACCENT_HELPER" chrome "$image" >/dev/null \
            || warn "the bar opacity could not be derived from $image"
    fi
    # The login screen follows the desktop, where it is installed.
    [ ! -x "$SCRIPT_DIR/login-sync.sh" ] || "$SCRIPT_DIR/login-sync.sh" || true
}

apply_command() {
    local path=${1:-} monitor=${2:-} fit=${3:-cover} runtime
    [ -n "$path" ] || die "apply requires a wallpaper path"
    if valid_fit "$monitor" && [ "$#" -eq 2 ]; then
        fit=$monitor
        monitor=
    fi
    valid_fit "$fit" || die "fit mode must be cover or contain"
    path=$(absolute_path "$path")
    [ -f "$path" ] || die "file does not exist: $path"

    mkdir -p "$STATE_HOME"
    exec 9>"$LOCK_FILE"
    flock 9
    save_selection "$path" "$monitor" "$fit" || die "could not save wallpaper state"
    flock -u 9

    # Hyprpaper first, the accent last. Deriving the accent rewrites Accent.qml,
    # which IS a full Quickshell config reload (see render-lib's
    # reload_quickshell) - a system-wide side effect, and the last thing this
    # command should set off. It once ran first, and any caller that waited on
    # this script as a child was killed by that reload before reaching apply_ipc:
    # the click recolored the desktop and left the wallpaper untouched. The
    # Quickshell picker no longer waits, but the ordering is what makes that
    # safe for every other caller, so keep the visible effect ahead of it.
    if [ "$BACKEND" = swaybg ]; then
        apply_swaybg || warn "selection was saved but swaybg could not apply it"
    elif runtime=$(runtime_path "$path"); then
        if [ -n "$monitor" ]; then
            if monitor_connected "$monitor"; then
                apply_ipc "$monitor" "$runtime" "$fit" \
                    || warn "selection was saved but Hyprpaper is not ready"
            else
                warn "$monitor is disconnected; selection was retained for reconnection"
            fi
        else
            apply_all_connected "$runtime" "$fit" \
                || warn "selection was saved but Hyprpaper is not ready"
        fi
    fi

    derive_accent "$path"
}

restore_command() {
    local attempts=${HYPRVEIL_RESTORE_ATTEMPTS:-40} delay=${HYPRVEIL_RESTORE_DELAY:-0.1}
    local help fallback_path fallback_fit runtime monitor path fit i
    ensure_state || { warn "could not initialize wallpaper state"; return 0; }

    if [ "$BACKEND" = swaybg ]; then
        apply_swaybg || warn "swaybg could not restore the wallpaper; login will continue"
        derive_accent "$(jq -r '.fallback.path' "$STATE_FILE")"
        return 0
    fi

    help=
    for ((i=0; i<attempts; i++)); do
        if help=$(hyprpaper_help); then
            break
        fi
        sleep "$delay"
    done
    if [ -z "$help" ]; then
        warn "Hyprpaper IPC did not become ready; login will continue"
        return 0
    fi

    fallback_path=$(jq -r '.fallback.path' "$STATE_FILE")
    fallback_fit=$(jq -r '.fallback.fit' "$STATE_FILE")
    if runtime=$(runtime_path "$fallback_path"); then
        apply_all_connected "$runtime" "$fallback_fit" \
            || warn "could not restore the fallback wallpaper"
    fi

    while IFS=$'\t' read -r monitor path fit; do
        [ -n "$monitor" ] || continue
        monitor_connected "$monitor" || continue
        runtime=$(runtime_path "$path") || continue
        apply_ipc "$monitor" "$runtime" "$fit" \
            || warn "could not restore wallpaper for $monitor"
    done < <(jq -r '.monitors | to_entries[] | [.key, .value.path, .value.fit] | @tsv' "$STATE_FILE")

    # Keep the accent in step with the wallpaper across logins: a reinstall
    # replaces the rendered fragments with the default-red copies, and a
    # hand-edited state file can drift too. The fallback is the system-wide
    # selection, so it stays the source even when a monitor overrides its own
    # wallpaper - deriving per monitor would take the accent lock, rewrite every
    # fragment and reload five daemons once per screen at every login.
    derive_accent "$fallback_path"
}

start_command() {
    if [ "$BACKEND" != swaybg ]; then
        hyprpaper </dev/null &
    fi
    restore_command
}

rofi_menu() {
    local prompt=$1
    rofi -dmenu -i -p "$prompt"
}

# NUL-separated, sorted list of supported images from the bundled stills and
# the user's own collection. Animated veil thumbnails have their own catalog.
find_images() {
    local dir
    for dir in "$VEIL_DIR/still" "$WALLPAPER_DIR"; do
        [ -d "$dir" ] || continue
        dir=$(cd "$dir" && pwd -P) || continue
        find "$dir" -type f \( \
            -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o \
            -iname '*.webp' -o -iname '*.jxl' -o -iname '*.bmp' \) -print0 | sort -z
    done
}

json_array() {
    if [ "$#" -eq 0 ]; then
        printf '[]\n'
    else
        printf '%s\0' "$@" | jq -Rs 'split("\u0000")[:-1]'
    fi
}

# The catalog the Quickshell grid renders: available images, connected outputs, and
# saved selection it highlights as active.
list_command() {
    local -a images=() outputs=() veils=()
    local path monitor images_json veils_json outputs_json fallback_path bundled='' accent_auto=false
    while IFS= read -r -d '' path; do
        images+=("$path")
    done < <(find_images)
    for path in "$VEIL_DIR"/veu-*.jpg; do
        [ -r "$path" ] && veils+=("$(absolute_path "$path")")
    done
    while IFS= read -r monitor; do
        [ -n "$monitor" ] && outputs+=("$monitor")
    done < <(connected_monitors || true)

    ensure_state || die "could not initialize wallpaper state"
    if [ -r "$DEFAULT_WALLPAPER" ]; then
        bundled=$(absolute_path "$DEFAULT_WALLPAPER")
    fi
    fallback_path=$(jq -r '.fallback.path' "$STATE_FILE")
    if [ -f "$fallback_path" ]; then
        fallback_path=$(absolute_path "$fallback_path")
    else
        fallback_path=$bundled
    fi
    if [ -x "$ACCENT_HELPER" ] && "$ACCENT_HELPER" is-auto >/dev/null 2>&1; then
        accent_auto=true
    fi
    images_json=$(json_array "${images[@]}")
    veils_json=$(json_array "${veils[@]}")
    outputs_json=$(json_array "${outputs[@]}")
    jq -n \
        --arg dir "$WALLPAPER_DIR" \
        --arg bundled "$bundled" \
        --arg fallbackPath "$fallback_path" \
        --argjson accentAuto "$accent_auto" \
        --argjson images "$images_json" \
        --argjson veils "$veils_json" \
        --argjson outputs "$outputs_json" \
        --slurpfile state "$STATE_FILE" \
        '{dir: $dir, bundled: $bundled, accentAuto: $accentAuto, images: $images, veils: $veils, outputs: $outputs,
          fallback: ($state[0].fallback + {path: $fallbackPath}), monitors: $state[0].monitors}'
}

import_command() (
    local source=${1:-} name stem extension destination suffix=2 temporary
    [ "$#" -eq 1 ] && [ -f "$source" ] && [ -r "$source" ] || die "choose a readable image file"
    name=$(basename -- "$source")
    extension=${name##*.}
    case "${extension,,}" in
        jpg|jpeg|png|webp|jxl|bmp) ;;
        *) die "unsupported image format: $extension" ;;
    esac
    mkdir -p -- "$WALLPAPER_DIR" "$STATE_HOME" || die "could not create the wallpaper library"
    exec 8>"$LOCK_FILE" || return 1
    flock 8 || return 1
    stem=${name%.*}
    destination="$WALLPAPER_DIR/$name"
    while [ -e "$destination" ] || [ -L "$destination" ]; do
        if [ -f "$destination" ] && cmp -s -- "$source" "$destination"; then
            jq -n --arg path "$(absolute_path "$destination")" '$path'
            return
        fi
        destination="$WALLPAPER_DIR/$stem ($suffix).$extension"
        suffix=$((suffix + 1))
    done
    temporary=$(mktemp "$WALLPAPER_DIR/.import.XXXXXX") || return 1
    trap 'rm -f -- "$temporary"' EXIT
    cp -- "$source" "$temporary" || die "could not copy the wallpaper"
    ln -T -- "$temporary" "$destination" || die "could not save the wallpaper"
    jq -n --arg path "$(absolute_path "$destination")" '$path'
)

# The Quickshell shell owns the graphical picker whenever it is running; Rofi is
# the fallback for the SwayNC/Mako backends and for a session without the panel.
# Return non-zero and pick_command falls through to the Rofi flow, so a missing or
# wedged shell degrades to a working picker rather than to nothing.
qs_picker() {
    timeout 5 "$SCRIPT_DIR/notification-daemon.sh" ipc wallpapers open >/dev/null 2>&1
}

pick_command() {
    local -a paths=() labels=() monitors=()
    local path choice index target fit monitor
    # The shell shows a thumbnail grid that stays open across selections; Rofi
    # keeps the picker usable when it is not running.
    qs_picker && return 0
    if [ -r "$DEFAULT_WALLPAPER" ]; then
        paths+=("$(absolute_path "$DEFAULT_WALLPAPER")")
        labels+=("1 Padrão do Hyprveil")
    fi
    for path in "$VEIL_DIR"/veu-*.jpg; do
        [ -r "$path" ] || continue
        choice=$(basename "$path" .jpg)
        paths+=("$(absolute_path "$path")")
        labels+=("${#paths[@]} Véu ${choice#veu-}")
    done
    while IFS= read -r -d '' path; do
        paths+=("$path")
        printf -v index '%03d' "${#paths[@]}"
        labels+=("$index  $(basename "$path")")
    done < <(find_images)
    if [ "${#paths[@]}" -eq 0 ]; then
        rofi -e "No supported images in $WALLPAPER_DIR" 2>/dev/null || true
        warn "no supported images found in $WALLPAPER_DIR"
        return 0
    fi

    choice=$(printf '%s\n' "${labels[@]}" | rofi_menu wallpaper) || return 0
    index=${choice%% *}
    [[ "$index" =~ ^[0-9]+$ ]] || return 0
    index=$((10#$index - 1))
    [ "$index" -ge 0 ] && [ "$index" -lt "${#paths[@]}" ] || return 0
    path=${paths[$index]}

    monitors=("All monitors")
    while IFS= read -r monitor; do
        [ -n "$monitor" ] && monitors+=("$monitor")
    done < <(connected_monitors || true)
    target=$(printf '%s\n' "${monitors[@]}" | rofi_menu target) || return 0
    if [ "$target" = "All monitors" ]; then
        target=
    elif ! printf '%s\n' "${monitors[@]:1}" | grep -Fx "$target" >/dev/null; then
        return 0
    fi
    fit=$(printf 'cover\ncontain\n' | rofi_menu fit) || return 0
    valid_fit "$fit" || return 0
    apply_command "$path" "$target" "$fit"
}

command=${1:-}
shift 2>/dev/null || true
case "$command" in
    pick) pick_command "$@" ;;
    apply) apply_command "$@" ;;
    import) import_command "$@" ;;
    list) list_command "$@" ;;
    start) start_command ;;
    restore) restore_command "$@" ;;
    -h|--help) usage ;;
    *) usage >&2; exit 2 ;;
esac
