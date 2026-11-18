#!/usr/bin/env bash
# C15-LAB16 reference solution: build the kustomize tree, render, deploy dev and prod, record the differences.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=files/lib.sh
source "$HERE/files/lib.sh"
CLUSTER=c15-lab16
CTX="kind-$CLUSTER"
LAB_DIR="${LAB_DIR:-$HOME/c15-lab16}"
k() { kubectl --context "$CTX" "$@"; }
mkdir -p "$LAB_DIR"
rm -rf "$LAB_DIR/kustomize"
cp -r "$HERE/files/solution/kustomize" "$LAB_DIR/kustomize"
cd "$LAB_DIR/kustomize"

echo "== render every overlay"
for env in dev staging prod; do
  k kustomize "overlays/$env" >"$LAB_DIR/rendered-$env.yaml"
  echo "$env: $(grep -c '^kind:' "$LAB_DIR/rendered-$env.yaml") objects"
done

echo "== what differs between dev and prod"
diff "$LAB_DIR/rendered-dev.yaml" "$LAB_DIR/rendered-prod.yaml" >"$LAB_DIR/differences.txt" || true
head -60 "$LAB_DIR/differences.txt"

echo "== deploy dev and prod"
for ns in brewbase-dev brewbase-prod; do k create namespace "$ns" --dry-run=client -o yaml | k apply -f -; done
set +e; k diff -k overlays/prod >/dev/null; RC=$?; set -e
echo "kubectl diff -k before apply exits $RC (1 = differences expected)"
k apply -k overlays/dev
k apply -k overlays/prod
for ns in brewbase-dev brewbase-prod; do k -n "$ns" wait deployment --all --for=condition=Available --timeout=180s; done
set +e; k diff -k overlays/dev >/dev/null; RC1=$?; k diff -k overlays/prod >/dev/null; RC2=$?; set -e
echo "kubectl diff -k after apply: dev=$RC1 prod=$RC2 (0 = empty)"

cat >"$LAB_DIR/notes.md" <<'EOF'
# Differences between dev and prod (intended)
- namespace brewbase-dev vs brewbase-prod
- replicas 1/1/1 vs 3/3/2
- image tag 0.2.3 (base) vs 1.0 (images transformer)
- ConfigMap LOG_LEVEL info vs warn (generator merge), hence a different hash suffix and a rollout on change
- orders-api: resource requests and limits (strategic merge) and the -text argument (JSON 6902)
- PodDisruptionBudget only in prod (component)
- environment label
EOF
echo "Solution applied. Run ./check.sh"
