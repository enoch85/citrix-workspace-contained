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

# Updates: a package from stand-in download pages, on a machine without an image yet.
export XDG_RUNTIME_DIR=$T/run ACCEPT_CITRIX_EULA=yes
stand_in bin/podman "case \$2 in exists|inspect) exit 1; esac"
linux=/downloads/workspace-app/linux
stand_in bin/curl "case \$4 in
  -o) echo package > \"\$5\" ;;
  https://www.citrix.com$linux/) echo '\"$linux/workspace-app-for-linux-1.html\"' ;;
  https://www.citrix.com$linux/workspace-app-for-linux-1.html) cat '$T/page' ;;
  *) exit 22 ;;
esac"
publish() { echo "\"//downloads.citrix.com/1/icaclient_1.2.3.4_amd64.deb\" $1" > "$T/page"; }   # with this SHA-256
sum=$(echo package | sha256sum)

# Only a package whose SHA-256 is on the page gets installed.
installs() { rm -rf "$HOME/.cache"; publish "$1"; bin/citrix-workspace update 2>"$T/log"; }
installs "$sum" || fail "refused a package whose SHA-256 is published"
! CITRIX_PAGE=https://example.test installs "$sum" || fail "ignored the page in CITRIX_PAGE"
! installs 0000 || fail "installed a package whose SHA-256 is not published"
stand_in broken/sha256sum 'exit 1'
! PATH=$T/broken:$PATH installs "$sum" || fail "installed a package without a SHA-256 to compare"
grep -q "cannot compute the SHA-256" "$T/log" || fail "gave the wrong reason for a SHA-256 that cannot be computed"

# A second update, here one at each curl and Podman call of the first, says so and leaves the first one alone.
for f in curl podman; do
  stand_in busy/$f "[ -n \"\$SECOND\" ] || SECOND=1 bin/citrix-workspace update 2>> '$T/second'; exec '$T/bin/$f' \"\$@\""
done
publish "$sum"
PATH=$T/busy:$PATH bin/citrix-workspace update 2>/dev/null || fail "a second update broke the first one"
[ "$(sort -u "$T/second")" = "citrix-workspace: an update is already running" ] || fail "a second update ran beside the first one"

# The entrypoint, with stand-ins for Citrix, D-Bus and the keyring: a failed start or a crash is not a success.
export ICAROOT=$T/ica DBUS_SESSION_BUS_ADDRESS=unix:path=$T/bus
exits() { local code=0; sh share/citrix-workspace/entrypoint.sh || code=$?; [ "$code" = "$1" ] || fail "$2: exit $code, not $1"; }
for f in bin/dbus-daemon bin/python3 ica/util/ctxcwalogd; do stand_in "$f"; done
stand_in bin/pgrep 'exit 1'
stand_in bin/selfservice
exits 0 "window closed"
stand_in bin/selfservice 'exit 139'
exits 139 "window crashed"
stand_in bin/python3 'exit 1'
exits 1 "keyring not created, so no window"

# The container stays for the session, then for a window reopened during it. Each of them closes at one sleep.
for f in bin/python3 bin/selfservice; do stand_in "$f"; done
stand_in bin/pgrep "head -1 '$T/open' | grep -qxE \"\$2\""
stand_in bin/sleep "sed -i 1d '$T/open'"
printf '%s\n' wfica selfservice > "$T/open"
sh share/citrix-workspace/entrypoint.sh
[ ! -s "$T/open" ] || fail "the container ended while $(head -1 "$T/open") was open"
