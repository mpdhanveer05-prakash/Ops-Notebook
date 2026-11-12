#!/usr/bin/env bash
# C02-LAB15 check: vg_data spans both disks, lv_logs uses all of it, the filesystem grew, the writer never failed.
#   bash check.sh            check your work        bash check.sh --cleaned   confirm cleanup
# Needs root for LVM commands: re-runs itself with sudo. Exits 0 only if everything passes.
set -euo pipefail
[[ $EUID -eq 0 ]] || exec sudo bash "$0" "$@"

state=/var/lib/c02-lab15
mnt=/var/log/brewbase
err=/var/tmp/c02-lab15-writer.err
fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }
num() { tr -d ' ' <<< "$1"; }

if [[ ${1:-} == --cleaned ]]; then
  vgs vg_data >/dev/null 2>&1 && fail "vg_data still exists" || pass "vg_data is gone"
  mountpoint -q "$mnt" && fail "$mnt is still mounted" || pass "$mnt is not mounted"
  grep -q 'vg_data-lv_logs' /etc/fstab && fail "/etc/fstab still mounts lv_logs" || pass "/etc/fstab is clean"
  systemctl is-active --quiet lab15-writer && fail "lab15-writer is still running" || pass "writer stopped"
  [[ -e $state ]] && fail "$state still exists" || pass "lab state removed"
  exit $((fails > 0))
fi

[[ -f $state/disks ]] || { echo "FAIL run setup.sh first"; exit 1; }
read -r d1 d2 < "$state/disks"

if vgs vg_data >/dev/null 2>&1; then
  pass "volume group vg_data exists"
  pvs_in=$(pvs --noheadings -o pv_name,vg_name | awk '$2 == "vg_data" {print $1}' | sort | tr '\n' ' ')
  [[ $pvs_in == "$(printf '%s\n' "$d1" "$d2" | sort | tr '\n' ' ')" ]] && pass "vg_data has both disks as PVs ($pvs_in)" \
    || fail "vg_data PVs are '$pvs_in', expected $d1 and $d2"
  free=$(num "$(vgs --noheadings -o vg_free_count vg_data)")
  [[ $free == 0 ]] && pass "no free extents left in vg_data: lv_logs uses all of it" || fail "vg_data still has $free free extents"
else
  fail "volume group vg_data does not exist"
fi

if lvs vg_data/lv_logs >/dev/null 2>&1; then
  lv_bytes=$(num "$(lvs --noheadings --units b --nosuffix -o lv_size vg_data/lv_logs)")
  vg_bytes=$(num "$(vgs --noheadings --units b --nosuffix -o vg_size vg_data)")
  (( lv_bytes == vg_bytes )) && pass "lv_logs is $((lv_bytes / 1048576)) MiB, the whole VG" || fail "lv_logs is smaller than the VG"
else
  fail "logical volume vg_data/lv_logs does not exist"; lv_bytes=0
fi

src=$(findmnt -no SOURCE "$mnt" 2>/dev/null || true)
if [[ $src == /dev/mapper/vg_data-lv_logs ]]; then
  pass "$mnt is mounted from lv_logs"
  fs_bytes=$(df -B1 --output=size "$mnt" | tail -n1 | tr -d ' ')
  (( fs_bytes * 100 >= lv_bytes * 90 )) && pass "the filesystem grew with the volume ($((fs_bytes / 1048576)) MiB)" \
    || fail "filesystem is $((fs_bytes / 1048576)) MiB but the LV is $((lv_bytes / 1048576)) MiB: was it resized (-r)?"
  use=$(df --output=pcent "$mnt" | tail -n1 | tr -dc 0-9)
  (( use < 80 )) && pass "$mnt is ${use}% used" || fail "$mnt is still ${use}% used"
else
  fail "$mnt is not mounted from /dev/mapper/vg_data-lv_logs (found '${src:-nothing}')"
fi
grep -Eq "^[^#]*[[:space:]]$mnt[[:space:]].*nofail" /etc/fstab && pass "fstab mounts $mnt at boot with nofail" \
  || fail "no fstab entry with nofail for $mnt"

systemctl is-active --quiet lab15-writer && pass "the writer is still running" || fail "lab15-writer is not running"
if [[ -s $err ]]; then fail "the writer recorded errors:"; head -n 5 "$err"; else pass "the writer recorded no write errors"; fi
if [[ -f $mnt/writer.log ]]; then
  last=$(tail -n1 "$mnt/writer.log" | cut -d' ' -f1)
  age=$(( $(date +%s) - $(date -d "$last" +%s 2>/dev/null || echo 0) ))
  (( age <= 10 )) && pass "writer.log was written ${age}s ago" || fail "writer.log last written ${age}s ago"
fi

if vgs ubuntu-vg >/dev/null 2>&1; then
  free=$(num "$(vgs --noheadings -o vg_free_count ubuntu-vg)")
  [[ $free == 0 ]] && pass "ubuntu-vg has no unused extents (root LV claimed the space)" || fail "ubuntu-vg still has $free free extents"
fi

if ((fails == 0)); then echo "All checks passed."; else echo "$fails check(s) failed."; fi
exit $((fails > 0))
