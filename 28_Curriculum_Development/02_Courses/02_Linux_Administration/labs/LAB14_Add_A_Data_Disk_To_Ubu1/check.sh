#!/usr/bin/env bash
# C02-LAB14 check: GPT disk, XFS mounted at /srv/brewbase-data by UUID with nofail, shared directory moved intact.
#   bash check.sh            check your work (run again after the reboot)
#   bash check.sh --cleaned  confirm cleanup.sh removed the lab's changes
# Needs root to read the recorded state: re-runs itself with sudo. Exits 0 only if everything passes.
set -euo pipefail
[[ $EUID -eq 0 ]] || exec sudo bash "$0" "$@"

state=/var/lib/c02-lab14
mnt=/srv/brewbase-data
shared=/srv/brewbase-shared
fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }

if [[ ${1:-} == --cleaned ]]; then
  mountpoint -q "$mnt" 2>/dev/null && fail "$mnt is still mounted" || pass "$mnt is not mounted"
  grep -qE "c02-lab14|[[:space:]]$mnt[[:space:]]" /etc/fstab && fail "/etc/fstab still has the lab entry" || pass "/etc/fstab has no lab entry"
  [[ -L $shared ]] && fail "$shared is still a symlink to the data disk" || pass "$shared is not a symlink"
  [[ -e $state ]] && fail "$state still exists" || pass "lab state removed"
  exit $((fails > 0))
fi

[[ -f $state/disk ]] || { echo "FAIL run setup.sh first"; exit 1; }
disk=$(cat "$state/disk")

pt=$(blkid -p -s PTTYPE -o value "$disk" 2>/dev/null || true)
[[ $pt == gpt ]] && pass "$disk has a GPT partition table" || fail "$disk partition table is '${pt:-none}', expected gpt"

src=$(findmnt -no SOURCE "$mnt" 2>/dev/null || true)
fstype=$(findmnt -no FSTYPE "$mnt" 2>/dev/null || true)
if [[ -n $src ]]; then
  pass "$mnt is mounted from $src"
  [[ $fstype == xfs ]] && pass "$mnt is XFS" || fail "$mnt is '$fstype', expected xfs"
  [[ $(lsblk -no PKNAME "$src" 2>/dev/null | head -n1) == "$(basename "$disk")" ]] \
    && pass "$src is a partition of $disk" || fail "$src is not a partition of $disk"
else
  fail "$mnt is not mounted"
fi

line=$(grep -E "^[^#]+[[:space:]]$mnt[[:space:]]" /etc/fstab || true)
if [[ -z $line ]]; then
  fail "/etc/fstab has no entry for $mnt"
else
  [[ $line == UUID=* ]] && pass "fstab entry uses UUID=" || fail "fstab entry does not use UUID= ($line)"
  [[ $(awk '{print $4}' <<< "$line") == *nofail* ]] && pass "fstab entry has nofail" || fail "fstab entry lacks nofail"
  if [[ -n $src ]]; then
    [[ ${line%% *} == "UUID=$(blkid -s UUID -o value "$src")" ]] && pass "fstab UUID matches the mounted partition" \
      || fail "fstab UUID does not match the mounted partition"
  fi
  printf '%s\n' "$line" > "$state/check-line"
  if findmnt --verify --tab-file "$state/check-line" >/dev/null 2>&1; then pass "findmnt --verify accepts the entry"
  else fail "findmnt --verify reports a problem: $(findmnt --verify --tab-file "$state/check-line" 2>&1 | tr '\n' ' ')"; fi
fi

real=$(readlink -f "$shared")
[[ $real == "$mnt"/* ]] && pass "$shared now lives on the data disk ($real)" || fail "$shared resolves to $real, not inside $mnt"
if [[ -d $real ]]; then
  now=$(cd "$real" && find . \( -type d -printf '%P|%u|%g|%m|dir\n' \) -o -printf '%P|%u|%g|%m|%s\n' | sort)
  if [[ $now == "$(cat "$state/manifest")" ]]; then
    pass "all $(wc -l < "$state/manifest") entries kept their names, owners, groups, modes and sizes"
  else
    fail "the shared directory differs from before the move:"; diff <(echo "$now") "$state/manifest" | head -n 10 || true
  fi
fi

if ((fails == 0)); then echo "All checks passed. If this is the real disk: reboot, then run check.sh again."; else echo "$fails check(s) failed."; fi
exit $((fails > 0))
