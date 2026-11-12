#!/usr/bin/env bash
# C02-LAB16 check: swap file active and persistent, swappiness set persistently, and the limited eater run was
# ended by the OOM killer with the evidence in the kernel log.
#   bash check.sh            check your work        bash check.sh --cleaned   confirm cleanup
# Needs root to read the kernel journal: re-runs itself with sudo. Exits 0 only if everything passes.
set -euo pipefail
[[ $EUID -eq 0 ]] || exec sudo bash "$0" "$@"

state=/var/lib/c02-lab16
fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }

if [[ ${1:-} == --cleaned ]]; then
  swapon --show=NAME --noheadings | grep -qx /swapfile-lab16 && fail "/swapfile-lab16 is still active" || pass "/swapfile-lab16 is not in use"
  [[ -e /swapfile-lab16 ]] && fail "/swapfile-lab16 still exists" || pass "/swapfile-lab16 is gone"
  grep -q '^/swapfile-lab16 ' /etc/fstab && fail "/etc/fstab still has /swapfile-lab16" || pass "/etc/fstab is clean"
  [[ -e /etc/sysctl.d/99-c02-swappiness.conf ]] && fail "sysctl drop-in still exists" || pass "sysctl drop-in is gone"
  [[ -e $state ]] && fail "$state still exists" || pass "lab state removed"
  exit $((fails > 0))
fi

[[ -f $state/started ]] || { echo "FAIL run setup.sh first"; exit 1; }

if swapon --show=NAME --noheadings | grep -qx /swapfile-lab16; then
  size=$(swapon --show=NAME,SIZE --bytes --noheadings | awk '$1 == "/swapfile-lab16" {print $2}')
  (( size >= 1000 * 1024 * 1024 )) && pass "/swapfile-lab16 is active ($((size / 1048576)) MiB)" || fail "/swapfile-lab16 is only $((size / 1048576)) MiB"
else
  fail "/swapfile-lab16 is not active (swapon --show)"
fi
[[ -f /swapfile-lab16 && $(stat -c %a /swapfile-lab16) == 600 ]] && pass "/swapfile-lab16 has mode 600" || fail "/swapfile-lab16 should have mode 600"
grep -Eq '^/swapfile-lab16[[:space:]]+none[[:space:]]+swap[[:space:]]' /etc/fstab && pass "/etc/fstab activates /swapfile-lab16 at boot" \
  || fail "/etc/fstab has no 'swapfile none swap' line"

cur=$(sysctl -n vm.swappiness)
[[ $cur == 10 ]] && pass "vm.swappiness is 10 now" || fail "vm.swappiness is $cur, expected 10"
grep -Eqs '^[[:space:]]*vm\.swappiness[[:space:]]*=[[:space:]]*10' /etc/sysctl.d/*.conf \
  && pass "vm.swappiness=10 is persisted in /etc/sysctl.d" || fail "no /etc/sysctl.d/*.conf sets vm.swappiness = 10"

res=$(systemctl show lab16-limited.service -P Result 2>/dev/null || true)
[[ $res == oom-kill ]] && pass "lab16-limited ended with Result=oom-kill" || fail "lab16-limited Result is '${res:-not run}'"
since="@$(cat "$state/started")"
if journalctl -k --since "$since" --no-pager | grep -q 'Memory cgroup out of memory'; then
  pass "the kernel log shows a memory-cgroup OOM kill"
else
  fail "no 'Memory cgroup out of memory' line in journalctl -k since setup"
fi

if ((fails == 0)); then echo "All checks passed. Add your observations (free, vmstat) to the report."; else echo "$fails check(s) failed."; fi
exit $((fails > 0))
