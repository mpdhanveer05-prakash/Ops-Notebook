#!/usr/bin/env bash
# C02-LAB22 reference solution: enable sysstat collection, run the four workloads (30 s each), decide the limiting
# resource of each FROM THE SAR RECORDINGS, and write ~/lab22/answers.txt and ~/lab22/report.md.
# The thresholds below are the reasoning from C02-L22 section 4.8 written as code; they are deliberately simple.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
work="$HOME/lab22"
as_root() { if ((EUID == 0)); then "$@"; else sudo "$@"; fi; }
ge() { awk -v a="$1" -v b="$2" 'BEGIN { exit !(a + 0 >= b + 0) }'; }   # ge A B: true if A >= B (decimals)

echo "== enable background collection (sysstat timers)"
# Ubuntu: the timers do the collecting; ENABLED="true" in /etc/default/sysstat keeps the Debian wrapper in agreement.
[[ -f /etc/default/sysstat ]] && as_root sed -i 's/^ENABLED=.*/ENABLED="true"/' /etc/default/sysstat
as_root systemctl enable --now sysstat >/dev/null 2>&1 || true
as_root systemctl restart sysstat >/dev/null 2>&1 || true   # writes a start-up record into today's daily file
as_root systemctl enable --now sysstat-collect.timer sysstat-summary.timer >/dev/null 2>&1 || true
systemctl is-active sysstat-collect.timer || true

: >"$work/answers.txt"
{
  echo "# Resource report: which resource limits each workload ($(hostname), $(date -u +%Y-%m-%d))"
  echo
  echo "Host: $(nproc) CPUs, $(free -m | awk '/^Mem:/ {print $2}') MiB RAM, swap $(free -m | awk '/^Swap:/ {print $2}') MiB."
  echo "Data: sar recordings at 1-second intervals (~/lab22/Wn.sa), averages over each run."
  echo
  echo "| Workload | busy % (us+ni+sy) | iowait % | run queue | swap in+out pages/s | busiest disk %util | limiting resource |"
  echo "|---|---|---|---|---|---|---|"
} >"$work/report.md"

for w in W1 W2 W3 W4; do
  DURATION=30 bash "$here/files/workload.sh" "$w"
  declare -A m=()
  while IFS='=' read -r k v; do m[$k]=$v; done < <(bash "$here/files/sar_summary.sh" "$work/$w.sa")
  swap=$(awk -v a="${m[pswpin]:-0}" -v b="${m[pswpout]:-0}" 'BEGIN { printf "%.1f", a + b }')
  limits=()
  if ge "$swap" 100; then
    limits+=(memory)                                     # paging to swap: memory is short, disk load is a side effect
  else
    ge "${m[busy]:-0}" 70 && limits+=(cpu)
    { ge "${m[maxutil]:-0}" 50 || ge "${m[iowait]:-0}" 10; } && limits+=(disk)
  fi
  ((${#limits[@]})) || limits+=(none)
  answer=$(IFS=+; echo "${limits[*]}")
  echo "$w=$answer" >>"$work/answers.txt"
  echo "| $w | ${m[busy]} | ${m[iowait]} | ${m[runq]} | $swap | ${m[maxutil]} | $answer |" >>"$work/report.md"
  echo "   $w -> $answer (busy ${m[busy]}%, iowait ${m[iowait]}%, swap ${swap}/s, disk ${m[maxutil]}%)"
  unset m
done

cat >>"$work/report.md" <<'EOF'

Reasoning: sustained paging to and from swap means memory is the limit even when the disk looks busy (the disk
activity is the paging). Otherwise, CPUs more than 70% busy on average mean CPU is the limit; a busiest-disk
utilisation above 50% or iowait above 10% means the disk is. Both together is a mixed workload.
EOF
echo "== answers"; cat "$work/answers.txt"
