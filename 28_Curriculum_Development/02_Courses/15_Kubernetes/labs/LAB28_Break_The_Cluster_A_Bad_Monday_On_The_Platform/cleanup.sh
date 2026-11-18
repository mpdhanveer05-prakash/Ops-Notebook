#!/usr/bin/env bash
# C15-LAB28 cleanup: delete the kind cluster and the notes folder.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$HERE/files/lib.sh"
if command -v kind >/dev/null 2>&1; then cluster_down c15-lab28; fi
rm -rf "${LAB_DIR:-$HOME/c15-lab28}"
echo "Cleanup complete."
