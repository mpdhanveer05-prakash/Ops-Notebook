#!/usr/bin/env bash
# C02-LAB16 reference solution: a 1 GiB swap file, vm.swappiness=10, and the memory-eater run twice:
# once inside a systemd MemoryMax limit (the cgroup OOM killer ends it) and, on a lab VM only, once without a
# limit (the whole-system OOM killer ends it). Writes a short report. Needs root. Run setup.sh first.
#   LAB16_GLOBAL=no bash solution.sh   skip the unlimited run (always skipped when CI=true)
set -euo pipefail
[[ $EUID -eq 0 ]] || exec sudo env CI="${CI:-false}" LAB16_GLOBAL="${LAB16_GLOBAL:-yes}" bash "$0" "$@"

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
state=/var/lib/c02-lab16
report=$state/report.txt
eater="$here/files/eater.py"

echo "== 1. A 1 GiB swap file"
if ! swapon --show=NAME --noheadings | grep -qx /swapfile-lab16; then
  fallocate -l 1G /swapfile-lab16
  chmod 600 /swapfile-lab16
  mkswap -L lab16swap /swapfile-lab16 >/dev/null
  if ! swapon /swapfile-lab16 2>/dev/null; then          # some filesystems reject fallocated swap files
    echo "swapon refused the fallocated file; recreating it with dd"
    rm -f /swapfile-lab16
    dd if=/dev/zero of=/swapfile-lab16 bs=1M count=1024 status=none
    chmod 600 /swapfile-lab16; mkswap -L lab16swap /swapfile-lab16 >/dev/null; swapon /swapfile-lab16
  fi
  echo c02-lab16 >> "$state/created"
fi
grep -q '^/swapfile-lab16 ' /etc/fstab || echo '/swapfile-lab16 none swap sw 0 0' >> /etc/fstab
swapon --show

echo "== 2. vm.swappiness=10, persistently"
echo 'vm.swappiness = 10' > /etc/sysctl.d/99-c02-swappiness.conf
sysctl -p /etc/sysctl.d/99-c02-swappiness.conf

echo "== 3. Eater inside a 200 MiB limit with no swap allowed"
systemctl reset-failed lab16-limited.service 2>/dev/null || true
vmstat 1 3 > "$state/vmstat-before.txt"
systemd-run --wait --unit=lab16-limited -p MemoryMax=200M -p MemorySwapMax=0 \
  /usr/bin/python3 "$eater" --target 600 --interval 0.2 --hold 5 || true
limited=$(systemctl show lab16-limited.service -P Result)
echo "lab16-limited result: $limited"

global=skipped
if [[ ${CI:-false} != true && ${LAB16_GLOBAL:-yes} == yes ]]; then
  echo "== 4. Eater with no limit (lab VM only): watch free/vmstat in another terminal"
  systemctl reset-failed lab16-unlimited.service 2>/dev/null || true
  total=$(( ( $(awk '/MemTotal/ {print $2}' /proc/meminfo) + $(awk '/SwapTotal/ {print $2}' /proc/meminfo) ) / 1024 + 512 ))
  systemd-run --wait --unit=lab16-unlimited /usr/bin/python3 "$eater" --target "$total" --interval 0.2 --hold 5 || true
  global=$(systemctl show lab16-unlimited.service -P Result)
  echo "lab16-unlimited result: $global"
fi

echo "== 5. Evidence and report"
since="@$(cat "$state/started")"
{
  echo "C02-LAB16 report, $(date -Is), $(hostname)"
  echo "Swap: $(swapon --show --noheadings | tr -s ' ' | tr '\n' ';')"
  echo "vm.swappiness: $(sysctl -n vm.swappiness)"
  echo "Limited run (MemoryMax=200M, MemorySwapMax=0): Result=$limited"
  echo "Unlimited run: Result=$global"
  echo "Kernel OOM lines since setup:"
  journalctl -k --since "$since" --no-pager -o short | grep -E 'invoked oom-killer|Killed process|out of memory' || echo "  (none)"
  echo "systemd lines:"
  journalctl --since "$since" --no-pager -u lab16-limited -u lab16-unlimited | grep -Ei 'oom|result' || true
} | tee "$report"
