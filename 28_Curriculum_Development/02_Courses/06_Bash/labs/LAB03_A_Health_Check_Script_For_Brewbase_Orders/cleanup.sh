#!/usr/bin/env bash
# C06-LAB03 cleanup: stop and remove the c06-lab03-orders stub and ~/c06-lab03.
# Your C02 brewbase-orders service is not touched.  Verify with: bash check.sh --cleaned
set -euo pipefail
as_root() { if ((EUID == 0)); then "$@"; else sudo "$@"; fi; }
as_root systemctl disable --now c06-lab03-orders >/dev/null 2>&1 || true
as_root rm -f /etc/systemd/system/c06-lab03-orders.service
as_root systemctl daemon-reload
as_root rm -rf /usr/local/lib/c06-lab03 /var/lib/c06-lab03
rm -rf "${HOME:?}/c06-lab03"
echo "C06-LAB03 stub and ~/c06-lab03 removed"
