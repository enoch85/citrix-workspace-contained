#!/bin/bash
# Stand-ins replace Citrix, D-Bus and the keyring, which neither CI nor a development box has.
set -eu
cd "$(dirname "$0")/.."
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export HOME=$T/home ICAROOT=$T/ica DBUS_SESSION_BUS_ADDRESS=unix:path=$T/bus PATH=$T/bin:$PATH

fail()     { echo "tests: FAILED: $*" >&2; exit 1; }
stand_in() { install -Dm755 /dev/stdin "$T/$1" <<<$'#!/bin/sh\n'"${2:-}"; }
exits()    { local code=0; sh share/citrix-workspace/entrypoint.sh || code=$?; [ "$code" = "$1" ] || fail "$2: exit $code, not $1"; }

stand_in bin/dbus-daemon
stand_in bin/python3
stand_in ica/util/ctxcwalogd
stand_in bin/pgrep 'exit 1'
stand_in bin/selfservice 'exit 139'
exits 139 "window crashed"
stand_in bin/python3 'exit 1'
exits 1 "keyring not created, so no window"
