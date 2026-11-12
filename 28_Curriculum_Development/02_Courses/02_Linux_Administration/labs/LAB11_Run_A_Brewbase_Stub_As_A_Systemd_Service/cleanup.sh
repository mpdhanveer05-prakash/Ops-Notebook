#!/usr/bin/env bash
# C02-LAB11 cleanup: stop and remove brewbase-orders.service with its drop-ins, and remove the files, directories
# and account that did not exist before setup.sh ran. Verify with: sudo bash check.sh --cleaned
# If you continue with C02-LAB12/LAB13, keep the service and skip this script.
set -euo pipefail
[[ $EUID -eq 0 ]] || exec sudo bash "$0" "$@"
state=/var/lib/c02-lab11
existed() { [[ -f $state/before ]] && grep -qx "$1" "$state/before"; }

systemctl disable --now brewbase-orders.service >/dev/null 2>&1 || true
rm -rf /etc/systemd/system/brewbase-orders.service /etc/systemd/system/brewbase-orders.service.d
systemctl daemon-reload
systemctl reset-failed brewbase-orders.service 2>/dev/null || true

rm -f /opt/brewbase/orders_api.py /etc/brewbase/orders.env
for d in /opt/brewbase /etc/brewbase /var/log/brewbase; do
  if ! existed "$d"; then rm -rf "$d"; fi
done
if ! existed user:brewbase; then userdel brewbase 2>/dev/null || true; fi
rm -rf "$state"
echo "cleanup: done"
