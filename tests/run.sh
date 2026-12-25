#!/usr/bin/env -S -i bash
# Runs the real files in a throwaway home, with stand-ins for what neither CI nor a development box has.
# The empty environment (env -i) keeps your own settings and install paths out of it.
set -eu
cd "$(dirname "$0")/.."
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export HOME=$T/home PATH=$T/bin:$PATH

fail()     { echo "tests: FAILED: $*" >&2; exit 1; }
stand_in() { install -Dm755 /dev/stdin "$T/$1" <<<$'#!/bin/sh\n'"${2:-}"; }

# The container stays for the session, then for a window reopened during it. Each of them closes at one sleep.
export ICAROOT=$T/ica DBUS_SESSION_BUS_ADDRESS=unix:path=$T/bus
for f in bin/dbus-daemon bin/python3 bin/selfservice ica/util/ctxcwalogd; do stand_in "$f"; done
stand_in bin/pgrep "head -1 '$T/open' | grep -qxE \"\$2\""
stand_in bin/sleep "sed -i 1d '$T/open'"
printf '%s\n' wfica selfservice > "$T/open"
sh share/citrix-workspace/entrypoint.sh
[ ! -s "$T/open" ] || fail "the container ended while $(head -1 "$T/open") was open"
