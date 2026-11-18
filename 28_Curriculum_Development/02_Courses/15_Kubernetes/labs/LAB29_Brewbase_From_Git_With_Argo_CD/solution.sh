#!/usr/bin/env bash
# C15-LAB29 reference solution: push the repo, install Argo CD, bootstrap the root app, prove self-heal and Git revert.
set -euo pipefail
LAB_DIR="$(cd "$(dirname "$0")" && pwd)"
ARGOCD_VERSION=v3.6.1
FLEET="$LAB_DIR/.work/fleet"
kubectl config use-context kind-c15-gitops >/dev/null

# wait_for <description> <timeout-seconds> <command...>: poll until the command succeeds
wait_for() {
  local what="$1" timeout="$2"; shift 2
  local end=$((SECONDS + timeout))
  until "$@" >/dev/null 2>&1; do
    if [ "$SECONDS" -ge "$end" ]; then echo "timed out waiting for: $what" >&2; return 1; fi
    sleep 3
  done
  echo "ok: $what"
}
refresh() { kubectl -n argocd annotate application "$1" argocd.argoproj.io/refresh=hard --overwrite >/dev/null; }
replicas_are() { [ "$(kubectl -n "$1" get deployment web -o jsonpath='{.spec.replicas}')" = "$2" ]; }
app_ok() { [ "$(kubectl -n argocd get application "$1" -o jsonpath='{.status.sync.status}/{.status.health.status}')" = "Synced/Healthy" ]; }

# 1. Push the repository to the in-cluster Git server
git -C "$FLEET" push -q -u origin main

# 2. Install Argo CD (server-side apply: the CRDs are too large for client-side apply)
kubectl create namespace argocd --dry-run=client -o yaml | kubectl apply -f -
kubectl apply -n argocd --server-side --force-conflicts \
  -f "https://raw.githubusercontent.com/argoproj/argo-cd/${ARGOCD_VERSION}/manifests/install.yaml"
kubectl -n argocd rollout status deployment/argocd-server --timeout=300s
kubectl -n argocd rollout status deployment/argocd-repo-server --timeout=300s
kubectl -n argocd rollout status deployment/argocd-applicationset-controller --timeout=300s
kubectl -n argocd rollout status statefulset/argocd-application-controller --timeout=300s

# 3. Bootstrap: one hand-applied Application creates the rest
kubectl apply -f "$LAB_DIR/files/root-app.yaml"
for app in root platform-addons; do wait_for "application $app" 180 kubectl -n argocd get application "$app"; done
wait_for "application brewbase-dev created" 180 kubectl -n argocd get application brewbase-dev
wait_for "application brewbase-staging created" 180 kubectl -n argocd get application brewbase-staging
for app in root platform-addons brewbase-dev brewbase-staging; do wait_for "$app Synced and Healthy" 300 app_ok "$app"; done

# 4. Self-heal: a manual change is reverted
kubectl -n brewbase-dev scale deployment web --replicas=5
wait_for "self-heal returns brewbase-dev to 1 replica" 120 replicas_are brewbase-dev 1

# 5. Change through Git, then revert through Git
cd "$FLEET"
sed -i 's/count: 1/count: 3/' apps/brewbase/overlays/dev/kustomization.yaml
git commit -q -am "Scale dev web to 3"
git push -q origin main
refresh brewbase-dev
wait_for "dev scaled to 3 from Git" 180 replicas_are brewbase-dev 3
git revert --no-edit HEAD >/dev/null
git push -q origin main
refresh brewbase-dev
wait_for "revert rolled dev back to 1" 180 replicas_are brewbase-dev 1
echo "Solution complete."
