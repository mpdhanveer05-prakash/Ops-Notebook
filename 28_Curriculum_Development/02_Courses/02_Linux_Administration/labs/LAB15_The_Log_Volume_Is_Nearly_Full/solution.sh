#!/usr/bin/env bash
# C02-LAB15 reference solution: vg_data/lv_logs on the first disk, mounted at /var/log/brewbase, filled to 95%
# while a writer runs, grown online from free extents, then grown again after vgextend with the second disk.
# Finally claims the free space in ubuntu-vg when it exists (ubu1). Needs root. Run setup.sh first.
set -euo pipefail
[[ $EUID -eq 0 ]] || exec sudo bash "$0" "$@"

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
state=/var/lib/c02-lab15
mnt=/var/log/brewbase
read -r d1 d2 < "$state/disks"
show() { df -h "$mnt" | tail -n1; lvs -o lv_name,vg_name,lv_size vg_data/lv_logs; }

echo "== 1. PV, VG and LV on the first disk"
vgs vg_data >/dev/null 2>&1 || { pvcreate -y "$d1"; vgcreate vg_data "$d1"; }
lvs vg_data/lv_logs >/dev/null 2>&1 || lvcreate -y -n lv_logs -l 60%VG vg_data
pvs; vgs vg_data; lvs vg_data

echo "== 2. ext4 filesystem, mounted at $mnt by its stable LVM name, persisted with nofail"
[[ $(blkid -s TYPE -o value /dev/vg_data/lv_logs || true) == ext4 ]] || mkfs.ext4 -q -L brewbase-logs /dev/vg_data/lv_logs
if ! mountpoint -q "$mnt"; then
  mkdir -p "$mnt" "$state/old-logs"
  if [[ -n $(ls -A "$mnt") ]]; then cp -a "$mnt/." "$state/old-logs/"; fi   # keep earlier logs
  mount /dev/vg_data/lv_logs "$mnt"
  cp -a "$state/old-logs/." "$mnt/"
fi
grep -q '^/dev/mapper/vg_data-lv_logs ' /etc/fstab || \
  printf '# c02-lab15 log volume\n/dev/mapper/vg_data-lv_logs %s ext4 defaults,nofail 0 2\n' "$mnt" >> /etc/fstab
systemctl daemon-reload
findmnt "$mnt"

echo "== 3. Start the writer and fill the volume to 95%"
: > /var/tmp/c02-lab15-writer.err
systemctl is-active --quiet lab15-writer || \
  systemd-run --quiet --unit=lab15-writer /usr/bin/bash "$here/files/writer.sh" "$mnt"
sleep 1
bash "$here/files/fill.sh" "$mnt" 95

echo "== 4. Grow online, first from the free extents in vg_data"
vgs -o vg_name,vg_size,vg_free vg_data
if (( $(vgs --noheadings -o vg_free_count vg_data) > 0 )); then lvextend -r -l +100%FREE vg_data/lv_logs; fi
show

echo "== 5. Add the second disk to the volume group, then grow again"
pvs "$d2" >/dev/null 2>&1 || pvcreate -y "$d2"
[[ $(pvs --noheadings -o vg_name "$d2" | tr -d ' ') == vg_data ]] || vgextend vg_data "$d2"
if (( $(vgs --noheadings -o vg_free_count vg_data) > 0 )); then lvextend -r -l +100%FREE vg_data/lv_logs; fi
pvs; show

echo "== 6. Claim the unused space in ubuntu-vg (ubu1 only)"
if vgs ubuntu-vg >/dev/null 2>&1; then
  vgs -o vg_name,vg_size,vg_free ubuntu-vg
  if (( $(vgs --noheadings -o vg_free_count ubuntu-vg) > 0 )); then
    lvextend -r -l +100%FREE ubuntu-vg/ubuntu-lv
  fi
  df -h /
else
  echo "no ubuntu-vg on this machine (CI runner or Rocky): step skipped"
fi

echo "== 7. The writer never stopped"
systemctl is-active lab15-writer
tail -n 2 "$mnt/writer.log"
echo "errors recorded: $(wc -l < /var/tmp/c02-lab15-writer.err)"
