#!/usr/bin/env bash
# C15-LAB30 setup: kind cluster + in-cluster Git server, Flux bootstrap, a healthy baseline (HelmReleases, CRD, SOPS secret),
# then a "bad commit" and a deleted decryption key that break reconciliation four ways.
# Linux only: the host must be able to reach the kind node's container IP (native Docker Engine or WSL2 with Docker Engine).
set -euo pipefail
LAB_DIR="$(cd "$(dirname "$0")" && pwd)"
WORK="$LAB_DIR/.work"
BIN="$WORK/bin"
CLUSTER=c15-flux
NODE_IMAGE="kindest/node:v1.37.0"
FLUX_VERSION=2.10.0
SOPS_VERSION=v3.13.3
AGE_VERSION=v1.3.2

for c in docker kind kubectl git curl tar; do
  command -v "$c" >/dev/null || { echo "missing required tool: $c" >&2; exit 1; }
done
mkdir -p "$BIN"
export PATH="$BIN:$PATH"

# --- pinned CLI tools (amd64 Linux), downloaded into .work/bin ---
if ! command -v flux >/dev/null; then
  curl -fsSL "https://github.com/fluxcd/flux2/releases/download/v${FLUX_VERSION}/flux_${FLUX_VERSION}_linux_amd64.tar.gz" | tar -xz -C "$BIN" flux
fi
if ! command -v sops >/dev/null; then
  curl -fsSL -o "$BIN/sops" "https://github.com/getsops/sops/releases/download/${SOPS_VERSION}/sops-${SOPS_VERSION}.linux.amd64"
  chmod +x "$BIN/sops"
fi
if ! command -v age-keygen >/dev/null; then
  curl -fsSL "https://github.com/FiloSottile/age/releases/download/${AGE_VERSION}/age-${AGE_VERSION}-linux-amd64.tar.gz" \
    | tar -xz -C "$BIN" --strip-components=1 age/age age/age-keygen
fi

# --- cluster and Git server ---
if kind get clusters 2>/dev/null | grep -qx "$CLUSTER"; then
  echo "kind cluster $CLUSTER already exists"
else
  kind create cluster --name "$CLUSTER" --image "$NODE_IMAGE" --wait 120s
fi
kubectl config use-context "kind-$CLUSTER" >/dev/null
kubectl create namespace gitops --dry-run=client -o yaml | kubectl apply -f -
kubectl -n gitops create configmap gitserver --from-file=gitserver.py="$LAB_DIR/files/gitserver.py" --dry-run=client -o yaml | kubectl apply -f -
kubectl apply -f "$LAB_DIR/files/gitserver.yaml"
kubectl -n gitops rollout status deployment/gitserver --timeout=180s

# The Git URL must work from the host (flux CLI) and from Pods (source-controller): use the node IP and the NodePort.
NODE_IP="$(docker inspect "${CLUSTER}-control-plane" --format '{{.NetworkSettings.Networks.kind.IPAddress}}')"
GIT_URL="http://${NODE_IP}:30080/fleet.git"
echo "$GIT_URL" > "$WORK/git-url"
for _ in $(seq 1 30); do curl -fs "${GIT_URL}/info/refs?service=git-upload-pack" >/dev/null && break; sleep 2; done
curl -fs "${GIT_URL}/info/refs?service=git-upload-pack" >/dev/null || { echo "Git server not reachable at $GIT_URL" >&2; exit 1; }

# --- age key and Flux bootstrap ---
[ -f "$WORK/age.agekey" ] || age-keygen -o "$WORK/age.agekey" 2>/dev/null
AGE_PUB="$(age-keygen -y "$WORK/age.agekey")"
flux check --pre
flux bootstrap git --url="$GIT_URL" --branch=main --path=clusters/lab --interval=30s \
  --token-auth --username=lab --password=lab --allow-insecure-http=true --silent
kubectl -n flux-system create secret generic sops-age --from-file=age.agekey="$WORK/age.agekey" --dry-run=client -o yaml | kubectl apply -f -

# --- healthy baseline commit ---
rm -rf "$WORK/fleet"
git clone -q "$GIT_URL" "$WORK/fleet"
cd "$WORK/fleet"
git config user.name "Lab Learner"
git config user.email "learner@example.invalid"
cp -r "$LAB_DIR/files/repo/." .
sops --encrypt --age "$AGE_PUB" --encrypted-regex '^(data|stringData)$' "$LAB_DIR/files/secret.yaml" > apps/dev/orders-db.enc.yaml
git add -A
git commit -q -m "Add infrastructure, dev and staging apps with an encrypted secret"
git push -q origin main

echo "Waiting for the healthy baseline to reconcile..."
end=$((SECONDS + 600))
while :; do
  flux reconcile source git flux-system >/dev/null 2>&1 || true
  ready=$(kubectl -n flux-system get kustomizations -o jsonpath='{range .items[*]}{.metadata.name}={.status.conditions[?(@.type=="Ready")].status}{"\n"}{end}' | grep -c '=True' || true)
  [ "$ready" -ge 5 ] && break
  [ "$SECONDS" -ge "$end" ] && { echo "baseline did not become Ready in time" >&2; flux get kustomizations; exit 1; }
  sleep 10
done
echo "Baseline healthy."

# --- inject the faults ---
# 1 + 4: wrong path for apps-staging, and a string where the chart schema wants an integer
sed -i 's#path: ./apps/staging#path: ./apps/stagin#' clusters/lab/apps.yaml
sed -i 's/replicaCount: 2/replicaCount: "two"/' apps/staging/release.yaml
# 2: infra-crds now waits for infra-config, which needs the CRD (a dependency cycle in the wrong direction)
cp "$LAB_DIR/files/break/infrastructure.yaml" clusters/lab/infrastructure.yaml
git commit -q -am "Tidy staging and reorder infrastructure"
git push -q origin main
# 3: the decryption key is lost from the cluster
kubectl -n flux-system delete secret sops-age
flux reconcile source git flux-system >/dev/null 2>&1 || true
echo "Setup complete. The Flux cluster is now broken: find out why. Your working copy is $WORK/fleet; the age key is $WORK/age.agekey."
