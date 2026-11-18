#!/usr/bin/env bash
# C15-LAB30 reference solution: fix the four faults through Git (plus restoring the decryption key) and wait for Ready.
set -euo pipefail
LAB_DIR="$(cd "$(dirname "$0")" && pwd)"
WORK="$LAB_DIR/.work"
export PATH="$WORK/bin:$PATH"
kubectl config use-context kind-c15-flux >/dev/null

cd "$WORK/fleet"
git pull -q --rebase origin main
# 1. wrong path
sed -i 's#path: ./apps/stagin$#path: ./apps/staging#' clusters/lab/apps.yaml
# 2. dependency direction: infra-config depends on infra-crds, not the other way round
cp "$LAB_DIR/files/repo/clusters/lab/infrastructure.yaml" clusters/lab/infrastructure.yaml
# 4. HelmRelease values must satisfy the chart schema
sed -i 's/replicaCount: "two"/replicaCount: 2/' apps/staging/release.yaml
git commit -q -am "Fix staging path, infrastructure ordering and staging replica count"
git push -q origin main
# 3. restore the SOPS decryption key (the cluster Secret is not in Git by design)
kubectl -n flux-system create secret generic sops-age --from-file=age.agekey="$WORK/age.agekey" --dry-run=client -o yaml | kubectl apply -f -

end=$((SECONDS + 600))
while :; do
  flux reconcile source git flux-system >/dev/null 2>&1 || true
  ready=$(kubectl -n flux-system get kustomizations -o jsonpath='{range .items[*]}{.metadata.name}={.status.conditions[?(@.type=="Ready")].status}{"\n"}{end}' | grep -c '=True' || true)
  hr=$(kubectl get helmreleases -A -o jsonpath='{range .items[*]}{.metadata.name}={.status.conditions[?(@.type=="Ready")].status}{"\n"}{end}' | grep -c '=True' || true)
  [ "$ready" -ge 5 ] && [ "$hr" -ge 2 ] && break
  [ "$SECONDS" -ge "$end" ] && { echo "did not become Ready in time" >&2; flux get kustomizations; flux get helmreleases -A; exit 1; }
  sleep 10
done
echo "All Kustomizations and HelmReleases are Ready."
