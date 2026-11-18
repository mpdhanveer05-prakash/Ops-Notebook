#!/usr/bin/env bash
# C15-LAB18 reference solution: install the reference chart, lint, package, push to OCI, install twice, test.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=files/lib.sh
source "$HERE/files/lib.sh"
CLUSTER=c15-lab18
CTX="kind-$CLUSTER"
LAB_DIR="${LAB_DIR:-$HOME/c15-lab18}"
h() { helm --kube-context "$CTX" "$@"; }
mkdir -p "$LAB_DIR"
cp "$HERE"/files/values-dev.yaml "$HERE"/files/values-prod.yaml "$HERE"/files/ct.yaml "$LAB_DIR/"
rm -rf "$LAB_DIR/brewbase"
cp -r "$HERE/files/chart/brewbase" "$LAB_DIR/brewbase"
cd "$LAB_DIR"

echo "== lint (both environments), strict"
helm lint brewbase --strict -f values-dev.yaml
helm lint brewbase --strict -f values-prod.yaml
echo "== the schema must reject a wrong type and an unknown key"
if helm lint brewbase --set services.web.replicas=many >/dev/null 2>&1; then echo "UNEXPECTED: wrong type accepted"; fi
if helm lint brewbase --set servces.web.replicas=2 >/dev/null 2>&1; then echo "UNEXPECTED: unknown key accepted"; fi
if command -v kubeconform >/dev/null 2>&1; then helm template t brewbase -f values-prod.yaml | kubeconform -strict -summary -; else echo "(kubeconform not installed: skipped)"; fi
if command -v ct >/dev/null 2>&1; then ct lint --charts brewbase --chart-dirs . --validate-maintainers=false --check-version-increment=false || true; else echo "(ct not installed: skipped)"; fi

echo "== package and push to the local OCI registry"
rm -f brewbase-0.1.0.tgz
helm package brewbase
helm push brewbase-0.1.0.tgz oci://localhost:5001/charts --plain-http
curl -fsS http://localhost:5001/v2/charts/brewbase/tags/list; echo

echo "== install from OCI into two namespaces"
h upgrade --install brewbase oci://localhost:5001/charts/brewbase --version 0.1.0 --plain-http -n brewbase-dev -f values-dev.yaml --wait --timeout 5m
h upgrade --install brewbase oci://localhost:5001/charts/brewbase --version 0.1.0 --plain-http -n brewbase-prod -f values-prod.yaml --wait --timeout 5m
h test brewbase -n brewbase-dev --logs
h test brewbase -n brewbase-prod --logs

cat >CHANGELOG.md <<'EOF'
# Changelog
## 0.1.0
- First release: four services, ConfigMap, optional HPA and HTTPRoute, schema, migration hook, helm test.

Versioning: MAJOR for incompatible value changes (rename, removal, behaviour-changing default), MINOR for new optional values, PATCH for fixes that change nothing users configure. Bump on every change.
Umbrella vs per-service (six teams): per-service charts with a small library chart for shared helpers, because teams release independently; an umbrella chart that depends on them gives a one-command install for environments.
EOF
echo "Solution applied. Run ./check.sh"
