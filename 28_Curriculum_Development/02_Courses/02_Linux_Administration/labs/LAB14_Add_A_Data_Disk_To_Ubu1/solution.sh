#!/usr/bin/env bash
# C02-LAB14 reference solution: GPT partition, XFS, mount by UUID with nofail, move the shared directory.
# Ubuntu 24.04 or Rocky Linux 9. Needs root: re-runs itself with sudo. Run setup.sh first.
set -euo pipefail
[[ $EUID -eq 0 ]] || exec sudo bash "$0" "$@"

state=/var/lib/c02-lab14
disk=$(cat "$state/disk")
mnt=/srv/brewbase-data
shared=/srv/brewbase-shared

echo "== 1. Identify the new disk"
lsblk -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINTS "$disk"

echo "== 2. GPT label and one partition using the whole disk (1 MiB aligned)"
if [[ $(lsblk -nro TYPE "$disk" | grep -c part) -eq 0 ]]; then
  parted -s "$disk" mklabel gpt mkpart brewbase-data xfs 1MiB 100%
  udevadm settle
fi
part=$(lsblk -lnpo NAME,TYPE "$disk" | awk '$2 == "part" {print $1; exit}')
parted -s "$disk" unit MiB print

echo "== 3. XFS filesystem with a label"
[[ $(blkid -s TYPE -o value "$part" || true) == xfs ]] || mkfs.xfs -q -L brewbase-data "$part"
udevadm trigger --action=change "$part" 2>/dev/null || true   # refresh /dev/disk/by-uuid links
udevadm settle
uuid=$(blkid -s UUID -o value "$part")
echo "partition $part has UUID $uuid"

echo "== 4. Mount point and /etc/fstab entry by UUID, with nofail"
mkdir -p "$mnt"
if ! grep -q "^UUID=$uuid " /etc/fstab; then
  cp -a /etc/fstab "/etc/fstab.bak-lab14"
  printf '# c02-lab14 data disk\nUUID=%s %s xfs defaults,nofail 0 0\n' "$uuid" "$mnt" >> /etc/fstab
fi
systemctl daemon-reload
grep "UUID=$uuid" /etc/fstab > "$state/fstab-line"
findmnt --verify --tab-file "$state/fstab-line"
mountpoint -q "$mnt" || mount "$mnt"
findmnt "$mnt"

echo "== 5. Move the shared directory onto the data disk, keeping owners, modes and ACLs"
if [[ ! -L $shared ]]; then
  cp -a "$shared" "$mnt/shared"
  diff <(cd "$shared" && find . \( -type d -printf '%P|%u|%g|%m|dir\n' \) -o -printf '%P|%u|%g|%m|%s\n' | sort) \
       <(cd "$mnt/shared" && find . \( -type d -printf '%P|%u|%g|%m|dir\n' \) -o -printf '%P|%u|%g|%m|%s\n' | sort)
  rm -rf "$shared"
  ln -s "$mnt/shared" "$shared"
fi
command -v restorecon >/dev/null && restorecon -R "$mnt" || true
ls -ld "$shared" "$mnt/shared"
df -h "$mnt"; df -i "$mnt"
