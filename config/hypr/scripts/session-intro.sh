#!/usr/bin/env bash
# Claim one short introduction per compositor session; hot reloads stay quiet.
set -euo pipefail
runtime=${XDG_RUNTIME_DIR:-}
session=${HYPRLAND_INSTANCE_SIGNATURE:-${WAYLAND_DISPLAY:-}}
[ -n "$runtime" ] && [ -d "$runtime" ] && [ -n "$session" ] || exit 0
read -r session_key _ <<<"$(printf '%s' "$session" | cksum)"
intro_dir="$runtime/hyprveil/intro"
mkdir -p "$intro_dir"
chmod 700 "$runtime/hyprveil" "$intro_dir"
# Some mkdir implementations report success after losing a concurrent EEXIST
# race (uutils/coreutils#13970). Serialize the claim with the existing flock
# dependency; the directory marker still suppresses later hot reloads.
exec 9>"$intro_dir/$session_key.lock"
flock -n 9 || exit 0
mkdir "$intro_dir/$session_key" 2>/dev/null || exit 0
state_home=${HYPRVEIL_STATE_HOME:-${XDG_STATE_HOME:-$HOME/.local/state}/hyprveil}
[ "$(cat "$state_home/motion-profile" 2>/dev/null || true)" != reduced ] || exit 0
printf 'welcome\n'
