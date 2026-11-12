#!/usr/bin/env bash
# C02-LAB23 Part A reference solution: repair rocky1's root filesystem image offline, the way you would from the
# rd.break shell (after 'chroot /sysroot') or from rescue media. Uses sudo for mount/umount and the edits.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=files/lab23_common.sh
source "$here/files/lab23_common.sh"
[[ -f $IMG ]] || { echo "ERROR: run setup.sh first" >&2; exit 1; }

echo "== mount the root filesystem"
as_root mkdir -p "$MNT"
img_attached || as_root mount -o loop "$IMG" "$MNT"
cat "$MNT/root/evidence/boot-messages.txt"

echo "== 1 fstab: compare every entry with the devices rocky1 really has (blkid.txt)"
check_fstab "$MNT"
as_root cp -p "$MNT/etc/fstab" "$MNT/etc/fstab.before-lab23"           # copy before edit
while read -r verdict mp _; do
  [[ $verdict == BAD ]] || continue
  mp=${mp%:}
  echo "   commenting out the entry for $mp (the disk is gone; re-add it with nofail when it returns)"
  as_root sed -i -E "s|^([^#][^[:space:]]*[[:space:]]+${mp}[[:space:]].*)$|# disabled during OPS-3402, disk missing: \\1|" "$MNT/etc/fstab"
done < <(check_fstab "$MNT")
check_fstab "$MNT"

echo "== 2 default target: where does the link point?"
ls -l "$MNT/etc/systemd/system/default.target"
as_root ln -sfn /usr/lib/systemd/system/multi-user.target "$MNT/etc/systemd/system/default.target"
ls -l "$MNT/etc/systemd/system/default.target"

echo "== 3 admin rights: put $ADMIN back into wheel"
grep '^wheel:' "$MNT/etc/group"
as_root sed -i -E "s/^(wheel:x:10:)$/\\1$ADMIN/" "$MNT/etc/group"
grep '^wheel:' "$MNT/etc/group"

echo "== 4 SELinux: files were edited without SELinux labels; relabel at next boot"
as_root touch "$MNT/.autorelabel"

echo "== unmount before 'rebooting'"
as_root umount "$MNT"
