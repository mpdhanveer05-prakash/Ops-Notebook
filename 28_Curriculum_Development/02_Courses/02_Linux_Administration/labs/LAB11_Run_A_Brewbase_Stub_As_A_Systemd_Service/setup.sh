#!/usr/bin/env bash
# C02-LAB11 setup: create the brewbase service account (if missing) and install the orders-api stub in
# /opt/brewbase. You write the environment file, the unit and the drop-in yourself (README.md).
# Ubuntu 24.04 (also Rocky 9) with systemd. Needs root: re-runs itself with sudo. Safe to run again: it removes
# an earlier lab installation of brewbase-orders.service first.
set -euo pipefail
[[ $EUID -eq 0 ]] || exec sudo bash "$0" "$@"
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
state=/var/lib/c02-lab11
unit=/etc/systemd/system/brewbase-orders.service

command -v python3 >/dev/null || { echo "setup: python3 is required" >&2; exit 1; }
if ! command -v curl >/dev/null; then
  if command -v apt-get >/dev/null; then apt-get install -y -q curl; else dnf install -y -q curl; fi
fi

mkdir -p "$state"
if [[ ! -f $state/before ]]; then
  : > "$state/before"
  for p in /opt/brewbase /etc/brewbase /var/log/brewbase; do [[ -e $p ]] && echo "$p" >> "$state/before"; done
  id brewbase >/dev/null 2>&1 && echo user:brewbase >> "$state/before"
fi

# Remove a unit left by an earlier run of this lab (recognised by its description).
if [[ -f $unit ]] && grep -q 'C02 course stub' "$unit"; then
  systemctl disable --now brewbase-orders.service >/dev/null 2>&1 || true
  rm -rf "$unit" /etc/systemd/system/brewbase-orders.service.d
  systemctl daemon-reload
  systemctl reset-failed brewbase-orders.service 2>/dev/null || true
fi

id brewbase >/dev/null 2>&1 || useradd -r -s /usr/sbin/nologin brewbase
install -d -o root -g root -m 0755 /opt/brewbase
install -o root -g root -m 0644 "$here/files/orders_api.py" /opt/brewbase/orders_api.py

cat <<EOF
setup: ready.
  service account: $(id brewbase)
  program:         /opt/brewbase/orders_api.py (owned by root, readable by all)
Now follow README.md: run it by hand once, then write /etc/brewbase/orders.env,
/etc/systemd/system/brewbase-orders.service and a drop-in for port 3000. Then: sudo bash check.sh
EOF
