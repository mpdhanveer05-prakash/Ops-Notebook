#!/usr/bin/env bash
# C16-LAB11 cleanup: tears down namespaces, links, the host route, stand-in servers and the working folder.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c16-lab11}"
export NL_RUN="${NL_RUN:-/tmp/c16-netlab}"
sudo env NL_RUN="$NL_RUN" bash "$HERE/files/netlab.sh" down || true
sudo rm -rf "$NL_RUN"
rm -rf "$LAB_DIR"
echo "Cleaned up. Verify: ip netns list shows no c16-* entries."
