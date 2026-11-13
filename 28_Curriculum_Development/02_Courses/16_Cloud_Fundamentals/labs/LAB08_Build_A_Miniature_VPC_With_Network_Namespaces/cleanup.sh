#!/usr/bin/env bash
# C16-LAB08 cleanup: removes namespaces, links, the host route, background servers and the working folder.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c16-lab08}"
sudo env NL_RUN="${NL_RUN:-/tmp/c16-netlab}" bash "$HERE/files/netlab.sh" down || true
sudo rm -rf "${NL_RUN:-/tmp/c16-netlab}"
rm -rf "$LAB_DIR"
echo "Cleaned up. Verify: ip netns list (no c16-* entries) and ip route (no 10.10.1.0/24 line)"
