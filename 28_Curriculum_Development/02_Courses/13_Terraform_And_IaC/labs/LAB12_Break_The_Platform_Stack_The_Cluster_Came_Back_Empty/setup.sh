#!/usr/bin/env bash
# Builds the healthy single-configuration stack, then injects the two faults:
#  1. a change that forces the kind cluster to be replaced (renamed),
#  2. the platform namespace deleted by hand.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORK="${C13_LAB12_DIR:-$HOME/c13-lab12}"
IAC="${IAC:-$(command -v terraform || command -v tofu)}"
for t in docker kind kubectl; do command -v "$t" >/dev/null || { echo "$t is required"; exit 1; }; done
mkdir -p "$WORK"
cp -r "$HERE/files/single" "$HERE/files/charts" "$HERE/files/gitops" "$WORK/"
cd "$WORK/single"
"$IAC" init -input=false
"$IAC" apply -input=false -auto-approve
# Fault 2: someone deleted the namespace by hand.
kind get kubeconfig --name c13lab12 > "$WORK/old-kubeconfig"
kubectl --kubeconfig "$WORK/old-kubeconfig" delete namespace platform --wait=true
# Fault 1: the "innocent" change: the cluster is renamed, which forces replacement.
sed -i 's/default = "c13lab12"/default = "c13lab12-b"/' main.tf
echo "Fault injected. In $WORK/single run: $IAC plan   (read what it wants to do and what fails)"
