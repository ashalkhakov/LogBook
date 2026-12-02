#!/bin/bash
# The README's iOS pictures: a server of its own on this Mac filled with the
# sample logbook (Tests/sample-logbook.py), and the iOS app's suite of them
# (LBiOSPictureTests, Tests/LBiOSTests.m) run against it in a simulator, its
# screen taken as each tab shows (the server pool's /pictures) into
# <out>/ios-<name>.png.
#
#   Tests/ios-pictures.sh build/logbook-server build/ios/iphonesimulator/Logbook.app \
#     build/ios/iphonesimulator/LogbookiOSTests.xctest out [device name]
set -u
server=$1; app=$2; tests=$3; out=$4; device=${5:-}
here=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$out"; out=$(cd "$out" && pwd)
port=$(python3 -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1])')
root="http://127.0.0.1:$port/odata/"
[ -n "$device" ] || device=$(xcrun simctl list devices available | grep -E '^\s+iPhone' | head -1 | sed -E 's/^ +//; s/ \(.*//')
udid=$(xcrun simctl list devices available | grep -F "    $device (" | head -1 | sed -E 's/.*\(([0-9A-F-]{36})\).*/\1/')
[ -n "$udid" ] || { echo "no simulator named $device"; exit 1; }
xcrun simctl boot "$udid" 2>/dev/null
# The status bar as Apple's own pictures have it.
xcrun simctl status_bar "$udid" override --time 9:41 --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3 2>/dev/null
log=$(mktemp)
"$server" -StoreURL Temporary -Port "$port" -Localhost YES -AccessLog NO > "$log" 2>&1 &
pid=$!
stop() { kill $pid 2>/dev/null; wait $pid 2>/dev/null; rm -f "$log"; xcrun simctl status_bar "$udid" clear 2>/dev/null; }
trap stop EXIT
# Up to a minute: a CI runner can be slow to start it.
up=no
for i in $(seq 1 300); do
  curl -sf "$root" >/dev/null 2>&1 && { up=yes; break; }
  sleep 0.2
done
[ $up = yes ] || { echo "ios-pictures: the server did not answer in 60 s; its log:"; cat "$log"; exit 1; }
python3 "$here/sample-logbook.py" "$root" alex@example.org || exit 1
LB_SERVICE_ROOT=$root LB_PICTURES=$out "$here/ios-check.sh" "$server" "$app" "$tests" "$device" LBiOSPictureTests
status=$?
ls "$out"
exit $status
