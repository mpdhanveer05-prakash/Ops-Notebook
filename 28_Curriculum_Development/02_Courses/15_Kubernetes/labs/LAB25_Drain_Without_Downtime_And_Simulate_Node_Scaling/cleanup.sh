#!/usr/bin/env bash
# C15-LAB25 cleanup: delete the kind cluster (fake nodes and KWOK go with it).
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$HERE/files/lib.sh"
if command -v kind >/dev/null 2>&1; then cluster_down c15-lab25; fi
echo "Cleanup complete."
