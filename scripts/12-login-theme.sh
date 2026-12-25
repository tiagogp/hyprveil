#!/usr/bin/env bash
# Optional system-level exception: the login screen, through greetd.
set -euo pipefail
REPO="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=config/hypr/scripts/lib/local-conf.sh
. "$REPO/config/hypr/scripts/lib/local-conf.sh"
usage() {
    cat <<'HELP'
Usage: ./hyprveil login [--preview | --install | --restore | --status]
  --preview  Read-only check and plan (default).
  --install  Use the Hyprveil login screen from the next boot.
  --restore  Go back to the login screen that was enabled before.
  --status   Show which login screen is enabled.
Installation and restoration need sudo. Nothing restarts: the running session
stays open and the change shows at the next boot.
HELP
}
[ "$#" -le 1 ] || { usage >&2; exit 2; }
mode=${1:---preview}
case "$mode" in --help|-h) usage; exit 0 ;; --preview|--install|--restore|--status) ;; *) usage >&2; exit 2 ;; esac

ROOT=''
if [ "$EUID" -ne 0 ]; then ROOT=${HYPRVEIL_LOGIN_ROOT:-}; else export PATH=/usr/sbin:/usr/bin:/sbin:/bin; fi
SHARE="$ROOT/usr/share/hyprveil-login"
WRAPPER="$ROOT/usr/libexec/hyprveil-login"
SHARED="$ROOT/var/lib/hyprveil-login"
STATE="$ROOT/var/lib/hyprveil-login-restore"
CONFIG="$ROOT/etc/greetd/config.toml"
HOLD="$ROOT/etc/systemd/system/hyprveil-boot-hold.service"
DROPINS=("$ROOT/etc/systemd/system/"{greetd,plymouth-quit,plymouth-quit-wait}.service.d/hyprveil.conf)
ALIAS="$ROOT/etc/systemd/system/display-manager.service"

fail() { printf 'Login: %s\n' "$*" >&2; exit 1; }
current_unit() { local t; t=$(readlink "$ALIAS" 2>/dev/null) && basename "$t"; }
installed() { [ -f "$STATE/previous" ]; }
unit_ok() { [[ "$1" =~ ^[A-Za-z0-9@_.-]+\.service$ ]]; }

preflight() {
    local tool
    [ ! -e "$ROOT/run/ostree-booted" ] || fail 'Atomic/OSTree systems are not supported.'
    for tool in greetd agreety; do
        [ -x "$ROOT/usr/bin/$tool" ] || fail 'greetd is missing. Run: sudo dnf install greetd greetd-selinux'
    done
    for tool in quickshell start-hyprland python3; do
        [ -x "$ROOT/usr/bin/$tool" ] || fail "$tool is missing. Install the Hyprveil desktop first."
    done
    [ -f "$ROOT/usr/lib/systemd/system/greetd.service" ] || fail 'greetd.service is missing.'
    if [ -z "$ROOT" ] && [ "$(getenforce 2>/dev/null)" = Enforcing ] && ! rpm -q greetd-selinux >/dev/null 2>&1; then
        fail 'SELinux is on and greetd has no policy. Run: sudo dnf install greetd-selinux'
    fi
    PREVIOUS=$(current_unit) || fail 'No login screen is enabled now, so there would be nothing to restore.'
    if installed; then PREVIOUS=$(cat "$STATE/previous")
    elif [ "$PREVIOUS" = greetd.service ]; then fail 'greetd is already in use with another greeter; it was left alone.'; fi
    unit_ok "$PREVIOUS" || fail "Unrecognized login service: $PREVIOUS"
}

preview() {
    preflight
    printf 'Read-only plan: %s -> greetd with the Hyprveil login screen\n' "$PREVIOUS"
    printf 'Adds %s, %s and %s; replaces %s (a copy is kept).\n' "$SHARE" "$WRAPPER" "$SHARED" "$CONFIG"
    printf 'If the screen cannot start, a text login appears instead.\n'
    printf 'Apply: sudo ./hyprveil login --install\nRestore: sudo ./hyprveil login --restore\n'
}

keyboard() { # the person's own layout, or the system's when setup never ran
    local file="$1/.local/state/hyprveil/setup.conf" layout='' variant=''
    if [ -r "$file" ]; then
        layout=$(sed -n 's/^kb_layout=//p' "$file" | tail -1)
        variant=$(sed -n 's/^kb_variant=//p' "$file" | tail -1)
    fi
    hv_input_valid kb_layout "$layout" || read -r layout variant <<<"$(hv_system_keyboard)"
    hv_input_valid kb_variant "$variant" || variant=
    printf '    kb_layout = %s\n    kb_variant = %s\n' "$layout" "$variant"
}

as_person() { if [ "$EUID" -eq 0 ]; then runuser -u "$PERSON" -- env HOME="$PERSON_HOME" "$@"; else "$@"; fi; }

copy_fonts() { # the interface fonts may live in a home folder the greeter cannot read
    local family file
    mkdir -p "$1"
    for family in 'Funnel Display' 'JetBrains Mono' 'Symbols Nerd Font'; do
        while IFS= read -r file; do
            case "$file" in /usr/share/fonts/*) ;; *) as_person cat "$file" > "$1/$(basename "$file")" ;; esac
        done < <(as_person fc-list "$family" file | sed 's/: *$//')
    done
}

install_login() {
    local tmp
    PERSON=${SUDO_USER:-}
    if [ "$EUID" -ne 0 ]; then PERSON=$(id -un); fi
    [ -n "$PERSON" ] && [ "$PERSON" != root ] || fail 'Run this with sudo from your own account, not as root.'
    PERSON_HOME=$(getent passwd "$PERSON" | cut -d: -f6)
    [ "$EUID" -eq 0 ] || PERSON_HOME=$HOME
    preflight
    umask 022
    mkdir -p "$(dirname "$SHARE")" "$(dirname "$WRAPPER")" "$STATE"
    chmod 700 "$STATE"
    tmp=$(mktemp -d "$SHARE.XXXXXX")
    # shellcheck disable=SC2064 # the path is fixed now
    trap "rm -rf '$tmp'" EXIT
    cp -R "$REPO/config/quickshell" "$tmp/quickshell"
    # The repository's own generated file, never the copy in the home folder.
    cp "$REPO/assets/login/Accent.qml" "$tmp/quickshell/Accent.qml"
    # The boot animation goes on in the login, with the boot theme's own pictures.
    cp -R "$REPO/assets/login/intro" "$tmp/quickshell/intro"
    cp "$REPO/assets/plymouth/hyprveil-atelie/"loop-{90..119}.png "$tmp/quickshell/intro/"
    cp "$REPO/assets/login/greetd-client.py" "$REPO/assets/login/scale.py" "$REPO/assets/login/boot-hold.sh" "$tmp/"
    copy_fonts "$tmp/fonts"
    {
        printf '# Written by hyprveil login --install.\nmonitor = , preferred, auto, 1\ninput {\n'
        keyboard "$PERSON_HOME"
        cat <<'CONF'
}
misc {
    disable_hyprland_logo = true
    disable_splash_rendering = true
    # The boot animation's background, until the login screen covers it.
    background_color = rgb(151619)
}
cursor {
    # The login screen brings it back once it is on.
    invisible = true
}
animations {
    enabled = false
}
ecosystem {
    no_update_news = true
    no_donation_nag = true
}
layerrule = no_anim on, match:namespace hyprveil-login
exec-once = for i in 1 2 3 4 5 6 7 8; do hyprctl dismissnotify; sleep 0.15; done
exec-once = /usr/share/hyprveil-login/scale.py; env $HYPRVEIL_LOGIN_SHELL quickshell -p /usr/share/hyprveil-login/quickshell/greeter.qml 2>&1 | systemd-cat -t hyprveil-login; hyprctl dispatch exit
CONF
    } > "$tmp/hyprland.conf"
    chmod -R u=rwX,go=rX "$tmp"
    chmod 755 "$tmp/greetd-client.py" "$tmp/scale.py" "$tmp/boot-hold.sh"
    # Everything is ready; from here on it is only renames and one unit switch.
    installed || { [ ! -f "$CONFIG" ] || cp -a "$CONFIG" "$STATE/config.toml"; printf '%s\n' "$PREVIOUS" > "$STATE/previous"; }
    rm -rf "$SHARE"
    mv "$tmp" "$SHARE"
    install -m 755 "$REPO/assets/login/hyprveil-login" "$WRAPPER"
    mkdir -p "$SHARED" "$(dirname "$CONFIG")"
    chmod 755 "$SHARED"
    [ "$EUID" -ne 0 ] || chown "$PERSON:" "$SHARED"
    as_person env HYPRVEIL_LOGIN_SHARED="$SHARED" bash "$REPO/config/hypr/scripts/login-sync.sh" \
        || printf 'Login: the wallpaper will follow the next time you change it.\n' >&2
    printf '[terminal]\nvt = 1\n\n[default_session]\ncommand = "/usr/libexec/hyprveil-login"\nuser = "greetd"\n' > "$CONFIG"
    # Between the boot animation and the login the screen would go black. As GDM does,
    # Plymouth releases the graphics card but leaves its picture up until the login is
    # drawn. The unit is wanted by plymouth-quit itself, so Plymouth also ends when the
    # computer starts without a login screen.
    local dropin
    for dropin in "${DROPINS[@]}"; do mkdir -p "$(dirname "$dropin")"; done
    cat > "$HOLD" <<'UNIT'
[Unit]
Description=End the boot animation once the Hyprveil login is on screen
After=plymouth-quit.service

[Service]
ExecStart=/usr/share/hyprveil-login/boot-hold.sh
UNIT
    printf '[Unit]\nAfter=plymouth-quit.service\n' > "${DROPINS[0]}"
    printf '[Unit]\nWants=hyprveil-boot-hold.service\n\n[Service]\nExecStart=\nExecStart=-/usr/bin/plymouth deactivate\n' > "${DROPINS[1]}"
    printf '[Service]\nExecStart=\nExecStart=/usr/bin/true\n' > "${DROPINS[2]}"
    [ -n "$ROOT" ] || restorecon -RF "$SHARE" "$WRAPPER" "$SHARED" "$CONFIG" "$HOLD" "${DROPINS[@]}" 2>/dev/null || true
    systemctl enable --force greetd.service
    [ "$(current_unit)" = greetd.service ] || { systemctl enable --force "$PREVIOUS" || true; fail "greetd could not be enabled; $PREVIOUS stays."; }
    printf 'The Hyprveil login screen starts at the next boot.\nTo go back: sudo ./hyprveil login --restore\n'
}

restore_login() {
    installed || fail 'Nothing to restore: the Hyprveil login screen is not installed.'
    local previous
    previous=$(cat "$STATE/previous")
    unit_ok "$previous" || fail "Unrecognized login service: $previous"
    [ -f "$ROOT/usr/lib/systemd/system/$previous" ] || [ -f "$ROOT/etc/systemd/system/$previous" ] \
        || fail "$previous is no longer installed; the current login screen was kept."
    systemctl enable --force "$previous"
    [ "$(current_unit)" = "$previous" ] || fail "$previous could not be enabled; nothing else was changed."
    if [ -f "$STATE/config.toml" ]; then cp -a "$STATE/config.toml" "$CONFIG"; else rm -f "$CONFIG"; fi
    rm -rf "$SHARE" "$SHARED" "$STATE"
    rm -f "$WRAPPER" "$HOLD" "${DROPINS[@]}"
    local dropin
    for dropin in "${DROPINS[@]}"; do rmdir "$(dirname "$dropin")" 2>/dev/null || true; done
    printf '%s is back from the next boot. The greetd package was kept.\n' "$previous"
}

case "$mode" in
    --preview) preview ;;
    --status)
        printf 'Enabled: %s\n' "$(current_unit || printf none)"
        if installed; then printf 'Hyprveil login: installed; restores %s\n' "$(cat "$STATE/previous" 2>/dev/null || printf '(needs sudo to read)')"
        elif [ -d "$SHARE" ]; then printf 'Hyprveil login: installed\n'
        else printf 'Hyprveil login: not installed\n'; fi ;;
    --install|--restore)
        [ "$EUID" -eq 0 ] || [ -n "$ROOT" ] || { printf 'Run this explicit operation with sudo.\n' >&2; exit 1; }
        if [ "$mode" = --install ]; then install_login; else restore_login; fi ;;
esac
