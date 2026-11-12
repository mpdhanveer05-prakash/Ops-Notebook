#!/usr/bin/env bash
# C02-LAB16 setup: record the starting memory state and settings so cleanup.sh can restore them.
# Ubuntu 24.04 (ubu1) or Rocky Linux 9. Needs root: re-runs itself with sudo. Safe to run again.
set -euo pipefail
[[ $EUID -eq 0 ]] || exec sudo env CI="${CI:-false}" bash "$0" "$@"

state=/var/lib/c02-lab16
mkdir -p "$state"
for tool in python3 systemd-run vmstat free swapon mkswap; do
  command -v "$tool" >/dev/null || { echo "setup: $tool is missing" >&2; exit 1; }
done
[[ -f $state/swappiness.orig ]] || sysctl -n vm.swappiness > "$state/swappiness.orig"
[[ -f $state/started ]] || date +%s > "$state/started"
if [[ -e /swapfile-lab16 ]] && ! grep -q c02-lab16 "$state/created" 2>/dev/null; then
  echo "setup: /swapfile-lab16 already exists and was not created by this lab; the lab will not touch it." >&2
  echo "       Remove or rename it first, or do the swap steps by hand with another name." >&2
  exit 1
fi
systemctl reset-failed lab16-limited.service lab16-unlimited.service 2>/dev/null || true

echo "== Starting point"
free -h
swapon --show
echo "vm.swappiness = $(sysctl -n vm.swappiness)"
echo "setup: ready. Follow README.md from step 2."
