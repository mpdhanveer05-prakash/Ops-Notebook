#!/usr/bin/env bash
# C12-LAB11 check: /readyz returns 200, the API port is bound to 127.0.0.1 only, and it is not reachable on the external IP.
set -uo pipefail
FAILS=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; FAILS=$((FAILS + 1)); }
URL="http://127.0.0.1:18080/readyz"

CODE="$(curl -s -o /dev/null -m 5 -w '%{http_code}' "$URL" 2>/dev/null || true)"
if [ "$CODE" = "200" ]; then pass "GET /readyz on localhost returns 200"; else fail "GET /readyz returned '${CODE:-no answer}' (expected 200)"; fi

BIND="$(docker inspect -f '{{range $p, $b := .NetworkSettings.Ports}}{{range $b}}{{.HostIp}} {{end}}{{end}}' c12l11-api 2>/dev/null || true)"
if [ -n "$BIND" ] && [ -z "$(printf '%s' "$BIND" | tr ' ' '\n' | grep -vE '^(127\.0\.0\.1)?$')" ]; then
  pass "published port is bound to 127.0.0.1 only ($BIND)"
else
  fail "published port is bound to: ${BIND:-nothing} (expected 127.0.0.1 only)"
fi

EXT="$(ip -4 route get 1.1.1.1 2>/dev/null | sed -n 's/.* src \([0-9.]*\).*/\1/p' | head -n1)"
if [ -z "$EXT" ] || [ "$EXT" = "127.0.0.1" ]; then
  echo "SKIP no non-loopback address found; external reachability not tested"
elif curl -s -o /dev/null -m 3 "http://$EXT:18080/healthz"; then
  fail "API answers on the external address $EXT:18080 (it must not)"
else
  pass "API is not reachable on the external address $EXT"
fi
[ "$FAILS" -eq 0 ] && { echo "All checks passed."; exit 0; }
echo "$FAILS check(s) failed."; exit 1
