#!/usr/bin/env bash
# C16-LAB11 setup: needs Linux (Ubuntu 24.04), sudo, iproute2, nftables, python3, tcpdump, dnsutils. Injects three faults.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c16-lab11}"
export NL_RUN="${NL_RUN:-/tmp/c16-netlab}"
need=""
for c in ip nft python3 tcpdump dig nc; do command -v "$c" >/dev/null 2>&1 || need=1; done
if [ -n "$need" ]; then
  sudo apt-get update -qq && sudo apt-get install -y -qq iproute2 nftables python3 tcpdump dnsutils netcat-openbsd
fi
mkdir -p "$LAB_DIR"
cp -r "$HERE/files" "$LAB_DIR/"
rm -f "$LAB_DIR/incident-note.md"
sudo env NL_RUN="$NL_RUN" bash "$LAB_DIR/files/build_broken.sh"
echo "Lab folder: $LAB_DIR"
echo "Symptom: orders-api logs ECONNREFUSED and timeouts when it writes to PostgreSQL."
echo "Try:     sudo ip netns exec c16-app python3 $LAB_DIR/files/orders_api.py"
