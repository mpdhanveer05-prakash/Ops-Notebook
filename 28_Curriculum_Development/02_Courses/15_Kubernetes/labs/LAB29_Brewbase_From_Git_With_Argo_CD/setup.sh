#!/usr/bin/env bash
# C15-LAB29 setup: kind cluster, in-cluster Git server, and a local working copy of the fleet repository (not yet pushed).
set -euo pipefail
LAB_DIR="$(cd "$(dirname "$0")" && pwd)"
CLUSTER=c15-gitops
NODE_IMAGE="kindest/node:v1.37.0"

for c in docker kind kubectl git curl; do
  command -v "$c" >/dev/null || { echo "missing required tool: $c" >&2; exit 1; }
done

if kind get clusters 2>/dev/null | grep -qx "$CLUSTER"; then
  echo "kind cluster $CLUSTER already exists"
else
  kind create cluster --name "$CLUSTER" --image "$NODE_IMAGE" --config "$LAB_DIR/files/kind.yaml" --wait 120s
fi
kubectl config use-context "kind-$CLUSTER" >/dev/null

kubectl create namespace gitops --dry-run=client -o yaml | kubectl apply -f -
kubectl -n gitops create configmap gitserver --from-file=gitserver.py="$LAB_DIR/files/gitserver.py" \
  --dry-run=client -o yaml | kubectl apply -f -
kubectl apply -f "$LAB_DIR/files/gitserver.yaml"
kubectl -n gitops rollout status deployment/gitserver --timeout=180s

for _ in $(seq 1 30); do
  if curl -fs "http://localhost:8080/fleet.git/info/refs?service=git-upload-pack" >/dev/null; then break; fi
  sleep 2
done
curl -fs "http://localhost:8080/fleet.git/info/refs?service=git-upload-pack" >/dev/null \
  || { echo "Git server not reachable on http://localhost:8080" >&2; exit 1; }

rm -rf "$LAB_DIR/.work"
mkdir -p "$LAB_DIR/.work"
cp -r "$LAB_DIR/files/fleet" "$LAB_DIR/.work/fleet"
cd "$LAB_DIR/.work/fleet"
git init -q -b main
git config user.name "Lab Learner"
git config user.email "learner@example.invalid"
git add -A
git commit -q -m "Initial fleet: platform add-ons and Brewbase overlays"
git remote add origin http://localhost:8080/fleet.git
echo "Setup complete. Working copy: $LAB_DIR/.work/fleet (not pushed yet)."
