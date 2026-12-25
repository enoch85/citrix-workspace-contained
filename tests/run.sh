#!/usr/bin/env -S -i bash
# Runs the real files in a throwaway home, with stand-ins for what neither CI nor a development box has.
# The empty environment (env -i) keeps your own settings and install paths out of it.
set -eu
cd "$(dirname "$0")/.."
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export HOME=$T/home PATH=$T/bin:$PATH

fail()     { echo "tests: FAILED: $*" >&2; exit 1; }
stand_in() { install -Dm755 /dev/stdin "$T/$1" <<<$'#!/bin/sh\n'"${2:-}"; }

# Updates: a package from a stand-in download page, on a machine without an image yet.
export XDG_RUNTIME_DIR=$T/run ACCEPT_CITRIX_EULA=yes
stand_in bin/podman "case \$2 in exists|inspect) exit 1; esac"
stand_in bin/curl "if [ \"\$4\" = -o ]; then echo package > \"\$5\"; else cat '$T/page'; fi"
publish() { echo "\"//downloads.citrix.com/1/icaclient_1.2.3.4_amd64.deb\" $1" > "$T/page"; }   # with this SHA-256
sum=$(echo package | sha256sum)

# A second update, here one at each curl and Podman call of the first, says so and leaves the first one alone.
for f in curl podman; do
  stand_in busy/$f "[ -n \"\$SECOND\" ] || SECOND=1 bin/citrix-workspace update 2>> '$T/second'; exec '$T/bin/$f' \"\$@\""
done
publish "$sum"
PATH=$T/busy:$PATH bin/citrix-workspace update 2>/dev/null || fail "a second update broke the first one"
[ "$(sort -u "$T/second")" = "citrix-workspace: an update is already running" ] || fail "a second update ran beside the first one"
