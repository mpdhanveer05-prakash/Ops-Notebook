#!/usr/bin/env bash
# C16-LAB08 setup: installs tools if missing and prepares the working folder. The network itself is built by you (or by solution.sh).
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c16-lab08}"
need=()
for pair in ip:iproute2 nft:nftables curl:curl python3:python3; do
  command -v "${pair%%:*}" >/dev/null 2>&1 || need+=("${pair##*:}")
done
if [ "${#need[@]}" -gt 0 ]; then
  echo "Installing: ${need[*]}"
  sudo apt-get update -qq && sudo apt-get install -y -qq "${need[@]}"
fi
mkdir -p "$LAB_DIR"
cp "$HERE/files/netlab.sh" "$HERE/files/cidrcheck.py" "$LAB_DIR/"
echo "Lab folder ready: $LAB_DIR (netlab.sh, cidrcheck.py). Your CIDR plan goes in $LAB_DIR/cidr-plan.csv"
