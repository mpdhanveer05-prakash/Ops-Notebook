#!/usr/bin/env bash
# C15-LAB18 cleanup: delete the kind cluster, the local registry container and the working folder.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=files/lib.sh
source "$HERE/files/lib.sh"
command -v kind >/dev/null 2>&1 && kind delete cluster --name c15-lab18 || true
docker rm -f c15-lab18-registry >/dev/null 2>&1 || true
rm -rf "${LAB_DIR:-$HOME/c15-lab18}"
echo "Cleaned up. Verify with: ./check.sh --cleaned"
