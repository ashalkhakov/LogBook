#!/bin/sh
# The app as installed (its frameworks inside it), opened against a server
# of its own: a temporary store, on a free port on loopback; the app run so
# that it keeps nothing (Logbook --connect, AppKit/LBRun.h), as a user of
# the check's. It passes once the server has the user, as the app's first
# sync makes them; the app is quit after.
#
#   Tests/installed-check.sh build/logbook-server <dir>/Logbook.app/Contents/MacOS/Logbook
set -e
server=$1
app=$2
user=installed-check@example.org
port=$(python3 -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1])')
root="http://127.0.0.1:$port/odata/"
log=$(mktemp)
out=$(mktemp)
"$server" -StoreURL Temporary -Port "$port" -Localhost YES >"$log" 2>&1 &
pid=$!
trap 'kill $pid ${app_pid:-} 2>/dev/null || true; rm -f "$log" "$out"' EXIT
up=no
for i in $(seq 1 600); do
  curl -sf "$root" >/dev/null 2>&1 && { up=yes; break; }
  sleep 0.1
done
[ $up = yes ] || { echo "installed-check: the server did not answer in 60 s; its log:"; cat "$log"; exit 1; }
"$app" --connect "$root" -LBUser "$user" -NSQuitAlwaysKeepsWindows NO >"$out" 2>&1 &
app_pid=$!
# Up to two minutes: a signed app's first launch is checked by the system.
synced=no
for i in $(seq 1 1200); do
  kill -0 $app_pid 2>/dev/null || break
  curl -sf "${root}Users('$user')" >/dev/null 2>&1 && { synced=yes; break; }
  sleep 0.1
done
if [ $synced = yes ]; then
  echo "ok   the installed app opened, connected and synced: the server has its user"
  kill $app_pid 2>/dev/null || true
  wait $app_pid 2>/dev/null || true
  exit 0
fi
if kill -0 $app_pid 2>/dev/null; then
  echo "FAIL the installed app did not sync in two minutes"
  kill $app_pid 2>/dev/null || true
else
  echo "FAIL the installed app quit"
fi
echo "its output:"; cat "$out"
echo "the server's log:"; cat "$log"
exit 1
