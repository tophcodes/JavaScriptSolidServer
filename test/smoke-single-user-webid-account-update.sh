#!/usr/bin/env bash
# Fix #2 coverage: rebooting a single-user pod with a different owner
# WebID must update the pre-existing IdP account record's `webId` (else
# the token `webid` claim goes stale). Boot pod-local first, then reboot
# the SAME data root with an external --single-user-webid.
set -euo pipefail
PORT=3992
ROOT=$(mktemp -d)
EXT_WEBID="https://toph.so/profile#me"
PW="smoke-pw-123"
trap 'rm -rf "$ROOT"' EXIT

# username for a root single-user pod is "me" (see seedSingleUserIdpAccount)
acct_dir="$ROOT/.idp/accounts"

# Boot 1: pod-local. Account "me" seeded with a pod-local webId.
node bin/jss.js start --port "$PORT" --host 127.0.0.1 --root "$ROOT" \
  --single-user --single-user-password "$PW" \
  --idp --idp-issuer "http://127.0.0.1:$PORT" &
SRV=$!
sleep 5
kill $SRV 2>/dev/null || true
wait $SRV 2>/dev/null || true

# Find the account id for username "me" via the username index.
id=$(node -e "const i=require('$acct_dir/_username_index.json'); process.stdout.write(i.me||'')")
[ -n "$id" ] || { echo "FAIL: no account seeded on pod-local boot"; exit 1; }
webid1=$(node -e "const a=require('$acct_dir/$id.json'); process.stdout.write(a.webId||'')")
echo "after boot 1 webId: $webid1"
echo "$webid1" | grep -qF "$EXT_WEBID" && { echo "FAIL: pod-local boot already external"; exit 1; }
[ -n "$webid1" ] || { echo "FAIL: pod-local account has no webId"; exit 1; }

# Boot 2: SAME data root, now with external webid.
node bin/jss.js start --port "$PORT" --host 127.0.0.1 --root "$ROOT" \
  --single-user --single-user-webid "$EXT_WEBID" --single-user-password "$PW" \
  --idp --idp-issuer "http://127.0.0.1:$PORT" &
SRV=$!
sleep 5
kill $SRV 2>/dev/null || true
wait $SRV 2>/dev/null || true

webid2=$(node -e "const a=require('$acct_dir/$id.json'); process.stdout.write(a.webId||'')")
echo "after boot 2 webId: $webid2"
[ "$webid2" = "$EXT_WEBID" ] || { echo "FAIL: account webId not updated (got '$webid2', want '$EXT_WEBID')"; exit 1; }

# webId index must also point at the account under the new IRI.
idx_id=$(node -e "const i=require('$acct_dir/_webid_index.json'); process.stdout.write(i['$EXT_WEBID']||'')")
[ "$idx_id" = "$id" ] || { echo "FAIL: webId index not repointed (got '$idx_id', want '$id')"; exit 1; }

echo "PASS"
