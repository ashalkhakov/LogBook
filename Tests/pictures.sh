#!/bin/sh
# The README's pictures: a server of its own filled with the sample logbook
# (Tests/sample-logbook.py), and the app's suite of them (LBPictureTests,
# Tests/LBAppTests.m) run against it, writing the main window's tabs into a
# folder: on macOS <name>.png (screencapture, the window alone) beside
# <name>.tiff; on GNUstep <name>.tiff.
#
#   Tests/pictures.sh build/logbook-server out build/LogbookAppTests.xctest [app settings]
#   xvfb-run -a Tests/pictures.sh obj/logbook-server out LogbookAppTests.bundle     (GNUstep)
#
# The app settings (-Key Value ...) are the app's for the run (LB_APP_DEFAULTS,
# set before the app starts). A light Mac's look on any Mac:
# -NSRequiresAquaSystemAppearance YES. On GNUstep the app looks as the
# AppImage's launcher has it (gnustep-release-actions' appimage/AppRun: the
# Eau theme, the Liberation fonts), unless the settings say a theme: the
# stack's default theme is not what users see. The fonts must be installed
# (fonts-liberation, fontconfig).
set -e
server=$1; out=$2; tests=$3
shift 3
if [ "$(uname)" != Darwin ]; then
  case " $* " in
    *" -GSTheme "*) ;;
    *) set -- -GSTheme Eau -NSFont LiberationSans -NSBoldFont LiberationSans-Bold -NSUserFont LiberationSans \
         -NSUserFixedPitchFont LiberationMono "$@" ;;
  esac
  xctest=xctest
else
  xctest="xcrun xctest"
fi
here=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$out"; out=$(cd "$out" && pwd)
port=$(python3 -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1])')
log=$(mktemp)
"$server" -StoreURL Temporary -Port "$port" -Localhost YES >"$log" 2>&1 &
pid=$!
trap 'kill $pid 2>/dev/null; rm -f "$log"' EXIT
up=no
for i in $(seq 1 600); do
  curl -sf "http://127.0.0.1:$port/odata/" >/dev/null 2>&1 && { up=yes; break; }
  sleep 0.1
done
[ $up = yes ] || { echo "pictures: the server did not answer in 60 s"; cat "$log"; exit 1; }
python3 "$here/sample-logbook.py" "http://127.0.0.1:$port/odata/" alex@example.org
LB_SERVICE_ROOT="http://127.0.0.1:$port/odata/" LB_SNAPSHOTS="$out" LB_APP_DEFAULTS="$*" $xctest -XCTest LBPictureTests "$tests"
ls "$out"
