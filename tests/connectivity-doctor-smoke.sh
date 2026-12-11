#!/usr/bin/env bash
# Readiness must reflect service and hardware state, not just installed tools.
set -euo pipefail
REPO="$(cd "$(dirname "$0")/.." && pwd)"
TMP=$(mktemp -d "${TMPDIR:-/tmp}/hyprveil-doctor.XXXXXX")
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/bin"
export PATH="$TMP/bin:$PATH"
export HYPRVEIL_SYSFS_ROOT="$TMP/sys"
cat > "$TMP/bin/gdbus" <<'MOCK'
#!/usr/bin/env bash
if [[ "$*" == *NameHasOwner* ]]; then
    printf '(%s,)\n' "${MOCK_SERVICE:-true}"
else
    exit 1
fi
MOCK
cat > "$TMP/bin/nmcli" <<'MOCK'
#!/usr/bin/env bash
printf '%s\n' "${MOCK_WIFI:-wifi}"
MOCK
cat > "$TMP/bin/bluetoothctl" <<'MOCK'
#!/usr/bin/env bash
[ "${MOCK_BT:-yes}" != yes ] || printf 'Controller AA:BB:CC:DD:EE:FF Test\n'
MOCK
for cmd in nm-connection-editor blueman-manager ddcutil pgrep; do
    printf '#!/usr/bin/env bash\nexit 1\n' > "$TMP/bin/$cmd"
done
chmod +x "$TMP/bin/"*
DOCTOR="$REPO/config/hypr/scripts/doctor.sh"
"$DOCTOR" --json | jq -e '[.[] | select(.id == "wifi" or .id == "bluetooth") | .available] == [true,true]' >/dev/null
MOCK_SERVICE=false "$DOCTOR" --json | jq -e '[.[] | select(.id == "wifi" or .id == "bluetooth") | (.available == false and .degraded)] == [true,true]' >/dev/null
MOCK_WIFI=ethernet MOCK_BT=no "$DOCTOR" --json | jq -e '[.[] | select(.id == "wifi" or .id == "bluetooth") | (.available == false and .degraded == false)] == [true,true]' >/dev/null
printf 'OK: connectivity doctor distinguishes ready, stopped service and missing hardware\n'
