#!/bin/bash
# The iOS app's suites (Tests/LBiOSTests.m) in a simulator, hosted in the app
# (a copy of it, the bundle in its PlugIns, opened --keep-nothing), run by
# xcodebuild test-without-building; each test against a server of its own,
# from Tests/server-pool.py on this Mac (the simulator shares its network).
#
#   Tests/ios-check.sh <logbook-server> <Logbook.app for the simulator> <LogbookiOSTests.xctest> [device name] [suite]
#
# The suite: LBiOSAppTests unless named (LBiOSPictureTests: Tests/ios-pictures.sh).
# LB_ITERATIONS, where set: each test run so many times, to find one that
# fails now and then.
# LB_SERVICE_ROOT, where set, is handed to the tests (the pictures' server).
set -u
server=$1; app=$2; tests=$3; device=${4:-}; suite=${5:-LBiOSAppTests}
here=$(cd "$(dirname "$0")" && pwd)
[ -n "$device" ] || device=$(xcrun simctl list devices available | grep -E '^\s+iPhone' | head -1 | sed -E 's/^ +//; s/ \(.*//')
udid=$(xcrun simctl list devices available | grep -F "    $device (" | head -1 | sed -E 's/.*\(([0-9A-F-]{36})\).*/\1/')
[ -n "$udid" ] || { echo "no simulator named $device"; exit 1; }
echo "simulator: $device ($udid)"
# Booted, and up: simctl's bootstatus -b can wait for ever, so this polls.
xcrun simctl boot "$udid" 2>/dev/null
for i in $(seq 1 120); do
  xcrun simctl list devices | grep -F "($udid) (Booted)" >/dev/null && xcrun simctl spawn "$udid" launchctl print system >/dev/null 2>&1 && break
  sleep 1
done
work=$(mktemp -d)
ports="$work/pool-port"
LB_SIMULATOR=$udid python3 "$here/server-pool.py" "$server" "$ports" &
pool=$!
stop() { kill $pool 2>/dev/null; wait $pool 2>/dev/null; rm -rf "$work"; }
trap stop EXIT
for i in $(seq 1 100); do [ -s "$ports" ] && break; sleep 0.1; done
[ -s "$ports" ] || { echo "ios-check: the server pool did not start"; exit 1; }
# The host: the app, its tests in its PlugIns, signed again (ad hoc, as the
# simulator asks).
cp -R "$app" "$work/Logbook.app"
mkdir -p "$work/Logbook.app/PlugIns"
cp -R "$tests" "$work/Logbook.app/PlugIns/"
codesign --force --sign - "$work/Logbook.app/PlugIns/$(basename "$tests")"
codesign --force --sign - "$work/Logbook.app"
id=$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$work/Logbook.app/Info.plist")
name=$(basename "$tests" .xctest)
python3 - "$work/run.xctestrun" "$name" "$id" "http://127.0.0.1:$(cat "$ports")/" "${LB_SERVICE_ROOT:-}" <<'EOF'
import plistlib, sys
path, name, host_id, pool, service = sys.argv[1:6]
environment = {"LB_SERVER_POOL": pool}
if service:
    environment["LB_SERVICE_ROOT"] = service
run = {
    name: {
        "TestBundlePath": "__TESTHOST__/PlugIns/%s.xctest" % name,
        "TestHostPath": "__TESTROOT__/Logbook.app",
        "TestHostBundleIdentifier": host_id,
        "IsAppHostedTestBundle": True,
        "CommandLineArguments": ["--keep-nothing"],
        "EnvironmentVariables": environment,
        "TestingEnvironmentVariables": {
            "DYLD_INSERT_LIBRARIES": "__PLATFORMS__/iPhoneSimulator.platform/Developer/usr/lib/libXCTestBundleInject.dylib",
            "XCInjectBundleInto": "unused",
        },
    },
    "__xctestrun_metadata__": {"FormatVersion": 1},
}
with open(path, "wb") as f:
    plistlib.dump(run, f)
EOF
xcodebuild test-without-building -xctestrun "$work/run.xctestrun" -destination "id=$udid" -only-testing:"$name/$suite" \
  ${LB_ITERATIONS:+-test-iterations "$LB_ITERATIONS"} -resultBundlePath "$work/result.xcresult" 2>&1 | grep -E "Test Case|error:|failed|passed|\*\* TEST" ; status=${PIPESTATUS[0]}
exit $status
