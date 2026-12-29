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
exec "$@"
