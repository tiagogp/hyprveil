#!/usr/bin/env bash
# Native plugin load/prompt exercise ONLY in a disposable Fedora container.
# Does not run the boot installer, dracut or any real bootloader operation.
set -euo pipefail
fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }
[ "${1:-}" = --disposable-container ] && [ "$#" -eq 1 ] \
    || fail 'This test requires --disposable-container; never run against the host session.'
if [ "$EUID" -ne 0 ] || [ "$(uname -s)" != Linux ] \
    || { [ ! -e /.dockerenv ] && [ ! -e /run/.containerenv ]; }; then
    fail 'A disposable Linux container running as root is required.'
fi
[ -n "${DISPLAY:-}" ] && [ -t 0 ] || fail 'Run under Xvfb and script(1) for a disposable display and PTY.'
REPO="$(cd "$(dirname "$0")/.." && pwd)"
TMP=$(mktemp -d /tmp/hyprveil-plymouth-runtime.XXXXXX)
daemon='' request=''
cleanup() {
    local status=$?
    trap - EXIT
    if [ -n "$daemon" ]; then
        timeout 2 plymouth quit >/dev/null 2>&1 || true
        kill -TERM "$daemon" 2>/dev/null || true
        wait "$daemon" 2>/dev/null || true
    fi
    [ -z "$request" ] || { kill -TERM "$request" 2>/dev/null || true; wait "$request" 2>/dev/null || true; }
    [ ! -f "$TMP/debug.log" ] || cat "$TMP/debug.log"
    rm -rf "$TMP"
    exit "$status"
}
trap cleanup EXIT
! timeout 1 plymouth --ping >/dev/null 2>&1 || fail 'An existing daemon is active; refusing to interfere.'
mkdir -p /usr/share/plymouth/themes
cp -R "$REPO/assets/plymouth/hyprveil-atelie" /usr/share/plymouth/themes/
plymouthd --no-daemon --debug --debug-file="$TMP/debug.log" --no-boot-log \
    --mode=boot --tty=/dev/tty --graphical-boot \
    --kernel-command-line='quiet rhgb plymouth.force-splash plymouth.splash=hyprveil-atelie' \
    >"$TMP/daemon.log" 2>&1 &
daemon=$!
ready=0
for _ in {1..40}; do
    if timeout 1 plymouth --ping >/dev/null 2>&1; then ready=1; break; fi
    kill -0 "$daemon" 2>/dev/null || { cat "$TMP/daemon.log" >&2; fail 'Daemon exited early.'; }
    sleep .1
done
[ "$ready" = 1 ] || fail 'Daemon did not answer.'
timeout 3 plymouth show-splash
sleep .3
timeout 3 plymouth display-message --text='Hyprveil runtime test'
timeout 3 plymouth ask-for-password --prompt='Test disk password (no real disk)' >"$TMP/answer" 2>/dev/null &
request=$!
sleep .4
kill -0 "$daemon" || fail 'Daemon crashed while showing the password prompt.'
kill -0 "$request" || fail 'The password prompt ended without an answer.'
timeout 3 plymouth quit
for _ in {1..30}; do
    kill -0 "$daemon" 2>/dev/null || break
    sleep .1
done
! kill -0 "$daemon" 2>/dev/null || fail 'Daemon did not exit after quit.'
wait "$daemon"
daemon=
wait "$request" || true
request=
# A text fallback must never count as a successful graphical plugin test.
grep -E 'opened renderer plugin .*renderers/x11\.so' "$TMP/debug.log" >/dev/null || fail 'X11 renderer was not opened.'
grep -F "Loading boot splash theme '/usr/share/plymouth/themes//hyprveil-atelie/hyprveil-atelie.plymouth'" "$TMP/debug.log" >/dev/null || fail 'The Ateliê theme was not loaded.'
grep -F 'executing script file' "$TMP/debug.log" >/dev/null || fail 'The theme script did not run.'
grep -F 'starting boot animation' "$TMP/debug.log" >/dev/null || fail 'Theme failed to start its native view.'
# A mistake in the theme's script is only a message to Plymouth, which then shows nothing.
! grep -hE 'Parser error|Unrecognized|Error opening' "$TMP/debug.log" "$TMP/daemon.log" || fail 'The theme script has errors.'
printf 'PASS: native Plymouth script load, graphical X11 renderer, message, password prompt and clean quit. Not a VM boot or disk-unlock test.\n'
