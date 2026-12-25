#!/usr/bin/env -S -i bash
# Runs the real files in a throwaway home, with stand-ins for what neither CI nor a development box has.
# The empty environment (env -i) keeps your own settings and install paths out of it.
set -eu
cd "$(dirname "$0")/.."
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export HOME=$T/home PATH=$T/bin:$PATH

fail()     { echo "tests: FAILED: $*" >&2; exit 1; }
stand_in() { install -Dm755 /dev/stdin "$T/$1" <<<$'#!/bin/sh\n'"${2:-}"; }

# Uninstalling also deletes what Citrix stored, but not when it only removes a staged copy (DESTDIR).
stand_in home/.local/bin/citrix-workspace "echo \"\$1\" >> '$T/calls'"
make -s install DESTDIR="$T/stage"
make -s uninstall DESTDIR="$T/stage"
[ ! -e "$T/stage$HOME/.local/bin/citrix-workspace" ] || fail "a staged uninstall left the program behind"
[ ! -e "$T/calls" ] || fail "a staged uninstall deleted the installed program's data"
make -s uninstall
grep -qx purge "$T/calls" || fail "uninstall left Citrix's data behind"
