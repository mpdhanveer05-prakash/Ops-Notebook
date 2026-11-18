#!/usr/bin/env bash
# C15-LAB03 reference solution: generate and apply a manifest, show an apply conflict, answer the ten queries.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$HERE/files/lib.sh"
WORK_DIR="${WORK_DIR:-$HOME/c15-lab03}"
CLUSTER=c15-lab03
kind get clusters 2>/dev/null | grep -qx "$CLUSTER" || bash "$HERE/setup.sh"
kubectl config use-context "kind-$CLUSTER" >/dev/null

# Part 1: generate a manifest, refine it, apply with server-side apply under a named field manager.
kubectl -n lab03 create deployment brew-web --image=nginx:1.30.6-alpine --replicas=2 --dry-run=client -o yaml > "$WORK_DIR/brew-web.yaml"
kubectl -n lab03 apply --server-side --field-manager=student -f "$WORK_DIR/brew-web.yaml"
wait_rollout lab03 brew-web

# Part 2: another manager changes replicas; our next apply conflicts; then we take the field back.
kubectl -n lab03 scale deployment brew-web --replicas=3
{
  echo "--- apply without --force-conflicts"
  kubectl -n lab03 apply --server-side --field-manager=student -f "$WORK_DIR/brew-web.yaml" 2>&1 || true
  echo "--- apply with --force-conflicts"
  kubectl -n lab03 apply --server-side --force-conflicts --field-manager=student -f "$WORK_DIR/brew-web.yaml" 2>&1
} | tee "$WORK_DIR/conflict.txt"
wait_rollout lab03 brew-web

# Part 3: namespace default for this context.
kubectl config set-context --current --namespace=lab03 >/dev/null

# Part 4: the ten answers.
node=$(kubectl -n lab03 get pods -l app.kubernetes.io/name=shop-api-test -o jsonpath='{.items[0].spec.nodeName}')
cat > "$WORK_DIR/answers.txt" <<ANS
Q1=$(kubectl -n lab03 get pods -l env=prod --no-headers | wc -l)
Q2=$(kubectl -n lab03 get deploy shop-api -o jsonpath='{.spec.template.spec.containers[0].image}')
Q3=$(kubectl -n lab03 get svc shop-web -o jsonpath='{.spec.clusterIP}')
Q4=$(kubectl -n lab03 get deploy -o custom-columns=NAME:.metadata.name,TEAM:.metadata.annotations.team --no-headers | awk '$2=="orders"{print $1}')
Q5=$(kubectl -n lab03 get deploy -l tier=backend --sort-by=.metadata.name -o jsonpath='{range .items[*]}{.metadata.name}{","}{end}' | sed 's/,$//')
Q6=$(kubectl -n lab03 get pods -o jsonpath='{range .items[*]}{range .spec.containers[*]}{.name}{"\n"}{end}{end}' | grep -v '^$' | wc -l)
Q7=apps/v1
Q8=IntOrString
Q9=$node
Q10=lab03
ANS
cat "$WORK_DIR/answers.txt"
