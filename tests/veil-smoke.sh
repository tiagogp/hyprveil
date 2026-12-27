#!/usr/bin/env bash
# The veils: every one the shell knows has its still picture, the catalog offers
# them, and an old settings file learns that they move.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
fail() { printf 'veil: %s\n' "$*" >&2; exit 1; }

mapfile -t names < <(sed -nE 's/^ +([a-z]+): \{ name: "V.*$/\1/p' "$ROOT/config/quickshell/Services/Veils.qml")
[ "${#names[@]}" -ge 4 ] || fail "Veils.qml names ${#names[@]} veils"
for name in "${names[@]}"; do [ -s "$ROOT/config/hypr/wallpapers/veu-$name.jpg" ] || fail "no still for $name"; done
[ -s "$ROOT/config/quickshell/shaders/veil.frag.qsb" ] || fail "the shader was not compiled"

export HOME="$TMP" HYPRVEIL_STATE_HOME="$TMP/state" HYPRVEIL_WALLPAPER_DIR="$TMP/none" HYPRVEIL_ACCENT_HELPER=/bin/false
listed=$("$ROOT/config/hypr/scripts/wallpaper.sh" list)
[ "$(jq '.veils | length' <<<"$listed")" = "${#names[@]}" ] || fail "the catalog does not offer every veil"
jq -e 'all(.veils[]; test("/hypr/wallpapers/veu-[a-z]+\\.jpg$"))' <<<"$listed" >/dev/null || fail "a veil path the shell would not recognize"

# Static wallpapers appear in the regular image grid, not the animated veils.
for name in 01-Veu 02-Dunas-ao-anoitecer 03-Mar-de-nevoa 04-Luz-em-dither 05-Litoral-de-vidro; do
    path="$ROOT/config/hypr/wallpapers/still/$name.png"
    [ -s "$path" ] || fail "missing still wallpaper $name"
    jq -e --arg path "$path" '.images | index($path) != null' <<<"$listed" >/dev/null || fail "still not listed: $name"
    jq -e --arg path "$path" '.veils | index($path) == null' <<<"$listed" >/dev/null || fail "still incorrectly marked live: $name"
done

store="$ROOT/config/hypr/scripts/settings-store.sh"
printf '{"version":1}\n' > "$TMP/state/settings.json"
"$store" get | jq -e '.wallpaper.live == true' >/dev/null || fail "veils do not move by default"
"$store" set '{"wallpaper":{"live":false}}'
"$store" get | jq -e '.wallpaper.live == false' >/dev/null || fail "the choice to keep them still was lost"
echo "veil: ok"
