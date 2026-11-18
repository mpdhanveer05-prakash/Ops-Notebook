#!/usr/bin/env bash
# C15-LAB11 check: host/path routing, TLS, header routing, the 90/10 split, route status and the migrated Ingress.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=files/lib.sh
source "$HERE/files/lib.sh"
CLUSTER=c15-lab11
CTX="kind-$CLUSTER"
LAB_DIR="${LAB_DIR:-$HOME/c15-lab11}"
PORT="${CHECK_PORT:-18443}"
HOST=brewbase.localtest.me
k() { kubectl --context "$CTX" "$@"; }

if [ "${1:-}" = "--cleaned" ]; then
  if kind get clusters 2>/dev/null | grep -qx "$CLUSTER"; then fail "cluster $CLUSTER still exists"; else pass "cluster $CLUSTER is gone"; fi
  finish
fi
kind get clusters 2>/dev/null | grep -qx "$CLUSTER" || { echo "FAIL no kind cluster $CLUSTER (run setup.sh)"; exit 1; }

cond() { k -n "$1" get "$2" "$3" -o jsonpath="{.status.$4[0].conditions[?(@.type==\"$5\")].status}" 2>/dev/null; }
[ "$(k -n infra get gateway brewbase-gw -o jsonpath='{.status.conditions[?(@.type=="Programmed")].status}' 2>/dev/null)" = "True" ] && pass "Gateway is Programmed" || fail "Gateway brewbase-gw is not Programmed"
[ "$(cond brewbase httproute brewbase parents Accepted)" = "True" ] && pass "HTTPRoute is Accepted" || fail "HTTPRoute brewbase is not Accepted"
[ "$(cond brewbase httproute brewbase parents ResolvedRefs)" = "True" ] && pass "HTTPRoute refs are resolved (ReferenceGrant works)" || fail "HTTPRoute ResolvedRefs is not True"

SVC="$(k -n envoy-gateway-system get svc -l gateway.envoyproxy.io/owner-gateway-name=brewbase-gw -o jsonpath='{.items[0].metadata.name}' 2>/dev/null)"
if [ -z "$SVC" ]; then fail "no Envoy proxy Service found for brewbase-gw"; finish; fi
k -n envoy-gateway-system port-forward "svc/$SVC" "$PORT:443" >/dev/null 2>&1 &
PF=$!
trap 'kill $PF 2>/dev/null || true; rm -f "$TMPCA"' EXIT
TMPCA="$(mktemp)"
k -n infra get secret brewbase-tls -o jsonpath='{.data.ca\.crt}' 2>/dev/null | base64 -d >"$TMPCA"
sleep 4
C() { curl -s -m 5 --cacert "$TMPCA" --resolve "$HOST:$PORT:127.0.0.1" "$@"; }

[ "$(C "https://$HOST:$PORT/")" = "web" ] && pass "/ routes to web over verified TLS" || fail "/ did not return web"
[ "$(C "https://$HOST:$PORT/api/inventory/items")" = "inventory" ] && pass "/api/inventory routes to inventory" || fail "/api/inventory did not return inventory"
[ "$(C -H 'x-canary: true' "https://$HOST:$PORT/api/orders")" = "orders-v2" ] && pass "x-canary header always reaches orders-v2" || fail "header routing to orders-v2 failed"

OUT="$(for _ in $(seq 1 300); do C "https://$HOST:$PORT/api/orders"; echo; done | sort | uniq -c)"
V1="$(echo "$OUT" | awk '$2=="orders-v1"{print $1}')"; V2="$(echo "$OUT" | awk '$2=="orders-v2"{print $1}')"
V1="${V1:-0}"; V2="${V2:-0}"
if [ "$V1" -gt 0 ] && [ "$V2" -ge 10 ] && [ "$V2" -le 60 ] && [ $((V1 + V2)) -ge 290 ]; then pass "split of 300 requests: v1=$V1 v2=$V2 (about 90/10)"; else fail "split out of range: v1=$V1 v2=$V2 (expect v2 between 10 and 60 of 300)"; fi

if grep -q "kind: HTTPRoute" "$LAB_DIR/converted.yaml" 2>/dev/null; then pass "converted.yaml contains an HTTPRoute from ingress2gateway"; else fail "converted.yaml missing or has no HTTPRoute"; fi
finish
