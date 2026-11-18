#!/usr/bin/env bash
# C15-LAB18 check: lint, schema, registry, two releases, helm test, differences between environments, selectors.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=files/lib.sh
source "$HERE/files/lib.sh"
CLUSTER=c15-lab18
CTX="kind-$CLUSTER"
LAB_DIR="${LAB_DIR:-$HOME/c15-lab18}"
CH="$LAB_DIR/brewbase"
k() { kubectl --context "$CTX" "$@"; }
h() { helm --kube-context "$CTX" "$@"; }

if [ "${1:-}" = "--cleaned" ]; then
  if kind get clusters 2>/dev/null | grep -qx "$CLUSTER"; then fail "cluster $CLUSTER still exists"; else pass "cluster $CLUSTER is gone"; fi
  if docker ps -a --format '{{.Names}}' 2>/dev/null | grep -qx c15-lab18-registry; then fail "registry container still exists"; else pass "registry container is gone"; fi
  finish
fi
kind get clusters 2>/dev/null | grep -qx "$CLUSTER" || { echo "FAIL no kind cluster $CLUSTER (run setup.sh)"; exit 1; }
[ -f "$CH/Chart.yaml" ] || { echo "FAIL no chart at $CH"; exit 1; }

for env in dev prod; do
  if helm lint "$CH" --strict -f "$LAB_DIR/values-$env.yaml" >/dev/null 2>&1; then pass "helm lint --strict passes with values-$env.yaml"; else fail "helm lint fails with values-$env.yaml"; fi
done
if command -v ct >/dev/null 2>&1; then
  if ct lint --charts "$CH" --chart-dirs "$LAB_DIR" --validate-maintainers=false --check-version-increment=false >/dev/null 2>&1; then pass "ct lint passes"; else fail "ct lint fails"; fi
else echo "SKIP ct is not installed (ct lint not run)"; fi

if helm lint "$CH" --set services.web.replicas=many >/dev/null 2>&1; then fail "schema accepted a string for replicas"; else pass "schema rejects replicas=many"; fi
if helm lint "$CH" --set servces.web.replicas=2 >/dev/null 2>&1; then fail "schema accepted the misspelt key servces"; else pass "schema rejects the unknown key servces"; fi

SEL="$(helm template t "$CH" -f "$LAB_DIR/values-dev.yaml" 2>/dev/null | awk '/matchLabels:/{f=5} f>0 {print; f--}' | grep -Eci 'version|helm.sh/chart')"
[ "${SEL:-1}" = "0" ] && pass "selectors contain no version or chart labels" || fail "selector labels include a version or chart label"

TAGS="$(curl -fsS http://localhost:5001/v2/charts/brewbase/tags/list 2>/dev/null)"
echo "$TAGS" | grep -q '"0.1.0"' && pass "registry has brewbase 0.1.0" || fail "chart 0.1.0 not found in the local registry (helm push ... --plain-http)"

st() { h status brewbase -n "$1" -o json 2>/dev/null | grep -o '"status": *"[a-z-]*"' | head -n1 | sed 's/.*: *"//; s/"//'; }
for ns in brewbase-dev brewbase-prod; do
  [ "$(st "$ns")" = "deployed" ] && pass "release brewbase in $ns is deployed" || fail "release brewbase in $ns is not deployed"
  if h test brewbase -n "$ns" >/dev/null 2>&1; then pass "helm test passes in $ns"; else fail "helm test fails in $ns"; fi
done

D="$(k -n brewbase-dev get deploy -l app.kubernetes.io/component=orders-api -o jsonpath='{.items[0].spec.replicas}' 2>/dev/null)"
P="$(k -n brewbase-prod get deploy -l app.kubernetes.io/component=orders-api -o jsonpath='{.items[0].spec.replicas}' 2>/dev/null)"
if [ -n "$D" ] && [ -n "$P" ] && [ "$P" -gt "$D" ]; then pass "prod runs more orders-api replicas ($P) than dev ($D)"; else fail "prod should have more orders-api replicas than dev (dev=$D prod=$P)"; fi

[ -f "$LAB_DIR/CHANGELOG.md" ] && pass "CHANGELOG.md exists" || fail "no $LAB_DIR/CHANGELOG.md"
finish
