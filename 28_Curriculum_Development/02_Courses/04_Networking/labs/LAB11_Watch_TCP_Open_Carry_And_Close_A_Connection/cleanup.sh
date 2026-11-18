#!/usr/bin/env bash
# C04-LAB11 cleanup: tear down the tcp-pair topology and remove ~/c04-lab11.
# Ubuntu Server 24.04 (ubu1). Packages installed by setup.sh are left in place.
#   bash cleanup.sh
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=files/common.sh
source "$here/files/common.sh"

if topo_running; then
  kill_in_ns h1 h2
  sudo netlab down "$TOPO"
fi

for n in h1 h2; do
  if ip netns list 2>/dev/null | awk '{print $1}' | grep -qx "$n"; then
    echo "WARNING: namespace $n still exists after netlab down; removing manually"
    sudo ip netns delete "$n" 2>/dev/null || true
  fi
done

if [[ -e $WORK ]]; then
  rm -rf "$WORK"
  echo "removed $WORK"
fi

echo "cleanup done; run: bash check.sh --cleaned"
