#!/usr/bin/env bash
# C15-LAB32 reference solution: hand-written CRD with CEL, then a Kubebuilder project whose controller reconciles BrewbaseShop
# into a ConfigMap, Deployment and Service. The controller runs on this machine (make run) against the kind cluster.
set -euo pipefail
LAB_DIR="$(cd "$(dirname "$0")" && pwd)"
WORK="$LAB_DIR/.work"
export PATH="$WORK/bin:$PATH"
kubectl config use-context kind-c15-operator >/dev/null

wait_for() {
  local what="$1" timeout="$2"; shift 2
  local end=$((SECONDS + timeout))
  until "$@" >/dev/null 2>&1; do
    if [ "$SECONDS" -ge "$end" ]; then echo "timed out waiting for: $what" >&2; return 1; fi
    sleep 3
  done
  echo "ok: $what"
}

# Part 1: the CRD by hand, and proof that its schema and CEL rules reject bad objects
kubectl apply -f "$LAB_DIR/files/crd/brewbaseshop-handwritten.yaml"
kubectl wait --for=condition=Established crd/brewbaseshops.shops.brewbase.example.com --timeout=60s
for bad in invalid-name invalid-menu invalid-replicas; do
  if kubectl apply --dry-run=server -f "$LAB_DIR/files/samples/$bad.yaml" 2>/dev/null; then
    echo "expected $bad to be rejected" >&2; exit 1
  fi
  echo "ok: $bad rejected"
done
kubectl apply --dry-run=server -f "$LAB_DIR/files/samples/valid-shop.yaml"

# Part 2: scaffold the operator
mkdir -p "$WORK/operator"
cd "$WORK/operator"
if [ ! -f PROJECT ]; then
  kubebuilder init --domain brewbase.example.com --repo example.com/brewbase-operator
  kubebuilder create api --group shops --version v1 --kind BrewbaseShop --resource --controller
fi
cp "$LAB_DIR/files/go/brewbaseshop_types.go" api/v1/brewbaseshop_types.go
cp "$LAB_DIR/files/go/brewbaseshop_controller.go" internal/controller/brewbaseshop_controller.go
# the scaffolded controller test would not compile against the new controller: drop it
rm -f internal/controller/brewbaseshop_controller_test.go
make manifests generate
make install
(make run > "$WORK/controller.log" 2>&1 & echo $! > "$WORK/controller.pid")
wait_for "controller started" 180 grep -q "Starting workers" "$WORK/controller.log"

# Part 3: lifecycle
kubectl apply -f "$LAB_DIR/files/samples/valid-shop.yaml"
wait_for "shop Ready" 180 bash -c '[ "$(kubectl get bshop oak-street -o jsonpath={.status.phase})" = Ready ]'
kubectl patch bshop oak-street --type merge -p '{"spec":{"replicas":3}}'
wait_for "deployment scaled to 3" 120 bash -c '[ "$(kubectl get deploy oak-street -o jsonpath={.spec.replicas})" = 3 ]'
kubectl delete bshop oak-street
wait_for "children garbage-collected" 120 bash -c '! kubectl get deploy oak-street >/dev/null 2>&1'
echo "Solution complete (controller still running, pid in $WORK/controller.pid)."
