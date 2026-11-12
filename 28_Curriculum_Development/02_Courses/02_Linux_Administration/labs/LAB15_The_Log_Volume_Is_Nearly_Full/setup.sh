#!/usr/bin/env bash
# C02-LAB15 setup: choose the two empty disks for vg_data and install the LVM tools if missing.
# Ubuntu 24.04 (ubu1) or Rocky Linux 9. Needs root: re-runs itself with sudo. Safe to run again.
#   LAB15_DISKS="/dev/sdc /dev/sdd" bash setup.sh   two new, empty 5 GB disks attached in the hypervisor
#   bash setup.sh                                    rehearsal (and CI): two 1 GiB loop-device disks
set -euo pipefail
[[ $EUID -eq 0 ]] || exec sudo env LAB15_DISKS="${LAB15_DISKS:-}" bash "$0" "$@"

state=/var/lib/c02-lab15
mkdir -p "$state"
if ! command -v lvcreate >/dev/null || ! command -v mkfs.ext4 >/dev/null; then
  if command -v apt-get >/dev/null; then DEBIAN_FRONTEND=noninteractive apt-get install -y -q lvm2 e2fsprogs
  else dnf install -y -q lvm2 e2fsprogs; fi
fi

if [[ ! -f $state/disks ]]; then
  if [[ -n ${LAB15_DISKS:-} ]]; then
    read -r -a disks <<< "$LAB15_DISKS"
    [[ ${#disks[@]} -eq 2 ]] || { echo "setup: give exactly two disks" >&2; exit 1; }
    for d in "${disks[@]}"; do
      [[ -b $d ]] || { echo "setup: $d is not a block device" >&2; exit 1; }
      if [[ $(lsblk -nro NAME "$d" | wc -l) -ne 1 ]] || [[ -n $(blkid -p "$d" 2>/dev/null) ]]; then
        echo "setup: $d is not empty. Refusing to touch it." >&2; lsblk -f "$d" >&2; exit 1
      fi
    done
    echo real > "$state/mode"
  else
    disks=()
    for i in 1 2; do
      truncate -s 1G "$state/disk$i.img"
      disks+=("$(losetup --find --show "$state/disk$i.img")")
    done
    echo loop > "$state/mode"
  fi
  echo "${disks[*]}" > "$state/disks"
fi

read -r d1 d2 < "$state/disks"
echo "setup: ready ($(cat "$state/mode") mode). First disk for vg_data: $d1   Second disk (added later): $d2"
lsblk -o NAME,SIZE,TYPE,FSTYPE "$d1" "$d2"
if vgs ubuntu-vg >/dev/null 2>&1; then
  echo "ubuntu-vg found:"; vgs -o vg_name,vg_size,vg_free ubuntu-vg
fi
