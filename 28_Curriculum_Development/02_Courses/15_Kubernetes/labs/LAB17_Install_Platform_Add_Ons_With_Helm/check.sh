#!/usr/bin/env bash
# C15-LAB17 check: Helm 4, two releases, upgrade and rollback history, metrics served, predictions correct.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=files/lib.sh
source "$HERE/files/lib.sh"
CLUSTER=c15-lab17
CTX="kind-$CLUSTER"
LAB_DIR="${LAB_DIR:-$HOME/c15-lab17}"
MS_VERSION="${MS_VERSION:-3.14.0}"
k() { kubectl --context "$CTX" "$@"; }
h() { helm --kube-context "$CTX" "$@"; }

if [ "${1:-}" = "--cleaned" ]; then
  if kind get clusters 2>/dev/null | grep -qx "$CLUSTER"; then fail "cluster $CLUSTER still exists"; else pass "cluster $CLUSTER is gone"; fi
  finish
fi
kind get clusters 2>/dev/null | grep -qx "$CLUSTER" || { echo "FAIL no kind cluster $CLUSTER (run setup.sh)"; exit 1; }

V="$(helm version --short 2>/dev/null)"
case "$V" in v4.*) pass "Helm 4 in use ($V)" ;; *) fail "Helm 4 expected, got '$V'" ;; esac

st() { h status "$1" -n "$2" -o json 2>/dev/null | grep -o '"status": *"[a-z-]*"' | head -n1 | sed 's/.*: *"//; s/"//'; }
[ "$(st metrics-server kube-system)" = "deployed" ] && pass "release metrics-server is deployed" || fail "release metrics-server is not deployed"
[ "$(st eg envoy-gateway-system)" = "deployed" ] && pass "release eg (OCI chart) is deployed" || fail "release eg is not deployed"

HIST="$(h history metrics-server -n kube-system 2>/dev/null)"
N="$(echo "$HIST" | tail -n +2 | wc -l | tr -d ' ')"
if [ "${N:-0}" -ge 3 ] && echo "$HIST" | tail -n1 | grep -qi "rollback"; then pass "metrics-server has $N revisions and the last is a rollback"; else fail "expected >=3 revisions ending in a rollback (found $N)"; fi

SEC="$(k -n kube-system get secret -l owner=helm,name=metrics-server -o name 2>/dev/null | wc -l | tr -d ' ')"
[ "${SEC:-0}" -ge 3 ] && pass "release Secrets exist ($SEC revisions stored)" || fail "expected release Secrets for each revision, found ${SEC:-0}"

if k top nodes >/dev/null 2>&1; then pass "kubectl top nodes works (metrics-server serves metrics)"; else fail "kubectl top nodes fails (metrics-server not serving yet?)"; fi

P="$LAB_DIR/predictions.txt"
if [ -f "$P" ]; then
  ok=1
  helm repo add metrics-server https://kubernetes-sigs.github.io/metrics-server/ >/dev/null 2>&1; helm repo update >/dev/null 2>&1
  i=0
  for args in "-f $LAB_DIR/a.yaml -f $LAB_DIR/b.yaml" "-f $LAB_DIR/b.yaml -f $LAB_DIR/a.yaml" "-f $LAB_DIR/a.yaml --set replicas=4"; do
    i=$((i + 1))
    # shellcheck disable=SC2086
    real="$(helm template ms metrics-server/metrics-server --version "$MS_VERSION" $args 2>/dev/null | awk '/kind: Deployment/{d=1} d && /replicas:/{print $2; exit}')"
    pred="$(grep "^$i=" "$P" | cut -d= -f2 | tr -d '[:space:]')"
    if [ -n "$real" ] && [ "$pred" = "$real" ]; then pass "prediction $i correct (replicas $real)"; else fail "prediction $i is '$pred', the effective value is '$real'"; ok=0; fi
  done
else fail "no $P"; fi

[ -f "$LAB_DIR/addons.md" ] && pass "addons.md exists" || fail "no $LAB_DIR/addons.md"
finish
