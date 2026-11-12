#!/usr/bin/env bash
# C02-LAB15 cleanup: stop the writer, put earlier /var/log/brewbase contents back, remove lv_logs and vg_data,
# remove the fstab line, and detach the rehearsal disks. On real disks the LVM labels are removed (pvremove).
# The space claimed in ubuntu-vg stays claimed (filesystems are not shrunk). Verify: bash check.sh --cleaned
set -euo pipefail
[[ $EUID -eq 0 ]] || exec sudo bash "$0" "$@"

state=/var/lib/c02-lab15
mnt=/var/log/brewbase
[[ -d $state ]] || { echo "cleanup: nothing to do"; exit 0; }
read -r d1 d2 < "$state/disks" || true

systemctl stop lab15-writer 2>/dev/null || true
systemctl reset-failed lab15-writer 2>/dev/null || true
if mountpoint -q "$mnt"; then umount "$mnt"; fi
if [[ -d $state/old-logs ]]; then cp -a "$state/old-logs/." "$mnt/" 2>/dev/null || true; fi
sed -i '/# c02-lab15 log volume/d; \#^/dev/mapper/vg_data-lv_logs[[:space:]]#d' /etc/fstab
systemctl daemon-reload
if vgs vg_data >/dev/null 2>&1; then
  lvremove -y vg_data/lv_logs 2>/dev/null || true
  vgremove -y vg_data
fi
for d in $d1 $d2; do pvremove -y "$d" 2>/dev/null || true; done
if [[ $(cat "$state/mode" 2>/dev/null) == loop ]]; then
  for d in $d1 $d2; do losetup -d "$d" 2>/dev/null || true; done
fi
rm -rf "$state" /var/tmp/c02-lab15-writer.err
echo "cleanup: done"
