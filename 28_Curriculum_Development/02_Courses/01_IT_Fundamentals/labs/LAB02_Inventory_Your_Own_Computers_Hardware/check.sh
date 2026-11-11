#!/usr/bin/env bash
# C01-LAB02 check (Linux host path).
# Compares inventory.txt with what this machine reports, and checks that
# vm-plan.txt obeys the sizing rules in README.md.
# Usage: ./check.sh            check the lab
#        ./check.sh --cleaned  check that cleanup.sh removed the lab folder
set -euo pipefail

LAB_DIR="${C01_LAB02_DIR:-$HOME/c01-lab02}"
INV="$LAB_DIR/inventory.txt"
PLAN="$LAB_DIR/vm-plan.txt"
fails=0

pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }

if [ "${1:-}" = "--cleaned" ]; then
  if [ -e "$LAB_DIR" ]; then fail "lab folder still exists: $LAB_DIR"; else pass "lab folder removed"; fi
  exit "$fails"
fi

# Read "key: value" from a file; empty if missing.
get() { sed -n "s/^$2:[[:space:]]*//p" "$1" | head -n 1; }
is_int() { case "$1" in ''|*[!0-9]*) return 1 ;; *) return 0 ;; esac; }

for f in "$INV" "$PLAN"; do
  if [ -f "$f" ]; then pass "file exists: $f"; else fail "file missing: $f"; fi
done
if [ "$fails" -ne 0 ]; then echo "Create both files first (see README.md)."; exit 1; fi

# ---------- inventory fields ----------
for key in cpu_model cpu_arch cpu_cores cpu_threads ram_total_mib disk_type disk_free_gib gpu network virtualisation; do
  if [ -n "$(get "$INV" "$key")" ]; then pass "inventory has $key"; else fail "inventory field $key is missing or empty"; fi
done

arch="$(uname -m)"
threads="$(nproc)"
mem_mib="$(awk '/^MemTotal:/ {print int($2 / 1024)}' /proc/meminfo)"
free_gib="$(df -P -k "$HOME" | awk 'NR == 2 {print int($4 / 1048576)}')"

inv_arch="$(get "$INV" cpu_arch)"
inv_threads="$(get "$INV" cpu_threads)"
inv_cores="$(get "$INV" cpu_cores)"
inv_ram="$(get "$INV" ram_total_mib)"
inv_free="$(get "$INV" disk_free_gib)"

if [ "$inv_arch" = "$arch" ]; then pass "cpu_arch matches uname -m ($arch)"; else fail "cpu_arch '$inv_arch' but uname -m says '$arch'"; fi
if [ "$inv_threads" = "$threads" ]; then pass "cpu_threads matches nproc ($threads)"; else fail "cpu_threads '$inv_threads' but nproc says $threads"; fi
if is_int "$inv_cores" && [ "$inv_cores" -ge 1 ] && [ "$inv_cores" -le "$threads" ]; then
  pass "cpu_cores ($inv_cores) is between 1 and the thread count"
else
  fail "cpu_cores '$inv_cores' should be a whole number from 1 to $threads (cores are never more than threads)"
fi
if is_int "$inv_ram" && [ $(( inv_ram * 100 )) -ge $(( mem_mib * 95 )) ] && [ $(( inv_ram * 100 )) -le $(( mem_mib * 105 )) ]; then
  pass "ram_total_mib within 5% of /proc/meminfo ($mem_mib MiB)"
else
  fail "ram_total_mib '$inv_ram' is not within 5% of $mem_mib MiB (did you use MiB, not GB or KiB?)"
fi
if is_int "$inv_free" && [ "$inv_free" -ge $(( free_gib - 5 )) ] && [ "$inv_free" -le $(( free_gib + 5 )) ]; then
  pass "disk_free_gib within 5 GiB of df ($free_gib GiB)"
else
  fail "disk_free_gib '$inv_free' is not within 5 GiB of the $free_gib GiB df reports for your home folder"
fi

# ---------- plan ----------
vcpus="$(get "$PLAN" vm_vcpus)"
vram="$(get "$PLAN" vm_ram_mib)"
vdisk="$(get "$PLAN" vm_disk_gib)"
iso="$(get "$PLAN" iso_arch)"
fallback="$(get "$PLAN" fallback)"
why="$(get "$PLAN" justification)"

ints_ok=yes
for pair in "vm_vcpus:$vcpus" "vm_ram_mib:$vram" "vm_disk_gib:$vdisk"; do
  if is_int "${pair#*:}"; then pass "plan ${pair%%:*} is a whole number"; else fail "plan ${pair%%:*} '${pair#*:}' is not a whole number"; ints_ok=no; fi
done
if [ "$ints_ok" = "no" ]; then echo "$fails check(s) failed. Fix the plan numbers and run check.sh again."; exit 1; fi

case "$arch" in
  x86_64) want_iso="amd64" ;;
  aarch64|arm64) want_iso="arm64" ;;
  *) want_iso="unknown" ;;
esac
if [ "$iso" = "$want_iso" ]; then pass "iso_arch $iso matches a $arch host"; else fail "iso_arch '$iso' should be '$want_iso' on a $arch host"; fi

if [ -n "$why" ] && [ "${#why}" -ge 20 ]; then pass "justification written"; else fail "justification missing or too short"; fi

half_ram=$(( mem_mib / 2 ))
leave_room=$(( mem_mib - 3584 ))
small_host=$(( leave_room < 4096 ? leave_room : 4096 ))
ram_max=$(( half_ram > small_host ? half_ram : small_host ))
host_ok=yes
if [ "$threads" -lt 4 ] || [ "$ram_max" -lt 4096 ] || [ "$free_gib" -lt 35 ]; then host_ok=no; fi

case "$fallback" in
  no)
    if [ "$host_ok" = "yes" ]; then pass "host meets the minimums for a desktop VM"; else fail "fallback is 'no' but this host is below a minimum (threads $threads, max VM RAM $ram_max MiB, free disk $free_gib GiB)"; fi
    if [ "$vcpus" -ge 2 ] && [ "$vcpus" -le $(( threads / 2 )) ]; then pass "vm_vcpus $vcpus is 2 or more and at most half of $threads threads"; else fail "vm_vcpus $vcpus must be from 2 to $(( threads / 2 ))"; fi
    if [ "$vram" -ge 4096 ] && [ "$vram" -le "$ram_max" ]; then pass "vm_ram_mib $vram is from 4096 to $ram_max"; else fail "vm_ram_mib $vram must be from 4096 to $ram_max on this host"; fi
    if [ "$vdisk" -ge 25 ] && [ "$vdisk" -le $(( free_gib - 10 )) ]; then pass "vm_disk_gib $vdisk is 25 or more and leaves 10 GiB free"; else fail "vm_disk_gib $vdisk must be from 25 to $(( free_gib - 10 ))"; fi
    ;;
  yes)
    if [ "$host_ok" = "no" ]; then pass "fallback is justified: the host is below at least one minimum"; else fail "fallback is 'yes' but this host meets every minimum; plan a normal VM"; fi
    if [ "$vcpus" -le "$threads" ] && [ "$vram" -le "$ram_max" ]; then pass "fallback VM fits within the host's limits"; else fail "fallback VM is too large for this host (at most $threads vCPUs and $ram_max MiB)"; fi
    ;;
  *)
    fail "fallback must be 'yes' or 'no', found '$fallback'"
    ;;
esac

if [ "$fails" -eq 0 ]; then
  echo "All checks passed."
else
  echo "$fails check(s) failed."
fi
exit $(( fails > 0 ? 1 : 0 ))
