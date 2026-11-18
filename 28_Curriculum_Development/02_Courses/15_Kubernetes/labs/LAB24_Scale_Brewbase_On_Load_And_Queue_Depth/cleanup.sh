#!/usr/bin/env bash
# C15-LAB24 cleanup: delete the kind cluster and the cloned VPA sources.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$HERE/files/lib.sh"
if command -v kind >/dev/null 2>&1; then cluster_down c15-lab24; fi
rm -rf "${LAB_DIR:-$HOME/c15-lab24}"
echo "Cleanup complete."
