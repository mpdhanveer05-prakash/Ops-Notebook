#!/usr/bin/env bash
# C15-LAB13 cleanup: delete the kind cluster (and with it all volumes) and the working folder.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=files/lib.sh
source "$HERE/files/lib.sh"
command -v kind >/dev/null 2>&1 && kind delete cluster --name c15-lab13 || true
rm -rf "${LAB_DIR:-$HOME/c15-lab13}"
echo "Cleaned up. Verify with: ./check.sh --cleaned"
