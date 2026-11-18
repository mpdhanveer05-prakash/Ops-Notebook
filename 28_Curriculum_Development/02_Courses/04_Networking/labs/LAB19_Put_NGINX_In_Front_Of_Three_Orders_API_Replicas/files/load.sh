#!/usr/bin/env bash
# C04-LAB19 load script: send N requests to /api/whoami and count which replica answered each one.
#   bash load.sh            30 requests to https://shop.brewbase.test:8443
#   bash load.sh 60         60 requests
# Ubuntu 24.04; needs curl and python3. Run it from the lab folder (it uses certs/ca.crt).
set -euo pipefail
n=${1:-30}
dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
url="https://shop.brewbase.test:8443/api/whoami"
ok=0; failed=0
tally=$(mktemp)
for _ in $(seq "$n"); do
  if body=$(curl -sS --fail --max-time 5 --cacert "$dir/certs/ca.crt" \
              --resolve shop.brewbase.test:8443:127.0.0.1 "$url" 2>/dev/null); then
    ok=$((ok + 1))
    printf '%s\n' "$body" | python3 -c 'import json,sys; print(json.load(sys.stdin)["instance"])' >>"$tally"
  else
    failed=$((failed + 1))
  fi
done
echo "requests: $n  succeeded: $ok  failed: $failed"
sort "$tally" | uniq -c | awk '{printf "  %-10s %s\n", $2, $1}'
rm -f "$tally"
