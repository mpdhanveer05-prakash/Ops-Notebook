#!/usr/bin/env bash
# C02-LAB18 cleanup for the SIMULATION: stop the stub, delete both namespaces (which deletes the veth pair) and
# their hosts files. It never touches real interfaces. Verify: bash check.sh --cleaned
set -euo pipefail
[[ $EUID -eq 0 ]] || exec sudo bash "$0" "$@"
systemctl stop lab18-orders 2>/dev/null || true
systemctl reset-failed lab18-orders 2>/dev/null || true
for ns in lab18-ubu1 lab18-rocky1; do
  ip netns del "$ns" 2>/dev/null || true
  rm -rf "/etc/netns/$ns"
done
rmdir /etc/netns 2>/dev/null || true
rm -rf /var/lib/c02-lab18
echo "cleanup: done"
