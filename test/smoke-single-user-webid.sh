#!/usr/bin/env bash
set -euo pipefail
PORT=3999
ROOT=$(mktemp -d)
EXT_WEBID="https://toph.so/profile#me"
node bin/jss.js start --port "$PORT" --host 127.0.0.1 --root "$ROOT" \
  --single-user --single-user-webid "$EXT_WEBID" --idp --idp-issuer "http://127.0.0.1:$PORT" &
SRV=$!
trap 'kill $SRV 2>/dev/null || true; rm -rf "$ROOT"' EXIT
sleep 3
# 1) root .acl owner is the EXTERNAL webid. Read from disk, not HTTP:
# GET .acl always requires acl:Control (auth/middleware.js
# authorizeAclAccess), so an anonymous curl 401s regardless of owner —
# confirmed unrelated to this feature by testing unmodified legacy mode.
acl=$(cat "$ROOT/.acl")
echo "$acl" | grep -qF "$EXT_WEBID" || { echo "FAIL: .acl owner not external"; exit 1; }
echo "$acl" | grep -qF "pod.toph.so/toph" && { echo "FAIL: stale /toph in acl"; exit 1; }
# 2) NO pod-hosted profile card
code=$(curl -s -o /dev/null -w '%{http_code}' "http://127.0.0.1:$PORT/profile/card.jsonld")
[ "$code" = "404" ] || { echo "FAIL: profile card exists ($code), expected 404"; exit 1; }
# 3) on-disk: no card file, .acl present (provisioned sentinel path)
[ ! -f "$ROOT/profile/card.jsonld" ] || { echo "FAIL: card written to disk"; exit 1; }
[ -f "$ROOT/.acl" ] || { echo "FAIL: root .acl missing"; exit 1; }
echo "PASS"
