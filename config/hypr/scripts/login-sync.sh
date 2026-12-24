#!/usr/bin/env bash
# Hand the wallpaper, accent and photo to the login screen, which cannot read a
# home folder. Does nothing unless `hyprveil login --install` made the folder
# and gave it to this user.
set -uo pipefail
target="${HYPRVEIL_LOGIN_SHARED:-/var/lib/hyprveil-login}"
[ -d "$target" ] && [ -w "$target" ] && [ -O "$target" ] || exit 0
state="${HYPRVEIL_STATE_HOME:-${XDG_STATE_HOME:-$HOME/.local/state}/hyprveil}"
config="${HYPRVEIL_CONFIG_HOME:-${XDG_CONFIG_HOME:-$HOME/.config}}"
umask 022

put() { # name; content on stdin
    local tmp
    tmp=$(mktemp "$target/.$1.XXXXXX") || return 1
    if cat > "$tmp" && [ -s "$tmp" ]; then chmod 644 "$tmp"; mv -f "$tmp" "$target/$1"; else rm -f "$tmp"; return 1; fi
}

image=$(jq -r '.lock.wallpaperPath // empty' "$state/settings.json" 2>/dev/null)
[ -r "$image" ] || image=$(jq -r '.fallback.path // empty' "$state/wallpapers.json" 2>/dev/null)
[ -r "$image" ] || image="$config/hypr/wallpaper-default.jpg"
if [ -r "$image" ]; then
    stamp="$image $(stat -Lc '%Y %s' "$image")"
    if [ ! -s "$target/wallpaper" ] || [ "$(cat "$target/.source" 2>/dev/null)" != "$stamp" ]; then
        # It ends up blurred, so a smaller copy is enough and loads at once.
        { magick "${image}[0]" -auto-orient -resize '1920x1920>' -quality 88 jpg:- 2>/dev/null || cat "$image"; } | put wallpaper \
            && printf '%s\n' "$stamp" | put .source
    fi
fi
# A veil moves there too, so the login has to know which one it is.
if [[ "$image" =~ /hypr/wallpapers/veu-([a-z]+)\.jpg$ ]] && ! jq -e '.wallpaper.live == false' "$state/settings.json" >/dev/null 2>&1; then printf '%s\n' "${BASH_REMATCH[1]}" | put veil; else rm -f "$target/veil"; fi
sed -nE 's/^.*property color (accent|accentOnChrome): *"(#[0-9a-fA-F]{6})".*$/\2/p' "$config/quickshell/Accent.qml" 2>/dev/null \
    | paste -sd' ' | put accent
id -un | put owner
cat "$state/motion-profile" 2>/dev/null | put motion-profile || rm -f "$target/motion-profile"
"$(dirname "${BASH_SOURCE[0]}")/glass.sh" get 2>/dev/null | put glass
for face in "$HOME/.face" "$HOME/.face.icon"; do
    if [ -r "$face" ]; then put face < "$face"; break; fi
done
exit 0
