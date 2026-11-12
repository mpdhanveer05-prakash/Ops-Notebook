# C02-L22 Practical assignment: reference solution

Open only after you have a complete answer of your own. Your numbers will differ; the method is what matters.

## The script

Written for Ubuntu 24.04 (falls back to Rocky's `/var/log/sa`). It reads only the daily files, needs no root on Ubuntu, and prints one Markdown table row per day. Checked with `bash -n` and ShellCheck; the awk parts were tested against sample sar output in the formats of sysstat 12.6.

```bash
#!/usr/bin/env bash
# resource-report.sh - one line of resource figures per day of sysstat history (Ubuntu: /var/log/sysstat).
# Usage: bash resource-report.sh [DISK]   (DISK defaults to sda; use vda or nvme0n1 as lsblk shows)
set -euo pipefail
dir=/var/log/sysstat
[[ -d $dir ]] || dir=/var/log/sa            # Rocky Linux
disk=${1:-sda}
export LC_ALL=C                              # 24-hour times and '.' decimals

echo "# Resource report for $(hostname), generated $(date -u '+%Y-%m-%d %H:%M UTC')"
echo
echo "| Day file | CPU busy avg % | CPU busy max % | max run queue | min kbavail | swap intervals | max %util $disk |"
echo "|---|---|---|---|---|---|---|"
for f in "$dir"/sa[0-9][0-9]; do
  [[ -s $f ]] || continue
  cpu=$(sar -u -f "$f" | awk '$2 == "all" && $1 != "Average:" { b = 100 - $NF; s += b; n++; if (b > m) m = b }
                                END { if (n) printf "%.1f %.1f", s / n, m; else print "- -" }')
  runq=$(sar -q -f "$f" | awk '$2 ~ /^[0-9]+$/ && $1 != "Average:" { if ($2 > m) m = $2 } END { print m + 0 }')
  avail=$(sar -r -f "$f" | awk '/kbavail/ { for (i = 1; i <= NF; i++) if ($i == "kbavail") c = i; next }
                                c && $1 != "Average:" && $c ~ /^[0-9]+$/ { if (min == "" || $c < min) min = $c }
                                END { print (min == "" ? "-" : min) }')
  swap=$(sar -W -f "$f" | awk '$1 != "Average:" && $2 ~ /^[0-9.]+$/ && ($2 + $3) > 0 { n++ } END { print n + 0 }')
  util=$(sar -d -p -f "$f" | awk -v d="$disk" '$2 == d && $1 != "Average:" { if ($NF + 0 > m) m = $NF + 0 } END { printf "%.1f", m }')
  echo "| $(basename "$f") | ${cpu% *} | ${cpu#* } | $runq | $avail | $swap | $util |"
done
```

How it works: CPU busy is `100 - %idle` per 10-minute line (`$NF` is the last column, `%idle`); the run queue is the `runq-sz` column; `kbavail` is found by its header name because its position differs between sysstat versions; "swap intervals" counts lines where `pswpin/s + pswpout/s > 0`; disk `%util` is the last column of `sar -d -p` for the named device. `Average:` lines are skipped so maxima and minima come from real intervals, and `LC_ALL=C` keeps times in 24-hour format so the columns stay put.

## Example output and interpretation

```text
# Resource report for ubu1, generated 2026-11-15 18:02 UTC

| Day file | CPU busy avg % | CPU busy max % | max run queue | min kbavail | swap intervals | max %util sda |
|---|---|---|---|---|---|---|
| sa12 | 6.8 | 71.2 | 3 | 1210340 | 1 | 98.7 |
| sa13 | 3.1 | 12.4 | 1 | 1402220 | 0 | 14.0 |
| sa14 | 4.0 | 18.9 | 1 | 1388100 | 0 | 22.3 |
| sa15 | 2.9 | 9.7 | 1 | 1420560 | 0 | 8.1 |
```

Thresholds: CPU busy above 80% for three consecutive intervals = act, above 60% in any interval = watch; run queue above 2 × CPUs = act; `kbavail` below 10% of RAM = act; any swap interval outside a known test = watch; disk `%util` above 90% for two consecutive intervals with `await` above 20 ms = act.

- **CPU: fine.** Average 3-7%; the 71.2% peak on the 12th is one interval.
- **Memory: fine.** Minimum available 1.2 GB of 1.9 GB; the single swap interval on the 12th coincides with the lab's W3 workload.
- **Disk: watch.** 98.7% on the 12th during the lab's disk workload; otherwise below 25%.

**Busiest interval:** 12 November, 10:40-10:50 (`sar -u -f /var/log/sysstat/sa12 -s 10:30:00 -e 10:50:00` shows 71.2% busy, `sar -d` 98.7% util). `journalctl --since "2026-11-12 10:40" --until "2026-11-12 10:50" _COMM=sudo` shows `systemd-run ... stress-ng` and `bash files/workload.sh W4`: the C02-LAB22 workloads, not production load.

## Marking notes

- Every figure must be traceable to `sar -f` on a daily file; numbers copied from live `top` sessions do not count.
- Thresholds must be stated before they are applied.
- The busiest interval needs a cause with evidence (journal, `last`, notes), not a guess.
