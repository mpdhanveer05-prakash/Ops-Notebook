#!/usr/bin/env bash
# C15-LAB11 setup: an empty kind cluster, the lab files in ~/c15-lab11, and the ingress2gateway tool.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=files/lib.sh
source "$HERE/files/lib.sh"
CLUSTER=c15-lab11
LAB_DIR="${LAB_DIR:-$HOME/c15-lab11}"
I2G_VERSION="${I2G_VERSION:-v1.2.0}"
mkdir -p "$LAB_DIR"
cp "$HERE"/files/*.yaml "$LAB_DIR/"

ensure_tools
if ! command -v ingress2gateway >/dev/null 2>&1; then
  case "$(uname -m)" in x86_64|amd64) A=x86_64 ;; aarch64|arm64) A=arm64 ;; *) echo "unsupported CPU"; exit 1 ;; esac
  TMP="$(mktemp -d)"
  curl -fsSL "https://github.com/kubernetes-sigs/ingress2gateway/releases/download/${I2G_VERSION}/ingress2gateway_Linux_${A}.tar.gz" | tar xz -C "$TMP"
  mv "$TMP/ingress2gateway" "$BIN_DIR/ingress2gateway"
  rm -rf "$TMP"
fi
make_cluster "$CLUSTER"
kubectl --context "kind-$CLUSTER" get nodes
echo "Setup done. Files are in $LAB_DIR. Install Envoy Gateway and cert-manager, then build the Gateway and routes (see README.md)."
