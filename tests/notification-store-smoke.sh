#!/usr/bin/env bash
# Stored notification history: ids, read marks and deletion, in an isolated HOME.
set -euo pipefail
REPO="$(cd "$(dirname "$0")/.." && pwd)"
TMP=$(mktemp -d "${TMPDIR:-/tmp}/hyprveil-notifications.XXXXXX")
trap 'rm -rf "$TMP"' EXIT
export HOME="$TMP" XDG_STATE_HOME="$TMP/state"
store() { bash "$REPO/config/hypr/scripts/notification-store.sh" "$@"; }
fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }
is() { store list | jq -e "$1" >/dev/null || fail "$2: $(store list)"; }

store append Chat Um '' normal 100-1
store append Chat Dois '' normal 100-2
store append Email Três '' normal '../x"; rm'
is 'length == 3 and all(.[]; .read == false)' "new entries are not unread"
is '.[0].sid == "100-1" and (.[2].sid | test("^[0-9]+-[0-9]+$"))' "ids were not kept or a malformed one was"
store read 100-1
is '[.[].read] == [true, false, false]' "one read mark changed others"
store remove 100-2
is '[.[].summary] == ["Um", "Três"]' "removing one entry"
store read all
is 'all(.[]; .read)' "marking everything read"
store clear
is 'length == 0' "clearing"
printf 'OK: stored notifications keep their ids and read marks, one by one or all at once\n'
