#!/usr/bin/env bash
# The parts of `hyprveil apps` that decide something, without installing anything.
set -euo pipefail

REPO="$(cd "$(dirname "$0")/.." && pwd)"
TOOL="$REPO/scripts/13-personal-apps.sh"
fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }
check() {
    local got
    got=$("$TOOL" --graphics <<<"$2")
    [ "$got" = "$1" ] || fail "expected $1 but got $got for: $2"
}

check nvidia '01:00.0 VGA compatible controller [0300]: NVIDIA Corporation AD104 [GeForce RTX 4070] [10de:2786] (rev a1)'
check nvidia '01:00.0 VGA compatible controller [0300]: NVIDIA Corporation TU116 [GeForce GTX 1660] [10de:2184]'
check nvidia '01:00.0 VGA compatible controller [0300]: NVIDIA Corporation Device [10de:2f04]'
check nvidia-580 '01:00.0 VGA compatible controller [0300]: NVIDIA Corporation GP107 [GeForce GTX 1050 Ti] [10de:1c82]'
check nvidia-580 '02:00.0 3D controller [0302]: NVIDIA Corporation GM108M [GeForce 940MX] [10de:134d]'
check nvidia-470 '01:00.0 VGA compatible controller [0300]: NVIDIA Corporation GK107 [GeForce GTX 650] [10de:0fc6]'
check nvidia-old '01:00.0 VGA compatible controller [0300]: NVIDIA Corporation GF108 [GeForce GT 430] [10de:0de1]'
check amd '03:00.0 VGA compatible controller [0300]: Advanced Micro Devices, Inc. [AMD/ATI] Navi 33 [1002:7480]'
check intel '00:02.0 VGA compatible controller [0300]: Intel Corporation Alder Lake-P [8086:46a6]'
check none '00:0f.0 VGA compatible controller [0300]: VMware SVGA II Adapter [15ad:0405]'
check nvidia "$(printf '00:02.0 VGA compatible controller [0300]: Intel Corporation Raptor Lake [8086:a7a0]\n01:00.0 3D controller [0302]: NVIDIA Corporation AD107M [GeForce RTX 4060] [10de:28e0]')"
# The sound chip of a card is not a card.
check none '01:00.1 Audio device [0403]: NVIDIA Corporation AD104 Audio [10de:22bc]'

"$TOOL" --preview | grep -Fx 'Remove Firefox' >/dev/null || fail "the preview does not list the choices"
if "$TOOL" </dev/null >/dev/null 2>&1; then fail "it ran without anybody to ask"; fi
grep -F -- '--no-autoremove firefox' "$TOOL" >/dev/null || fail "removing Firefox would take other packages along"
printf 'OK: personal apps detect the card and never act unasked\n'
