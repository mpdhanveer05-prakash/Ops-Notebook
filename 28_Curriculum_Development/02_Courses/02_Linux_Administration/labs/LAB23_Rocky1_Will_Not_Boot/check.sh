#!/usr/bin/env bash
# C02-LAB23 Part A check: would rocky1 boot normally from this repaired root filesystem image?
#   bash check.sh            (uses sudo to mount the image read-only in a temporary directory)
#   bash check.sh --cleaned  confirm cleanup.sh removed everything
# The image must be unmounted first, as it would be before a real reboot.
# shellcheck disable=SC2015  # pass and fail always return 0
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=files/lab23_common.sh
source "$here/files/lab23_common.sh"
fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }

if [[ ${1:-} == --cleaned ]]; then
  [[ -e $WORK ]] && fail "$WORK still exists" || pass "$WORK is gone"
  mountpoint -q "$MNT" 2>/dev/null && fail "$MNT is still a mount point" || pass "$MNT is not mounted"
  [[ -d $MNT ]] && fail "$MNT still exists" || pass "$MNT is gone"
  exit $((fails > 0))
fi

[[ -f $IMG ]] || { echo "FAIL $IMG not found (run setup.sh)"; exit 1; }
if img_attached; then echo "FAIL the image is still mounted: sudo umount $MNT (always unmount before a reboot)"; exit 1; fi

tmp=$(mktemp -d)
trap 'as_root umount "$tmp" 2>/dev/null || true; rmdir "$tmp"' EXIT
as_root mount -o loop,ro "$IMG" "$tmp"

# 1 fstab: nothing that waits for a missing disk
bad=$(check_fstab "$tmp" | grep '^BAD' || true)
[[ -z $bad ]] && pass "fstab: every active entry exists on rocky1 or has nofail" || fail "fstab: ${bad#BAD }"
grep -Eq '^[^#].*[[:space:]]/[[:space:]]+xfs' "$tmp/etc/fstab" && pass "fstab: root filesystem entry still present" \
                                                               || fail "fstab: the entry for / is missing or commented out"

# 2 default target resolves to multi-user.target inside the image
link=$(readlink "$tmp/etc/systemd/system/default.target" 2>/dev/null || true)
if [[ $(basename "${link:-x}") == multi-user.target && -f $tmp$link ]]; then
  pass "default target: default.target -> $link"
else
  fail "default target: default.target -> '${link:-missing}' (must point to an existing multi-user.target)"
fi

# 3 admin rights
members=$(sed -n 's/^wheel:[^:]*:[^:]*://p' "$tmp/etc/group")
[[ ,$members, == *,"$ADMIN",* ]] && pass "admin: $ADMIN is in wheel" || fail "admin: wheel members are '$members' ($ADMIN missing)"
grep -q "^$ADMIN:" "$tmp/etc/passwd" && pass "admin: account $ADMIN still exists" || fail "admin: account $ADMIN is gone"

# 4 SELinux relabel requested after offline edits
[[ -e $tmp/.autorelabel ]] && pass "selinux: /.autorelabel requests a relabel at next boot" \
                           || fail "selinux: no /.autorelabel (files edited outside SELinux would keep wrong labels)"

if ((fails == 0)); then echo "All checks passed. Now do Part B on the real rocky1."; else echo "$fails check(s) failed."; fi
exit $((fails > 0))
