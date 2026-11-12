# shellcheck shell=bash disable=SC2034
# C02-LAB23 Part A shared settings. Part A is an offline repair rehearsal: rocky1's root filesystem is simulated
# by an ext4 image file that you mount and repair from another Linux system, exactly as you would from rescue
# media or from the rd.break shell. Nothing touches the real bootloader, /etc/fstab or default target of the
# machine you run it on.
WORK="$HOME/lab23"
IMG="$WORK/rocky1-root.img"
MNT=/mnt/rocky1-root
ADMIN=asha        # the admin account inside the image

as_root() { if ((EUID == 0)); then "$@"; else sudo "$@"; fi; }

# Is the image attached to a loop device (mounted somewhere)?
img_attached() { [[ -n $(as_root losetup -j "$IMG" 2>/dev/null) ]]; }

# check_fstab ROOT: print one "OK|BAD <reason>" line per active fstab entry of the filesystem tree at ROOT,
# comparing each source with the devices listed in ROOT/root/evidence/blkid.txt (what rocky1 really has).
check_fstab() {
  local root=$1 src mp fstype opts
  while read -r src mp fstype opts _; do
    [[ -z $src || $src == \#* ]] && continue
    local present=no
    case $src in
      UUID=*) grep -q "UUID=\"${src#UUID=}\"" "$root/root/evidence/blkid.txt" && present=yes ;;
      /dev/*) grep -q "^${src}:" "$root/root/evidence/blkid.txt" && present=yes ;;
    esac
    if [[ $present == yes ]]; then
      echo "OK $mp ($src present)"
    elif [[ ,$opts, == *,nofail,* ]]; then
      echo "OK $mp ($src absent, but nofail)"
    else
      echo "BAD $mp: $src does not exist on rocky1 and the entry has no nofail"
    fi
  done <"$root/etc/fstab"
}
