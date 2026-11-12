#!/usr/bin/env bash
# C02-LAB16 cleanup: remove the lab's swap file and swappiness setting, restore the original swappiness value,
# and clear the eater units. Keep the swap file instead if you want it on ubu1 (then skip this script).
# Verify: bash check.sh --cleaned
set -euo pipefail
[[ $EUID -eq 0 ]] || exec sudo bash "$0" "$@"

state=/var/lib/c02-lab16
systemctl stop lab16-limited.service lab16-unlimited.service 2>/dev/null || true
systemctl reset-failed lab16-limited.service lab16-unlimited.service 2>/dev/null || true
if grep -qs c02-lab16 "$state/created"; then
  swapoff /swapfile-lab16 2>/dev/null || true
  rm -f /swapfile-lab16
  sed -i '\#^/swapfile-lab16[[:space:]]#d' /etc/fstab
fi
rm -f /etc/sysctl.d/99-c02-swappiness.conf
if [[ -f $state/swappiness.orig ]]; then sysctl -q -w vm.swappiness="$(cat "$state/swappiness.orig")"; fi
rm -rf "$state"
echo "cleanup: done (vm.swappiness is $(sysctl -n vm.swappiness))"
