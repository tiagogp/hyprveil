#!/usr/bin/env bash
# Tell systemd that a graphical session is running.
#
# The desktop portal (file pickers, screen sharing in OBS, Discord and browsers)
# only starts inside graphical-session.target, and a Hyprland started straight
# from a login screen never reaches it. That target cannot be started by hand, so
# a small unit that needs it runs for as long as this compositor does.
set -uo pipefail

command -v systemctl >/dev/null 2>&1 || exit 0
dbus-update-activation-environment --systemd WAYLAND_DISPLAY DISPLAY HYPRLAND_INSTANCE_SIGNATURE \
    XDG_CURRENT_DESKTOP XDG_SESSION_TYPE 2>/dev/null || true
# uwsm, or a second run of this script, already did it.
if systemctl --user is-active graphical-session.target >/dev/null 2>&1; then exit 0; fi

# At login this runs before Hyprland has finished announcing itself.
pid=
for _ in {1..50}; do
    pid=$(hyprctl instances -j 2>/dev/null \
        | jq -r --arg id "${HYPRLAND_INSTANCE_SIGNATURE:-}" '.[] | select(.instance == $id) | .pid' 2>/dev/null)
    [ -z "$pid" ] || break
    sleep 0.2
done
[[ "$pid" =~ ^[0-9]+$ ]] || { printf 'Session: the running Hyprland was not found.\n' >&2; exit 1; }
systemctl --user reset-failed hyprveil-session.service 2>/dev/null || true
exec systemd-run --user --quiet --collect --unit=hyprveil-session \
    --description="Hyprveil graphical session" \
    --property=BindsTo=graphical-session.target --property=Before=graphical-session.target \
    --property=Wants=graphical-session-pre.target --property=After=graphical-session-pre.target \
    tail --pid="$pid" -f /dev/null
