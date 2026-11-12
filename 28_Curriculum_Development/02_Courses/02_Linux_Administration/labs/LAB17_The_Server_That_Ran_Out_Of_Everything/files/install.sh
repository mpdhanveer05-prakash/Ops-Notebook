#!/usr/bin/env bash
# Install a fresh, healthy brewbase-orders.service (C02 course stub) from this folder, as C02-LAB11 describes it.
# Ubuntu 24.04 or Rocky Linux 9, run as root. Safe to run again: every run resets the service to a known-good state.
#   bash install.sh            install or reset
#   bash install.sh --remove   remove what install.sh created and restore a backed-up earlier installation
# The first run backs up an existing brewbase-orders installation (for example your own from C02-LAB11) to
# /var/lib/c02-orders-lab/backup; --remove puts it back.
set -euo pipefail
[[ $EUID -eq 0 ]] || { echo "install.sh: run as root (sudo bash install.sh)" >&2; exit 1; }

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
state=/var/lib/c02-orders-lab
unit=/etc/systemd/system/brewbase-orders.service
dropdir=/etc/systemd/system/brewbase-orders.service.d
marker="installed by a C02 lab script"

stop_everything() {
  systemctl stop brewbase-orders.service orders-debug.service 2>/dev/null || true
  systemctl reset-failed brewbase-orders.service orders-debug.service 2>/dev/null || true
}

if [[ ${1:-} == --remove ]]; then
  stop_everything
  systemctl disable brewbase-orders.service 2>/dev/null || true
  rm -rf "$unit" "$dropdir" /opt/brewbase/orders_api.py /etc/brewbase/orders.env /etc/brewbase/orders.env.old
  rmdir /opt/brewbase /etc/brewbase 2>/dev/null || true
  rm -rf /var/log/brewbase
  if [[ -d $state/backup ]]; then
    echo "install.sh: restoring the earlier brewbase-orders installation from $state/backup"
    cp -a "$state/backup/." /
  fi
  if [[ -f $state/created-user ]] && id brewbase >/dev/null 2>&1; then
    userdel brewbase
  fi
  rm -rf "$state"
  systemctl daemon-reload
  echo "install.sh: brewbase-orders lab installation removed"
  exit 0
fi

mkdir -p "$state"
if [[ -f $unit ]] && ! grep -q "$marker" "$unit" && [[ ! -d $state/backup ]]; then
  echo "install.sh: backing up your existing brewbase-orders installation to $state/backup"
  mkdir -p "$state/backup"
  for p in "$unit" "$dropdir" /opt/brewbase /etc/brewbase; do
    [[ -e $p ]] && cp -a --parents "$p" "$state/backup/"
  done
fi

stop_everything
if ! id brewbase >/dev/null 2>&1; then
  useradd --system --home-dir /nonexistent --no-create-home --shell /usr/sbin/nologin brewbase
  touch "$state/created-user"
fi

install -d -o root -g root -m 0755 /opt/brewbase
install -o root -g root -m 0755 "$here/orders_api.py" /opt/brewbase/orders_api.py
install -d -o root -g brewbase -m 0750 /etc/brewbase
rm -f /etc/brewbase/orders.env.old
install -o root -g brewbase -m 0640 "$here/orders.env" /etc/brewbase/orders.env
install -d -o brewbase -g brewbase -m 0750 /var/log/brewbase
sed "1s/.*/# brewbase-orders.service - $marker/" "$here/brewbase-orders.service" > "$unit"
chmod 0644 "$unit"
rm -rf "$dropdir"
install -d -m 0755 "$dropdir"
install -m 0644 "$here/10-port.conf" "$dropdir/10-port.conf"

systemctl daemon-reload
systemctl enable --now brewbase-orders.service >/dev/null 2>&1
for _ in $(seq 50); do
  curl -fsS --max-time 2 http://127.0.0.1:3000/healthz >/dev/null 2>&1 && break
  sleep 0.2
done
if curl -fsS --max-time 2 http://127.0.0.1:3000/healthz; then
  echo "install.sh: brewbase-orders is installed and healthy on 127.0.0.1:3000"
else
  echo "install.sh: brewbase-orders did not become healthy; see: journalctl -u brewbase-orders -n 20" >&2
  exit 1
fi
