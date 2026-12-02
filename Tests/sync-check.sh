#!/bin/sh
# The offline store (Tests/LBSyncTests.m) against a server of its own: a
# temporary store, on a free port on loopback, signed in to as the
# devices' users are (JWT access tokens of Tests/issuer.py's, LB_TOKENS),
# so that what they send is kept to the permissions; an expense kind of a
# user's seeded (Tests/seed.py); a receipt's photo to sync
# (Tests/receipt-photo.jpg).
#
# The test command given is run with LB_SERVICE_ROOT the server's root.
#
#   Tests/sync-check.sh build/logbook-server xcrun xctest -XCTest LBSyncTests build/LogbookTests.xctest
set -e
server=$1
shift
here=$(cd "$(dirname "$0")" && pwd)
port=$(python3 -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1])')
log=$(mktemp)
tokens=$(mktemp -u)
python3 "$here/issuer.py" "$tokens" anna@example.org ben@example.org &
issuer=$!
trap 'kill $issuer $pid 2>/dev/null; wait 2>/dev/null; rm -f "$log" "$tokens"' EXIT
# Each waited for up to a minute: a CI runner can be slow to start them.
for i in $(seq 1 600); do
  [ -f "$tokens" ] && break
  sleep 0.1
done
[ -f "$tokens" ] || { echo "sync-check: Tests/issuer.py wrote no tokens in 60 s"; exit 1; }
url=$(python3 -c 'import json, sys; print(json.load(open(sys.argv[1]))["url"])' "$tokens")
"$server" -StoreURL Temporary -Port "$port" -Localhost YES -AccessLog NO -JWTIssuer "$url" -AllowAnonymous NO >"$log" 2>&1 &
pid=$!
root="http://127.0.0.1:$port/odata/"
up=no
for i in $(seq 1 600); do
  curl -s -o /dev/null "$root" 2>/dev/null && { up=yes; break; }
  sleep 0.1
done
[ $up = yes ] || { echo "sync-check: the server did not answer in 60 s; its log:"; cat "$log"; exit 1; }
python3 "$here/seed.py" "$root" "$(python3 -c 'import json, sys; print(json.load(open(sys.argv[1]))["tokens"]["anna@example.org"])' "$tokens")"
export LB_TOKENS="$tokens"
status=0
LB_SERVICE_ROOT="$root" "$@" || status=$?
[ $status -eq 0 ] || { echo "the server's log:"; cat "$log"; }
exit $status
