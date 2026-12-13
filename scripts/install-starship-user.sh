#!/usr/bin/env bash
# Fedora may lack Starship. Use the verified upstream binary in the user's PATH.
set -euo pipefail

BIN_DIR="$HOME/.local/bin"
if command -v starship >/dev/null || [ -x "$BIN_DIR/starship" ]; then
    exit 0
fi

version=1.27.0
arch=$(uname -m)
# Digests published with the upstream release assets.
case "$arch" in
    x86_64) digest=10c8eb4cb3b761d9bf59ea828444c2dab36c900b7d69a69e08814b286969df89 ;;
    aarch64) digest=341f5cbf24699fa0b27ec88965ad25f862ea09e15d35a543fd6ffdff1d2aa00d ;;
    *) printf 'No verified Starship release asset for %s.\n' "$arch" >&2; exit 1 ;;
esac

mkdir -p -- "$BIN_DIR"
scratch=$(mktemp -d "$BIN_DIR/.starship-install.XXXXXX")
trap 'rm -f -- "$scratch/release.tar.gz" "$scratch/starship"; rmdir -- "$scratch"' EXIT
curl --fail --silent --show-error --location --proto '=https' --max-time 90 \
    "https://github.com/starship/starship/releases/download/v$version/starship-$arch-unknown-linux-musl.tar.gz" \
    -o "$scratch/release.tar.gz"
printf '%s  %s\n' "$digest" "$scratch/release.tar.gz" | sha256sum --check --status
tar -xzf "$scratch/release.tar.gz" -C "$scratch" starship
chmod 755 "$scratch/starship"
"$scratch/starship" --version
if ! ln -T -- "$scratch/starship" "$BIN_DIR/starship" && [ ! -x "$BIN_DIR/starship" ]; then
    exit 1
fi
