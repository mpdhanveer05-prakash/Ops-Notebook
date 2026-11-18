#!/usr/bin/env bash
# C15-LAB20 cleanup: delete the kind cluster and the lab folder.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$HERE/files/lib.sh"
LAB_DIR="${LAB_DIR:-$HOME/c15-lab20}"
if command -v kind >/dev/null 2>&1; then cluster_down c15-lab20; fi
rm -rf "$LAB_DIR"
echo "Cleanup complete."
