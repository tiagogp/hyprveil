#!/usr/bin/env bash
# Lock the session.
#
# Prefers the Quickshell lock, falls back to hyprlock. The fallback is the whole
# point of this script: a lock screen that fails to appear is not an
# inconvenience, it is an unlocked machine, so anything short of positive
# confirmation that the shell locked has to fall through.
#
# The reverse failure matters too. ext-session-lock keeps the session locked if
# the lock client dies without unlocking — deliberately, so a crashed locker
# cannot expose the desktop. That also means a bug in Lock.qml locks the user
# out, which is why hyprlock stays installed and why this script never assumes
# the shell is healthy.
set -uo pipefail

# Injectable so the branch tests can never reach a real shell or a real locker.
# This is not premature generality: testing the "Quickshell is missing" branch by
# removing a mock from PATH finds the REAL qs one directory later and locks the
# developer's session. That happened.
QS_BIN="${HYPRVEIL_QS_BIN:-qs}"
HYPRLOCK_BIN="${HYPRVEIL_HYPRLOCK_BIN:-hyprlock}"
QS_CONFIG="${HYPRVEIL_CONFIG_HOME:-${XDG_CONFIG_HOME:-$HOME/.config}}/quickshell/shell.qml"

log() { printf 'Lock: %s\n' "$*" >&2; }

run_hyprlock() {
    local state_home config image tmp status
    state_home=${HYPRVEIL_STATE_HOME:-${XDG_STATE_HOME:-$HOME/.local/state}/hyprveil}
    config=${HYPRVEIL_HYPRLOCK_CONFIG:-$HOME/.config/hypr/hyprlock.conf}
    # Read atomic settings directly: a broken settings helper must not delay a
    # lock. A private alias keeps image names out of Hyprlang configuration.
    image=$(jq -r '.lock.wallpaperPath // empty' "$state_home/settings.json" 2>/dev/null) || image=
    if [ -z "$image" ] || [ ! -r "$image" ]; then
        image=$(jq -r '.fallback.path // empty' "$state_home/wallpapers.json" 2>/dev/null) || image=
    fi
    [ -n "$image" ] && [ -r "$image" ] && [ -r "$config" ] || exec "$HYPRLOCK_BIN"
    tmp=$(mktemp -d /tmp/hyprveil-lock.XXXXXX) || exec "$HYPRLOCK_BIN"
    chmod 700 "$tmp"
    if ! ln -s "$image" "$tmp/wallpaper" || ! awk -v wallpaper="$tmp/wallpaper" '
        /^[ \t]*path[ \t]*=[ \t]*screenshot[ \t]*$/ {
            print "    path = " wallpaper; changed = 1; next
        }
        { print }
        END { if (!changed) exit 1 }
    ' "$config" > "$tmp/config"; then
        rm -rf "$tmp"
        exec "$HYPRLOCK_BIN"
    fi
    # User configuration is never rewritten. Only the shipped screenshot slot
    # is replaced in a private, ephemeral copy; cleanup follows locker exit.
    trap 'rm -rf "$tmp"' EXIT
    "$HYPRLOCK_BIN" --config "$tmp/config"
    status=$?
    exit "$status"
}

fallback() {
    if command -v "$HYPRLOCK_BIN" >/dev/null 2>&1; then
        log "$1; falling back to hyprlock"
        run_hyprlock
    fi
    # Nothing can lock the session. Say so loudly rather than exiting 0, which
    # hypridle would read as success and never retry.
    log "$1, and hyprlock is not installed — the session is NOT locked"
    exit 1
}

# Already locked by hyprlock: do not stack a second locker on top.
pidof hyprlock >/dev/null 2>&1 && exit 0

command -v "$QS_BIN" >/dev/null 2>&1 || fallback "Quickshell is not installed"

# `qs ipc call` fails if no instance is running, if the target is missing, or if
# the shell is wedged. All three mean the same thing here.
state=$(QS_CONFIG_PATH="$QS_CONFIG" timeout 5 env -u QS_CONFIG_NAME -u QS_MANIFEST \
    "$QS_BIN" ipc call lock lock 2>/dev/null) || fallback "the shell did not answer"
# Setting `locked` requests the protocol; only `secure` confirms that the
# compositor accepted it. Give that asynchronous acknowledgement a bounded wait.
if [ "$state" = locking ]; then
    deadline=$((SECONDS + 8))
    while [ "$SECONDS" -lt "$deadline" ]; do
        sleep 0.1
        state=$(QS_CONFIG_PATH="$QS_CONFIG" timeout 1 env -u QS_CONFIG_NAME -u QS_MANIFEST \
            "$QS_BIN" ipc call lock isLocked 2>/dev/null) \
            || {
                # 124 is timeout's: busy drawing the lock, on a slow machine, is
                # not gone. The deadline still bounds the wait.
                [ "$?" -eq 124 ] || fallback "the shell stopped answering while locking"
                state=locking
            }
        [ "$state" != locking ] || continue
        break
    done
fi
[ "$state" = locked ] || fallback "the shell did not confirm the lock"

exit 0
