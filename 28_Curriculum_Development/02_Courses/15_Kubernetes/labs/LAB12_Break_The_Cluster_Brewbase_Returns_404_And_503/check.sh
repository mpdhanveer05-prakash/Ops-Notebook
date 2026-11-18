#!/usr/bin/env bash
# C15-LAB12 check: end-to-end requests over HTTPS succeed and the incident note exists. Must FAIL after setup.sh.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=files/lib.sh
source "$HERE/files/lib.sh"
CLUSTER=c15-lab12
CTX="kind-$CLUSTER"
LAB_DIR="${LAB_DIR:-$HOME/c15-lab12}"
PORT="${CHECK_PORT:-18443}"
HOST=brewbase.localtest.me
k() { kubectl --context "$CTX" "$@"; }

if [ "${1:-}" = "--cleaned" ]; then
  if kind get clusters 2>/dev/null | grep -qx "$CLUSTER"; then fail "cluster $CLUSTER still exists"; else pass "cluster $CLUSTER is gone"; fi
  finish
fi
kind get clusters 2>/dev/null | grep -qx "$CLUSTER" || { echo "FAIL no kind cluster $CLUSTER (run setup.sh)"; exit 1; }

SVC="$(k -n envoy-gateway-system get svc -l gateway.envoyproxy.io/owner-gateway-name=brewbase-gw -o jsonpath='{.items[0].metadata.name}' 2>/dev/null)"
if [ -z "$SVC" ]; then echo "FAIL no Envoy proxy Service for brewbase-gw"; exit 1; fi
TMPCA="$(mktemp)"
k -n envoy-gateway-system port-forward "svc/$SVC" "$PORT:443" >/dev/null 2>&1 &
PF=$!
trap 'kill $PF 2>/dev/null || true; rm -f "$TMPCA"' EXIT
k -n infra get secret brewbase-tls -o jsonpath='{.data.ca\.crt}' 2>/dev/null | base64 -d >"$TMPCA"
sleep 4
C() { curl -s -m 6 --cacert "$TMPCA" --resolve "$HOST:$PORT:127.0.0.1" "$@"; }
CODE() { C -o /dev/null -w '%{http_code}' "$@"; }

R="$(C "https://$HOST:$PORT/")"
[ "$R" = "web" ] && pass "GET / returns web" || fail "GET / did not return web (status $(CODE "https://$HOST:$PORT/"))"
R="$(C "https://$HOST:$PORT/api/inventory")"
[ "$R" = "reserved" ] && pass "GET /api/inventory returns reserved" || fail "GET /api/inventory did not return reserved (status $(CODE "https://$HOST:$PORT/api/inventory"))"
R="$(C -X POST -d '{"item":"latte"}' "https://$HOST:$PORT/api/orders")"
[ "$R" = "reserved" ] && pass "POST /api/orders succeeds end to end (orders-api reached inventory)" || fail "POST /api/orders failed (status $(CODE -X POST "https://$HOST:$PORT/api/orders"))"

F="$LAB_DIR/incident.md"
if [ -f "$F" ]; then
  MISSING=""
  for h in "## Symptom" "## Timeline" "## Causes" "## Fix" "## Prevention"; do grep -q "^$h" "$F" || MISSING="$MISSING '$h'"; done
  WORDS="$(wc -w <"$F" | tr -d ' ')"
  for w in selector targetPort ReferenceGrant; do grep -qi "$w" "$F" || MISSING="$MISSING $w"; done
  grep -qiE "sectionName|listener" "$F" || MISSING="$MISSING listener"
  grep -qiE "coredns|corefile" "$F" || MISSING="$MISSING coredns"
  if [ -z "$MISSING" ] && [ "$WORDS" -ge 150 ]; then pass "incident.md has the five sections, $WORDS words and names all five causes"; else fail "incident.md incomplete (missing:${MISSING:- none}; $WORDS words, need 150)"; fi
else fail "no $F"; fi
finish
