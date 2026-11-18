#!/usr/bin/env bash
# C15-LAB32 setup: kind cluster and the Kubebuilder CLI (pinned). Go must already be installed (Ubuntu 24.04 CI runners have it).
set -euo pipefail
LAB_DIR="$(cd "$(dirname "$0")" && pwd)"
WORK="$LAB_DIR/.work"
CLUSTER=c15-operator
NODE_IMAGE="kindest/node:v1.37.0"
KUBEBUILDER_VERSION=v4.16.0

for c in docker kind kubectl go curl make; do
  command -v "$c" >/dev/null || { echo "missing required tool: $c" >&2; exit 1; }
done
mkdir -p "$WORK/bin"
if [ ! -x "$WORK/bin/kubebuilder" ]; then
  curl -fsSL -o "$WORK/bin/kubebuilder" \
    "https://github.com/kubernetes-sigs/kubebuilder/releases/download/${KUBEBUILDER_VERSION}/kubebuilder_linux_amd64"
  chmod +x "$WORK/bin/kubebuilder"
fi

if kind get clusters 2>/dev/null | grep -qx "$CLUSTER"; then
  echo "kind cluster $CLUSTER already exists"
else
  kind create cluster --name "$CLUSTER" --image "$NODE_IMAGE" --wait 120s
fi
kubectl config use-context "kind-$CLUSTER" >/dev/null
echo "Setup complete: cluster $CLUSTER, Kubebuilder $("$WORK/bin/kubebuilder" version 2>/dev/null | head -n1 || echo "$KUBEBUILDER_VERSION")."
