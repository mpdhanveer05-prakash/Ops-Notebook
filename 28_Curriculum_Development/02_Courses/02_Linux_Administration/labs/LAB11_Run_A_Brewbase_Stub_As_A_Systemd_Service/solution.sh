#!/usr/bin/env bash
# C02-LAB11 reference solution: environment file, log directory, unit, enable and start, then the port drop-in.
# Run setup.sh first. Needs root: re-runs itself with sudo. Safe to run again.
set -euo pipefail
[[ $EUID -eq 0 ]] || exec sudo bash "$0" "$@"
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

wait_health() {   # wait_health PORT: up to 15 s for /healthz to answer 200
  for _ in $(seq 1 30); do
    [[ $(curl -s -o /dev/null -w '%{http_code}' "http://127.0.0.1:$1/healthz" || true) == 200 ]] && return 0
    sleep 0.5
  done
  echo "no healthy answer on port $1" >&2; return 1
}

echo "== environment file (read by systemd as root; not world-readable)"
install -d -o root -g brewbase -m 0750 /etc/brewbase
install -o root -g brewbase -m 0640 "$here/files/orders.env" /etc/brewbase/orders.env

echo "== log directory owned by the service account"
install -d -o brewbase -g brewbase -m 0750 /var/log/brewbase

echo "== unit file"
install -o root -g root -m 0644 "$here/files/brewbase-orders.service" /etc/systemd/system/brewbase-orders.service
systemd-analyze verify /etc/systemd/system/brewbase-orders.service || true
systemctl daemon-reload
systemctl enable --now brewbase-orders.service
wait_health 8000
systemctl status brewbase-orders --no-pager | head -n 5

echo "== drop-in: the documented port 3000"
install -d -m 0755 /etc/systemd/system/brewbase-orders.service.d
install -m 0644 "$here/files/10-port.conf" /etc/systemd/system/brewbase-orders.service.d/10-port.conf
systemctl daemon-reload
systemctl restart brewbase-orders.service
wait_health 3000
systemctl cat brewbase-orders --no-pager | tail -n 5
curl -s http://127.0.0.1:3000/healthz
