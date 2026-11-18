#!/usr/bin/env bash
# C15-LAB02 cleanup: deletes the kind cluster and the working folder.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$HERE/files/lib.sh"
CLUSTER="${CLUSTER:-c15-lab02}"
if command -v kind >/dev/null 2>&1; then delete_cluster "$CLUSTER"; fi
pkill -f cloud-provider-kind >/dev/null 2>&1 || true
rm -rf "${WORK_DIR:-$HOME/c15-lab02}"
if [ "${1:-}" = "--cleaned" ]; then
  if command -v kind >/dev/null 2>&1 && kind get clusters 2>/dev/null | grep -qx "$CLUSTER"; then
    echo "FAIL cluster $CLUSTER still exists"; exit 1
  fi
  echo "PASS cluster $CLUSTER is gone"
fi
echo "Cleaned up."
