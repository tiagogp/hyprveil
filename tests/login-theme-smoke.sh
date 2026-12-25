#!/usr/bin/env bash
# The login screen installer against a fake system root: it must keep the
# previous login restorable, never copy the person's QML, and undo itself.
set -euo pipefail
REPO="$(cd "$(dirname "$0")/.." && pwd)"
TMP=$(mktemp -d "${TMPDIR:-/tmp}/hyprveil-login.XXXXXX")
trap 'rm -rf "$TMP"' EXIT
fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }
[ "$EUID" -ne 0 ] || { printf 'SKIP: run as a normal user\n'; exit 0; }

R="$TMP/root"; export HOME="$TMP/home" HYPRVEIL_LOGIN_ROOT="$R" HYPRVEIL_STATE_HOME="$TMP/home/.local/state/hyprveil"
unset XDG_CONFIG_HOME XDG_STATE_HOME HYPRVEIL_CONFIG_HOME
mkdir -p "$R"/{usr/bin,usr/libexec,usr/share,usr/lib/systemd/system,etc/systemd/system,etc/greetd,var/lib,run} \
    "$HYPRVEIL_STATE_HOME" "$HOME/.config/hypr" "$HOME/.config/quickshell" "$TMP/bin"
for t in greetd agreety quickshell start-hyprland python3; do printf '#!/bin/sh\n' > "$R/usr/bin/$t"; chmod +x "$R/usr/bin/$t"; done
touch "$R/usr/lib/systemd/system/"{greetd,gdm}.service
ln -s /usr/lib/systemd/system/gdm.service "$R/etc/systemd/system/display-manager.service"
printf 'original\n' > "$R/etc/greetd/config.toml"
cat > "$TMP/bin/systemctl" <<'MOCK'
#!/bin/sh
[ "$1 $2" = "enable --force" ] || exit 1
[ -z "${BROKEN:-}" ] || [ "$3" != greetd.service ] || exit 0
ln -sfn "/usr/lib/systemd/system/$3" "$HYPRVEIL_LOGIN_ROOT/etc/systemd/system/display-manager.service"
MOCK
printf 'font\n' > "$TMP/home/Geist.ttf"
printf '#!/bin/sh\necho "%s: "\n' "$TMP/home/Geist.ttf" > "$TMP/bin/fc-list"
chmod +x "$TMP/bin/"*; export PATH="$TMP/bin:$PATH"
printf 'wall\n' > "$HOME/wall.jpg"; printf 'photo\n' > "$HOME/.face"
printf '{"fallback":{"path":"%s"}}\n' "$HOME/wall.jpg" > "$HYPRVEIL_STATE_HOME/wallpapers.json"
printf 'kb_layout=br\nkb_variant=abnt2\n' > "$HYPRVEIL_STATE_HOME/setup.conf"
printf 'singleton { readonly property color accent: "#112233"\n readonly property color accentOnChrome: "#445566"\n evil }\n' > "$HOME/.config/quickshell/Accent.qml"
T="$REPO/scripts/12-login-theme.sh"
dm() { basename "$(readlink "$R/etc/systemd/system/display-manager.service")"; }
tree() { (cd "$R" && find . \( -type f -o -type l \) | sort); }

before=$(tree)
preview=$(bash "$T" --preview)
grep -q 'gdm.service -> greetd' <<<"$preview" || fail "preview does not name the change"
[ "$(tree)" = "$before" ] || fail "preview wrote something"

bash "$T" --install >/dev/null
S="$R/usr/share/hyprveil-login"
[ "$(dm)" = greetd.service ] || fail "greetd was not enabled"
grep -q evil "$S/quickshell/Accent.qml" && fail "the login runs QML from the home folder"
[ -f "$S/quickshell/greeter.qml" ] && [ -f "$S/fonts/Geist.ttf" ] || fail "the greeter or its fonts are missing"
for line in 'kb_layout = br' 'kb_variant = abnt2'; do
    grep -q "$line" "$S/hyprland.conf" || fail "the keyboard layout was not carried over"
done
grep -q '/usr/libexec/hyprveil-login' "$R/etc/greetd/config.toml" || fail "greetd does not run the greeter"
grep -q 'exec agreety' "$R/usr/libexec/hyprveil-login" || fail "no text login behind the graphical one"
[ -s "$S/quickshell/intro/loop-119.png" ] && [ -s "$S/quickshell/intro/leave-47.png" ] || fail "the end of the boot animation is missing"
U="$R/etc/systemd/system"
# Plymouth is only told to let go, so something must end it on every kind of boot.
grep -q 'plymouth deactivate' "$U/plymouth-quit.service.d/hyprveil.conf" \
    && grep -q '^Wants=hyprveil-boot-hold.service' "$U/plymouth-quit.service.d/hyprveil.conf" \
    && [ -f "$U/hyprveil-boot-hold.service" ] && [ -x "$S/boot-hold.sh" ] || fail "nothing would end the boot animation"
D="$R/var/lib/hyprveil-login"
[ "$(cat "$D/accent")" = '#112233 #445566' ] && [ -s "$D/wallpaper" ] && [ -s "$D/face" ] || fail "the desktop's look was not shared"
[ ! -e "$D/veil" ] || fail 'a plain picture was announced as a veil'
# A second install must not record the greeter itself as the thing to restore.
printf 'kb_layout=us;exec-once\n' > "$HYPRVEIL_STATE_HOME/setup.conf"
bash "$T" --install >/dev/null
[ "$(cat "$R/var/lib/hyprveil-login-restore/previous")" = gdm.service ] || fail "reinstalling lost the previous login"
grep -A3 '^input' "$S/hyprland.conf" | grep -q 'exec-once' && fail "an invalid layout reached the greeter's configuration"

# Someone who never ran setup gets the system's keyboard, not a silent failure.
rm "$HYPRVEIL_STATE_HOME/setup.conf"
printf '        Option "XkbLayout" "pt"\n' > "$TMP/00-keyboard.conf"
HYPRVEIL_KEYBOARD_FILE="$TMP/00-keyboard.conf" bash "$T" --install >/dev/null || fail "the install needs a saved setup"
grep -q 'kb_layout = pt' "$S/hyprland.conf" || fail "the system's keyboard was not used"

# The wrapper: graphics card, software rendering, then a text login.
W="$TMP/wrapper"; mkdir -p "$W"
cat > "$W/start-hyprland" <<'MOCK'
#!/bin/sh
mode=card; [ -z "${QT_QUICK_BACKEND:-}" ] || mode=qt; [ -z "${LIBGL_ALWAYS_SOFTWARE:-}" ] || mode=soft; [ -z "${HYPRVEIL_LOGIN_SHELL:-}" ] || mode=mesa
echo "$mode" >> "$TRACE"
[ "${WORKS:-}" != "$mode" ] || touch "$HYPRVEIL_LOGIN_READY"
MOCK
# shellcheck disable=SC2016 # expands in the fake program, not here
printf '#!/bin/sh\necho text >> "$TRACE"\n' > "$W/agreety"
printf '#!/bin/sh\ncat >/dev/null\n' > "$W/systemd-cat"
# shellcheck disable=SC2016 # expands in the fake program, not here
printf '#!/bin/sh\necho "${VIRT:-none}"\n' > "$W/systemd-detect-virt"
chmod +x "$W"/*
wrapper() { : > "$TMP/trace"; env -u QT_QUICK_BACKEND -u LIBGL_ALWAYS_SOFTWARE PATH="$W:$PATH" TRACE="$TMP/trace" XDG_RUNTIME_DIR="$W" WORKS="$1" bash "$R/usr/libexec/hyprveil-login"; paste -sd' ' "$TMP/trace"; }
[ "$(wrapper card)" = card ] || fail "a working login screen was followed by another"
[ "$(wrapper soft)" = 'card mesa qt soft' ] || fail "software rendering was not tried"
[ "$(wrapper no)" = 'card mesa qt soft text' ] || fail "no text login after every failure"
[ "$(VIRT=vmware wrapper mesa)" = mesa ] || fail "VMware did not start with the drawn-in-software login"
# greetd joins the command and gives it to a shell.
grep -q 'root.quoted("exec systemd-cat' "$REPO/config/quickshell/greeter.qml" || fail "the session command is not quoted for greetd"

bash "$T" --restore >/dev/null
[ "$(dm)" = gdm.service ] || fail "the previous login did not come back"
[ "$(cat "$R/etc/greetd/config.toml")" = original ] || fail "greetd's own configuration was not restored"
[ "$(tree)" = "$before" ] || fail "restore left files behind: $(diff <(tree) <(printf '%s\n' "$before"))"
bash "$T" --restore >/dev/null 2>&1 && fail "restoring twice reported success"

# greetd's length and body may arrive in any number of pieces.
cat > "$TMP/split.py" <<'PY'
import json, os, socket, struct, subprocess, sys, time
path = sys.argv[2]
server = socket.socket(socket.AF_UNIX); server.bind(path); server.listen()
client = subprocess.Popen([sys.executable, sys.argv[1]], env={**os.environ, "GREETD_SOCK": path},
                          stdin=subprocess.PIPE, stdout=subprocess.PIPE)
link, _ = server.accept()
client.stdin.write(b'{"type": "create_session", "username": "ana"}\n'); client.stdin.flush()
size = struct.unpack("=I", link.recv(4))[0]
assert json.loads(link.recv(size)) == {"type": "create_session", "username": "ana"}
reply = json.dumps({"type": "auth_message", "auth_message": "Senha:"}).encode()
for byte in struct.pack("=I", len(reply)) + reply:
    link.sendall(bytes([byte])); time.sleep(0.002)
assert json.loads(client.stdout.readline())["auth_message"] == "Senha:"
link.close(); client.stdin.write(b'{"type": "cancel_session"}\n'); client.stdin.close()
assert client.wait(5) == 1
PY
python3 "$TMP/split.py" "$REPO/assets/login/greetd-client.py" "$TMP/greetd.sock" || fail "a response in pieces was misread"

BROKEN=1 bash "$T" --install >/dev/null 2>&1 && fail "a failed switch reported success"
[ "$(dm)" = gdm.service ] || fail "a failed switch left no login"
rm "$R/usr/bin/agreety"
bash "$T" --preview >/dev/null 2>&1 && fail "a missing greetd was not reported"
printf 'OK: the login screen installs from root-owned files, keeps a text fallback and restores the previous one\n'
