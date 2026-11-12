#!/usr/bin/env bash
# C02-LAB17 cleanup: stop and remove the tracer, unmount the lab's cache (and safe-mode log) filesystems, remove
# brewbase-orders as installed by the lab (restoring your own earlier installation if one was backed up), and
# remove the prevention files the lab created. Needs root. Verify: bash check.sh --cleaned
set -euo pipefail
[[ $EUID -eq 0 ]] || exec sudo bash "$0" "$@"

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
state=/var/lib/c02-lab17
systemctl disable --now brewbase-tracer.service 2>/dev/null || true
systemctl stop brewbase-orders.service 2>/dev/null || true
rm -f /etc/systemd/system/brewbase-tracer.service /opt/brewbase/tracer.py
mountpoint -q /var/cache/brewbase && umount /var/cache/brewbase
mountpoint -q /var/log/brewbase && umount /var/log/brewbase
rmdir /var/cache/brewbase 2>/dev/null || true
rm -f /etc/logrotate.d/brewbase /etc/tmpfiles.d/brewbase-cache.conf
if [[ -d /var/lib/c02-orders-lab ]]; then bash "$here/files/install.sh" --remove; fi
rm -rf "$state"
systemctl daemon-reload
echo "cleanup: done"
