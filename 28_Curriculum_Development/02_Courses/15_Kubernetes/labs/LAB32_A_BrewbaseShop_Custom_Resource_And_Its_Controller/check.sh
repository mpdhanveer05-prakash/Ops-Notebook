#!/usr/bin/env bash
# C15-LAB32 check: invalid specs are rejected, the controller is running, and a test shop is created, updated and garbage-collected.
# Use --cleaned after cleanup.sh.
set -uo pipefail
LAB_DIR="$(cd "$(dirname "$0")" && pwd)"
WORK="$LAB_DIR/.work"
FAILS=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; FAILS=$((FAILS + 1)); }

if [ "${1:-}" = "--cleaned" ]; then
  kind get clusters 2>/dev/null | grep -qx c15-operator && fail "kind cluster c15-operator still exists" || pass "kind cluster removed"
  [ -d "$WORK" ] && fail ".work still exists" || pass "working directory removed"
  [ "$FAILS" -eq 0 ] && exit 0 || exit 1
fi

K="kubectl --context kind-c15-operator"
$K get crd brewbaseshops.shops.brewbase.example.com >/dev/null 2>&1 && pass "CRD installed" || { fail "CRD missing"; echo "$FAILS check(s) failed."; exit 1; }
for bad in invalid-name invalid-menu invalid-replicas; do
  if $K apply --dry-run=server -f "$LAB_DIR/files/samples/$bad.yaml" >/dev/null 2>&1; then fail "$bad was accepted"; else pass "$bad rejected by the API server"; fi
done
$K apply --dry-run=server -f "$LAB_DIR/files/samples/valid-shop.yaml" >/dev/null 2>&1 && pass "valid shop accepted" || fail "valid shop rejected"

if [ -f "$WORK/controller.pid" ] && kill -0 "$(cat "$WORK/controller.pid")" 2>/dev/null; then pass "controller process is running"; else fail "controller is not running (start it with: cd .work/operator && make run)"; fi

sed 's/name: oak-street/name: check-shop/; s/shopName: oak-street/shopName: check-shop/' "$LAB_DIR/files/samples/valid-shop.yaml" | $K apply -f - >/dev/null 2>&1
end=$((SECONDS + 150))
until [ "$($K get bshop check-shop -o jsonpath='{.status.phase}' 2>/dev/null)" = "Ready" ] || [ "$SECONDS" -ge "$end" ]; do sleep 3; done
[ "$($K get bshop check-shop -o jsonpath='{.status.phase}' 2>/dev/null)" = "Ready" ] && pass "shop reaches phase Ready (status written by the controller)" || fail "shop did not become Ready"
for kind in deploy svc configmap; do
  name=check-shop; [ "$kind" = configmap ] && name=check-shop-menu
  owner="$($K get "$kind" "$name" -o jsonpath='{.metadata.ownerReferences[0].kind}' 2>/dev/null)"
  [ "$owner" = "BrewbaseShop" ] && pass "$kind/$name is owned by the BrewbaseShop" || fail "$kind/$name missing or not owned (owner='${owner:-none}')"
done
$K patch bshop check-shop --type merge -p '{"spec":{"replicas":3}}' >/dev/null 2>&1
end=$((SECONDS + 90))
until [ "$($K get deploy check-shop -o jsonpath='{.spec.replicas}' 2>/dev/null)" = "3" ] || [ "$SECONDS" -ge "$end" ]; do sleep 3; done
[ "$($K get deploy check-shop -o jsonpath='{.spec.replicas}' 2>/dev/null)" = "3" ] && pass "editing the shop updated the Deployment" || fail "Deployment not updated to 3 replicas"
$K delete bshop check-shop >/dev/null 2>&1
end=$((SECONDS + 90))
until ! $K get deploy check-shop >/dev/null 2>&1 || [ "$SECONDS" -ge "$end" ]; do sleep 3; done
$K get deploy check-shop >/dev/null 2>&1 && fail "Deployment survived deleting the shop" || pass "deleting the shop garbage-collected its children"

if [ "$FAILS" -eq 0 ]; then echo "All checks passed."; exit 0; fi
echo "$FAILS check(s) failed."; exit 1
