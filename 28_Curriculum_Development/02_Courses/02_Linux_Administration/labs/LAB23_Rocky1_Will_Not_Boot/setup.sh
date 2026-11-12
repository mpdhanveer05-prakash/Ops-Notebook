#!/usr/bin/env bash
# C02-LAB23 Part A setup: build ~/lab23/rocky1-root.img, a small ext4 image that stands in for rocky1's root
# filesystem as you would see it from rescue media, with the three faults of Part B already in it:
#   an fstab entry for a disk that no longer exists (no nofail), default.target pointing at a misspelt unit,
#   and the admin account removed from wheel. Run as your normal user on ubu1 (Ubuntu) or any Linux with
#   e2fsprogs:  bash setup.sh      (no sudo needed here; mounting the image later needs sudo)
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=files/lab23_common.sh
source "$here/files/lab23_common.sh"
command -v mkfs.ext4 >/dev/null || { echo "ERROR: mkfs.ext4 missing (sudo apt install e2fsprogs)" >&2; exit 1; }
if img_attached; then echo "ERROR: $IMG is still mounted; unmount it first (sudo umount $MNT)" >&2; exit 1; fi

uuid() { cat /proc/sys/kernel/random/uuid; }
boot_uuid=$(uuid); pv_uuid=$(uuid); root_uuid=$(uuid); swap_uuid=$(uuid); gone_uuid=$(uuid)

rm -rf "$WORK"; mkdir -p "$WORK"
tree="$WORK/build"
mkdir -p "$tree"/{etc/systemd/system,usr/lib/systemd/system,root/evidence,srv/archive,boot,home/$ADMIN}

cat >"$tree/etc/fstab" <<EOF
#
# /etc/fstab
# Created by anaconda
#
/dev/mapper/rl-root     /                       xfs     defaults        0 0
UUID=$boot_uuid /boot                   xfs     defaults        0 0
/dev/mapper/rl-swap     none                    swap    defaults        0 0
UUID=$gone_uuid /srv/archive            xfs     defaults        0 0
EOF

for t in multi-user graphical rescue emergency; do
  printf '[Unit]\nDescription=%s target (C02-LAB23 image)\n' "$t" >"$tree/usr/lib/systemd/system/$t.target"
done
ln -s /usr/lib/systemd/system/multi-user.targt "$tree/etc/systemd/system/default.target"

cat >"$tree/etc/passwd" <<EOF
root:x:0:0:root:/root:/bin/bash
$ADMIN:x:1000:1000:Asha:/home/$ADMIN:/bin/bash
EOF
cat >"$tree/etc/group" <<EOF
root:x:0:
wheel:x:10:
$ADMIN:x:1000:
ops:x:1001:$ADMIN
EOF

cat >"$tree/root/evidence/blkid.txt" <<EOF
/dev/sda1: UUID="$boot_uuid" BLOCK_SIZE="512" TYPE="xfs" PARTUUID="00000001-01"
/dev/sda2: UUID="$pv_uuid" TYPE="LVM2_member" PARTUUID="00000001-02"
/dev/mapper/rl-root: UUID="$root_uuid" BLOCK_SIZE="512" TYPE="xfs"
/dev/mapper/rl-swap: UUID="$swap_uuid" TYPE="swap"
EOF
cat >"$tree/root/evidence/README.txt" <<'EOF'
Evidence copied from rocky1's console before this image was made:
  blkid.txt          what 'blkid' printed: the block devices rocky1 really has
  boot-messages.txt  the last lines on the console during the failed boot (shortened)
EOF
esc=${gone_uuid//-/'\x2d'}   # systemd escapes '-' in unit names as \x2d
cat >"$tree/root/evidence/boot-messages.txt" <<EOF
[ TIME ] Timed out waiting for device dev-disk-by\x2duuid-${esc}.device - /dev/disk/by-uuid/$gone_uuid.
[DEPEND] Dependency failed for srv-archive.mount - /srv/archive.
[DEPEND] Dependency failed for local-fs.target - Local File Systems.
You are in emergency mode. After logging in, type "journalctl -xb" to view
system logs, "systemctl reboot" to reboot, "systemctl default" or "exit"
to boot into default mode.
Give root password for maintenance
(or press Control-D to continue):
EOF

mkfs.ext4 -q -F -L rocky1-root -d "$tree" "$IMG" 16M
rm -rf "$tree"
cat <<EOF

=== Ticket OPS-3402 =============================================================
"rocky1 stopped at an emergency prompt after last night's maintenance and nobody
 knows the root password. Asha's sudo is gone too. We have attached rocky1's root
 filesystem to this rescue machine as $IMG.
 Make it bootable to multi-user.target with Asha's admin rights restored."
=================================================================================
Mount it:   sudo mkdir -p $MNT && sudo mount -o loop $IMG $MNT
Evidence:   $MNT/root/evidence/
When done:  sudo umount $MNT   and then   bash check.sh
EOF
