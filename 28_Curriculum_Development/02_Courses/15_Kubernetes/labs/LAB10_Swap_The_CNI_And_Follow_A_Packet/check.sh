#!/usr/bin/env bash
# C15-LAB10 check: the pod network works, runs on Cilium with a VXLAN overlay, enforces policy, and packet-path.md is complete.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=files/lib.sh
source "$HERE/files/lib.sh"
CLUSTER=c15-lab10
CTX="kind-$CLUSTER"
LAB_DIR="${LAB_DIR:-$HOME/c15-lab10}"
k() { kubectl --context "$CTX" "$@"; }

if [ "${1:-}" = "--cleaned" ]; then
  if kind get clusters 2>/dev/null | grep -qx "$CLUSTER"; then fail "cluster $CLUSTER still exists"; else pass "cluster $CLUSTER is gone"; fi
  finish
fi

kind get clusters 2>/dev/null | grep -qx "$CLUSTER" || { echo "FAIL no kind cluster $CLUSTER (run setup.sh)"; exit 1; }

READY="$(k get nodes --no-headers 2>/dev/null | awk '$2 == "Ready"' | wc -l | tr -d ' ')"
if [ "$READY" = "3" ]; then pass "all 3 nodes are Ready"; else fail "only $READY of 3 nodes are Ready (is a CNI installed?)"; fi

DESIRED="$(k -n kube-system get ds cilium -o jsonpath='{.status.desiredNumberScheduled}' 2>/dev/null || true)"
RDY="$(k -n kube-system get ds cilium -o jsonpath='{.status.numberReady}' 2>/dev/null || true)"
if [ -n "$DESIRED" ] && [ "$DESIRED" = "$RDY" ] && [ "$DESIRED" -ge 3 ]; then pass "Cilium DaemonSet ready on $RDY nodes"; else fail "Cilium DaemonSet not ready (desired=${DESIRED:-none}, ready=${RDY:-none})"; fi

if k -n kube-system get ds kindnet >/dev/null 2>&1; then fail "kindnet is still running"; else pass "default CNI (kindnet) is not installed"; fi

if docker exec c15-lab10-worker ip -d link show cilium_vxlan 2>/dev/null | grep -q vxlan; then pass "cilium_vxlan tunnel device exists on the worker"; else fail "no cilium_vxlan device on the worker"; fi

NA="$(k get pod client -o jsonpath='{.spec.nodeName}' 2>/dev/null || true)"
NB="$(k get pod server -o jsonpath='{.spec.nodeName}' 2>/dev/null || true)"
SERVER_IP="$(k get pod server -o jsonpath='{.status.podIP}' 2>/dev/null || true)"
CLIENT_IP="$(k get pod client -o jsonpath='{.status.podIP}' 2>/dev/null || true)"
if [ -n "$NA" ] && [ -n "$NB" ] && [ "$NA" != "$NB" ]; then pass "client ($NA) and server ($NB) are on different nodes"; else fail "client and server must run on different nodes (got '$NA' and '$NB')"; fi

if [ -n "$SERVER_IP" ] && [ "$(k exec client -- curl -s -m 5 "http://$SERVER_IP:8080" 2>/dev/null)" = "hello-from-server" ]; then
  pass "cross-node request client -> server succeeds"
else fail "cross-node request failed"; fi

if [ -n "$SERVER_IP" ]; then
  k apply -f "$HERE/files/deny.yaml" >/dev/null 2>&1; sleep 6
  if k exec client -- curl -s -m 4 "http://$SERVER_IP:8080" >/dev/null 2>&1; then fail "deny policy did not block traffic: the CNI is not enforcing NetworkPolicy"; else pass "deny policy blocks traffic"; fi
  k delete -f "$HERE/files/deny.yaml" >/dev/null 2>&1; sleep 4
  if [ "$(k exec client -- curl -s -m 5 "http://$SERVER_IP:8080" 2>/dev/null)" = "hello-from-server" ]; then pass "traffic restored after deleting the policy"; else fail "traffic not restored after deleting the policy"; fi
fi

NODE_A_IP="$(k get node c15-lab10-worker -o jsonpath='{.status.addresses[?(@.type=="InternalIP")].address}' 2>/dev/null || true)"
NODE_B_IP="$(k get node c15-lab10-worker2 -o jsonpath='{.status.addresses[?(@.type=="InternalIP")].address}' 2>/dev/null || true)"
F="$LAB_DIR/packet-path.md"
if [ -f "$F" ]; then
  MISSING=""
  for want in "$SERVER_IP" "$CLIENT_IP" "$NODE_A_IP" "$NODE_B_IP" cilium_vxlan; do
    [ -n "$want" ] && grep -qF "$want" "$F" || MISSING="$MISSING $want"
  done
  if [ -z "$MISSING" ]; then pass "packet-path.md names both pod IPs, both node IPs and the tunnel device"; else fail "packet-path.md is missing:$MISSING"; fi
else fail "no $F"; fi
finish
