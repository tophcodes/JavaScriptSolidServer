#!/usr/bin/env bash
# Fix #1 coverage: a NAMED single-user pod (--single-user-name) with an
# external --single-user-webid must NOT write a pod-local profile card,
# and its container .acl owner must be the external IRI.
set -euo pipefail
PORT=3993
ROOT=$(mktemp -d)
NAME=foo
EXT_WEBID="https://toph.so/profile#me"
node bin/jss.js start --port "$PORT" --host 127.0.0.1 --root "$ROOT" \
  --single-user --single-user-name "$NAME" --single-user-webid "$EXT_WEBID" \
  --idp --idp-issuer "http://127.0.0.1:$PORT" &
SRV=$!
trap 'kill $SRV 2>/dev/null || true; rm -rf "$ROOT"' EXIT
sleep 5
# 1) named-pod .acl owner is the EXTERNAL webid (disk read — GET .acl needs Control)
acl=$(cat "$ROOT/$NAME/.acl")
echo "$acl" | grep -qF "$EXT_WEBID" || { echo "FAIL: $NAME/.acl owner not external"; exit 1; }
# 2) NO pod-hosted profile card on disk
[ ! -f "$ROOT/$NAME/profile/card.jsonld" ] || { echo "FAIL: card written to disk for named pod"; exit 1; }
# 3) NO pod-hosted profile card over HTTP
code=$(curl -s -o /dev/null -w '%{http_code}' "http://127.0.0.1:$PORT/$NAME/profile/card.jsonld")
[ "$code" = "404" ] || { echo "FAIL: named-pod profile card exists ($code), expected 404"; exit 1; }
echo "PASS"
