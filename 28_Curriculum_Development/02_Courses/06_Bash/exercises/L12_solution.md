# C06-L12 Practical assignment: reference solution

Open only after you have a complete answer of your own.

Checked with `bash -n` and ShellCheck (no findings) and run with GNU awk and with gawk in POSIX mode on the LAB12 data (5,000 request lines plus a two-line stack trace). Outputs are from that run; mawk was not available on the authoring machine, so run the mawk comparison yourself (`PATH` trick from the LAB12 checker).

## hourly.sh

```bash
#!/usr/bin/env bash
# hourly.sh - per-hour requests, 5xx errors, slow requests and maximum latency from an orders-api log
# Usage: hourly.sh [-t MS] LOGFILE      Exit: 0 report printed, 2 usage error
set -euo pipefail
export LC_ALL=C
usage() { echo "usage: $0 [-t MS] LOGFILE" >&2; exit 2; }
limit=500
while getopts ':t:' opt; do
  case $opt in
    t) [[ $OPTARG =~ ^[0-9]+$ ]] || usage; limit=$OPTARG ;;
    *) usage ;;
  esac
done
shift $((OPTIND - 1))
(( $# == 1 )) && [[ -r $1 ]] || usage

printf '%-5s %9s %7s %10s %6s %9s\n' hour requests errors error_pct slow p_max_ms
awk -v limit="$limit" '
  {
    status = ""; ms = ""
    for (i = 4; i <= NF; i++) {
      if ($i ~ /^status=/)          status = substr($i, 8)
      else if ($i ~ /^latency_ms=/) ms = substr($i, 12) + 0
    }
    if (status == "" || ms == "") { skipped++; next }
    h = substr($1, 12, 2)
    n[h]++
    if (status ~ /^5[0-9][0-9]$/) err[h]++
    if (ms > limit) slow[h]++
    if (ms > max[h]) max[h] = ms
  }
  END {
    for (h in n) printf "%-5s %9d %7d %9.1f%% %6d %9d\n", h, n[h], err[h], 100 * err[h] / n[h], slow[h], max[h]
    printf "skipped %d lines\n", skipped > "/dev/stderr"
  }' "$1" | sort
```

## Output

```text
hour   requests  errors  error_pct   slow  p_max_ms
skipped 2 lines
08         2628      81       3.1%    137      2956
09         2372      91       3.8%    143      2252
```

Totals: 2628 + 2372 = 5000 requests; 81 + 91 = 172 errors, equal to `grep -cE 'status=5[0-9]{2} ' app.log`. The stack-trace line that has `ERROR` in the level field is skipped because it has no `status=` field - counting by level instead of status would give 173.

## Marking notes

- Errors must come from `status=`, not from the level word.
- `-t` must reach awk through `-v`; any `awk "...$limit..."` construction fails the task.
- Hours must be sorted outside awk (or the learner must explain why their method is portable).
- `err[h]` and `slow[h]` may be unset for some hours; printing them with `%d` gives 0, which is correct.
