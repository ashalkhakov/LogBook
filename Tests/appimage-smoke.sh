#!/bin/bash
# The AppImage on a clean Ubuntu (no GNUstep, no fonts), as
# gnustep-release-actions' appimage-test runs it (.github/release/appimage.conf,
# SMOKE_SCRIPT), from the repository's root: the image's own server started,
# and the image's app opened against it, keeping nothing (--connect,
# AppKit/LBRun.h), as a user of the check's. It passes once the server has
# the user, as the app's first sync makes them: the app started, its
# windows' nibs, its store and its frameworks all from the image. (What the
# app does once open is its suites', make check's: Tests/LBAppTests.m.)
#   Tests/appimage-smoke.sh <Logbook AppImage>
set -euo pipefail
image=$1
user=appimage-smoke@example.org
root=http://127.0.0.1:18090/odata/
"$image" --server -StoreURL Temporary -Port 18090 -Localhost YES > /tmp/server.log 2>&1 &
server=$!
for i in $(seq 1 60); do python3 -c "import urllib.request; urllib.request.urlopen('$root')" 2>/dev/null && break; sleep 1; done
out=$(mktemp)
xvfb-run -a "$image" --connect "$root" -LBUser "$user" -NSQuitAlwaysKeepsWindows NO >"$out" 2>&1 &
app=$!
trap 'kill $app $server 2>/dev/null || true' EXIT
# Up to three minutes: the image unpacks itself first on a CI runner.
status=1
for i in $(seq 1 180); do
  kill -0 $app 2>/dev/null || break
  if python3 -c "import urllib.request; urllib.request.urlopen(\"${root}Users('$user')\")" 2>/dev/null; then status=0; break; fi
  sleep 1
done
if [ $status -eq 0 ]; then
  echo "ok   the AppImage's app opened, connected and synced: the server has its user"
else
  if kill -0 $app 2>/dev/null; then echo "FAIL the AppImage's app did not sync in three minutes"; else echo "FAIL the AppImage's app quit"; fi
  echo "its output:"; cat "$out"
  echo "the server's log:"; cat /tmp/server.log
fi
exit $status
