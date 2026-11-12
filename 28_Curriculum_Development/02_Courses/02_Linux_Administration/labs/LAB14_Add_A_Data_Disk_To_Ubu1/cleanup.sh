#!/usr/bin/env bash
# C02-LAB14 cleanup: move the shared directory back, unmount, remove the fstab entry, detach the rehearsal disk.
# On a REAL disk the filesystem is left on the disk unless LAB14_WIPE=yes (later labs may reuse the disk).
# Do not run it on ubu1 if you want to keep the data disk mounted. Verify: bash check.sh --cleaned
set -euo pipefail
[[ $EUID -eq 0 ]] || exec sudo env LAB14_WIPE="${LAB14_WIPE:-}" bash "$0" "$@"

state=/var/lib/c02-lab14
mnt=/srv/brewbase-data
shared=/srv/brewbase-shared
[[ -d $state ]] || { echo "cleanup: nothing to do"; exit 0; }
disk=$(cat "$state/disk" 2>/dev/null || true)
mode=$(cat "$state/mode" 2>/dev/null || true)

if [[ -L $shared ]]; then
  rm "$shared"
  if [[ -d $mnt/shared ]]; then cp -a "$mnt/shared" "$shared"; fi
fi
if [[ -f $state/created-shared ]]; then rm -rf "$shared"; fi
if [[ -f $state/created-group ]] && getent group ops >/dev/null; then groupdel ops; fi

mountpoint -q "$mnt" && umount "$mnt"
sed -i '/# c02-lab14 data disk/d' /etc/fstab
sed -i '\#^[^#].*[[:space:]]/srv/brewbase-data[[:space:]]#d' /etc/fstab
rm -f /etc/fstab.bak-lab14
systemctl daemon-reload
rmdir "$mnt" 2>/dev/null || true

if [[ $mode == loop ]]; then
  losetup -d "$disk" 2>/dev/null || true
elif [[ $mode == real && ${LAB14_WIPE:-} == yes ]]; then
  wipefs -a "$disk"
fi
rm -rf "$state"
echo "cleanup: done"
