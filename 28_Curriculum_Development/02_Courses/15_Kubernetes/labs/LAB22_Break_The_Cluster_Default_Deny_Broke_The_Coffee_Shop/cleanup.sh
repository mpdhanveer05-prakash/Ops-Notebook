#!/usr/bin/env bash
# C15-LAB22 cleanup: delete the kind cluster (this removes the encryption key with it).
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$HERE/files/lib.sh"
if command -v kind >/dev/null 2>&1; then cluster_down c15-lab22; fi
echo "Cleanup complete."
