#!/usr/bin/env bash
# Remove everything install.sh created (course C01, lesson L18). Usage: sudo bash uninstall.sh
# Also turns guest networking back on if break.sh turned it off. Safe to run more than once.
set -euo pipefail

data=/var/lib/brewbase-mini
img=/var/lib/brewbase-mini.img

[[ $EUID -eq 0 ]] || { echo "ERROR: run me with sudo: sudo bash $0" >&2; exit 1; }

if command -v nmcli >/dev/null 2>&1 && [[ $(nmcli networking 2>/dev/null) == disabled ]]; then
  nmcli networking on && echo "networking turned back on"
fi
systemctl disable --now brewbase-mini 2>/dev/null || true
rm -f /etc/systemd/system/brewbase-mini.service
mountpoint -q "$data" && umount "$data"
# delete the fstab line for the data disk and the comment line just above it
sed -i "\|^# brewbase-mini data disk|d; \|^$img |d" /etc/fstab
systemctl daemon-reload
rm -rf /opt/brewbase-mini /etc/brewbase-mini "$data" "$img" /root/brewbase-mini-faults.txt
id brewbase >/dev/null 2>&1 && userdel brewbase
getent group brewbase >/dev/null && groupdel brewbase
echo "brewbase-mini v2 removed"
