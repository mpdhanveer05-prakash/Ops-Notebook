#!/usr/bin/env bash
# C15-LAB21 cleanup: delete the kind cluster.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$HERE/files/lib.sh"
if command -v kind >/dev/null 2>&1; then cluster_down c15-lab21; fi
echo "Cleanup complete."
