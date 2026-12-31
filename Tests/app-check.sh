#!/bin/sh
# The desktop app's suites (Tests/LBAppTests.m), each test against a server
# of its own: the server named here (LB_SERVER, an absolute path), which
# each test starts on a temporary store; the test command given run with it.
#
#   Tests/app-check.sh build/logbook-server xcrun xctest -XCTest LBLogbookAppTests,LBStockAppTests build/LogbookAppTests.xctest
#   xvfb-run -a Tests/app-check.sh obj/logbook-server xctest -XCTest LBLogbookAppTests,LBStockAppTests LogbookAppTests.bundle   (GNUstep)
#
# On a Mac they run unseen, never taking the focus; LB_SHOW_WINDOWS=1 shows
# their windows.
# LB_SERVER_ARGS: more of the server's settings (Tests/signed-in-check.sh's
# sign-in: -JWTIssuer, -JWTAudience, -AllowAnonymous NO).
set -e
server=$1
shift
case $server in
  /*) ;;
  *) server="$(pwd)/$server" ;;
esac
[ -x "$server" ] || { echo "app-check: no server at $server"; exit 1; }
# Windows (MSYS2): the test starts it by NSTask, which takes Windows' path,
# the .exe named.
if command -v cygpath >/dev/null 2>&1; then
  [ -f "$server.exe" ] && server="$server.exe"
  server=$(cygpath -w "$server")
fi
LB_SERVER=$server
export LB_SERVER
# A print server that prints nothing, which the tests' servers may use:
# LB_PRINTERS, its queue's address.
here=$(cd "$(dirname "$0")" && pwd)
queue=$(mktemp -d)
python3 "$here/print_queue.py" "$queue/address" &
printing=$!
trap 'kill $printing 2>/dev/null; rm -rf "$queue"' EXIT
for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30; do [ -s "$queue/address" ] && break; sleep 0.2; done
LB_PRINTERS=$(cat "$queue/address")
export LB_PRINTERS
"$@"
