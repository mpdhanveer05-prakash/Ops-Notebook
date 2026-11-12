# C06-L10 Practical assignment: reference solution

Open only after you have a complete answer of your own.

Checked with `bash -n` and ShellCheck (no findings) and run with GNU coreutils and grep on the LAB10 generated log, on a copy without 5xx lines, and without arguments. Outputs below are from that run.

## traffic-summary.sh

```bash
#!/usr/bin/env bash
# traffic-summary.sh - plain-text daily summary of a Brewbase (NGINX combined + request time) access log
# Usage: traffic-summary.sh LOGFILE      Exit: 0 report printed, 2 usage error
set -euo pipefail
export LC_ALL=C

if (( $# != 1 )) || [[ ! -r $1 ]]; then
  echo "usage: $0 LOGFILE   (readable access log)" >&2
  exit 2
fi
log=$1

total=$(wc -l < "$log")
errors=$(grep -cE '" 5[0-9]{2} ' "$log" || [[ $? -eq 1 ]])   # prints 0 and exits 1 when none; 2 stays fatal
if (( total > 0 )); then
  tenths=$(( (errors * 1000 + total / 2) / total ))           # percentage x 10, rounded
else
  tenths=0
fi

echo "Requests: $total"
echo "5xx:      $errors ($((tenths / 10)).$((tenths % 10))%)"
echo
echo "Busiest clients:"
{ echo "requests ip"; cut -d' ' -f1 "$log" | sort | uniq -c | sort -rn | head -n 3; } | column -t
echo
worst=$( { grep -E '" 5[0-9]{2} ' "$log" || true; } | cut -d: -f2 | sort | uniq -c | sort -rn | head -n 1)
if [[ -n $worst ]]; then
  read -r count hour <<< "$worst"
  echo "Worst hour for 5xx: $hour:00 ($count errors)"
else
  echo "Worst hour for 5xx: none"
fi
paths=$(cut -d'"' -f2 "$log" | cut -d' ' -f2 | cut -d'?' -f1 | sort -u | wc -l)
echo "Distinct paths: $paths"
```

## Output on the lab log

```text
Requests: 200000
5xx:      2928 (1.5%)

Busiest clients:
requests  ip
39127     203.0.113.31
19647     203.0.113.82
14731     203.0.113.244

Worst hour for 5xx: 13:00 (639 errors)
Distinct paths: 8015
```

On a log without 5xx lines the second line reads `5xx:      0 (0.0%)` and the worst hour is `none`; without an argument the script prints the usage line to standard error and exits 2.

## Marking notes

- The no-error case is the main test: any unguarded `grep` under `set -e` or `pipefail` fails it.
- `|| true` on the count is acceptable if the learner checks readability first; `|| [[ $? -eq 1 ]]` is better.
- Percentages may be computed with `bc` or awk; the rounded value must be 1.5.
- Distinct paths: 8015 on the lab log (most are `/api/orders/NNNN`); accept a count that strips query strings correctly.
