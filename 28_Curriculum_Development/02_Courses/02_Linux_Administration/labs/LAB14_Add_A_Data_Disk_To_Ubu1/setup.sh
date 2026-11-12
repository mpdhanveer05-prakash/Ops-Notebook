#!/usr/bin/env bash
# C02-LAB14 setup: choose the disk you will partition and make sure the shared directory exists.
# Ubuntu 24.04 (ubu1) or Rocky Linux 9. Needs root: re-runs itself with sudo. Safe to run again.
#   LAB14_DISK=/dev/sdb bash setup.sh   use the empty 5 GB disk you attached in the hypervisor (the real lab)
#   bash setup.sh                       rehearsal (and CI): a 1 GiB file attached as a loop-device disk
set -euo pipefail
[[ $EUID -eq 0 ]] || exec sudo env LAB14_DISK="${LAB14_DISK:-}" bash "$0" "$@"

state=/var/lib/c02-lab14
shared=/srv/brewbase-shared
mkdir -p "$state"

need() { command -v "$1" >/dev/null || missing+=("$2"); }
missing=()
need parted parted; need mkfs.xfs xfsprogs; need findmnt util-linux
if ((${#missing[@]})); then
  if command -v apt-get >/dev/null; then DEBIAN_FRONTEND=noninteractive apt-get install -y -q "${missing[@]}"
  else dnf install -y -q "${missing[@]}"; fi
fi

if [[ -f $state/disk ]]; then
  echo "setup: already prepared; your disk is $(cat "$state/disk")"
else
  if [[ -n ${LAB14_DISK:-} ]]; then
    disk=$LAB14_DISK
    [[ -b $disk ]] || { echo "setup: $disk is not a block device (see lsblk)" >&2; exit 1; }
    if [[ $(lsblk -nro NAME "$disk" | wc -l) -ne 1 ]] || [[ -n $(blkid -p "$disk" 2>/dev/null) ]]; then
      echo "setup: $disk is not empty (it has partitions or a signature). Refusing to touch it." >&2
      lsblk -f "$disk" >&2; exit 1
    fi
    echo real > "$state/mode"
  else
    truncate -s 1G "$state/disk.img"
    disk=$(losetup --find --show --partscan "$state/disk.img")
    echo loop > "$state/mode"
  fi
  echo "$disk" > "$state/disk"
fi

if [[ ! -d $shared ]]; then
  echo "setup: $shared (C02-LAB07) not found; creating a small stand-in"
  getent group ops >/dev/null || { groupadd ops; touch "$state/created-group"; }
  install -d -o root -g ops -m 2770 "$shared"
  printf 'Opening checklist\n' > "$shared/opening-checklist.txt"
  printf 'Supplier contacts\n' > "$shared/suppliers.txt"
  chgrp ops "$shared"/*.txt; chmod 660 "$shared"/*.txt
  touch "$state/created-shared"
fi
# Record what the shared directory looks like now, so check.sh can prove nothing changed in the move.
(cd "$shared" && find . \( -type d -printf '%P|%u|%g|%m|dir\n' \) -o -printf '%P|%u|%g|%m|%s\n' | sort) > "$state/manifest"

echo "setup: ready. Disk to use: $(cat "$state/disk")  ($(cat "$state/mode") mode)"
lsblk -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINTS "$(cat "$state/disk")"
echo "Shared directory to move: $shared ($(wc -l < "$state/manifest") entries recorded)"
