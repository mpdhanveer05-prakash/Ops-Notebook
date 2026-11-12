#!/usr/bin/env bash
# C06-LAB12 reference solution: writes ~/c06-lab12/report.sh and runs it.
set -euo pipefail
cd "$HOME/c06-lab12"
cat > report.sh <<'EOF'
#!/usr/bin/env bash
# report.sh - latency per endpoint and revenue per item for Brewbase (C06-LAB12)
# Usage: report.sh [DIR]   (DIR holds app.log, orders.csv, prices.csv; default: the current directory)
# Uses only POSIX awk features, so mawk and gawk print the same report.
set -euo pipefail
export LC_ALL=C
dir=${1:-.}

echo "== latency by endpoint"
echo "endpoint count avg_ms max_ms over_500ms"
awk -v limit=500 '
  {
    method = ""; path = ""; ms = ""
    for (i = 4; i <= NF; i++) {
      if ($i ~ /^method=/)          method = substr($i, 8)
      else if ($i ~ /^path=/)       path = substr($i, 6)
      else if ($i ~ /^latency_ms=/) ms = substr($i, 12) + 0
    }
    if (method == "" || path == "" || ms == "") next   # stack traces and other junk
    ep = method " " path
    n[ep]++; sum[ep] += ms
    if (ms > max[ep]) max[ep] = ms
    if (ms > limit) slow[ep]++
  }
  END {
    for (ep in n) printf "%s %d %.1f %d %.1f%%\n", ep, n[ep], sum[ep] / n[ep], max[ep], 100 * slow[ep] / n[ep]
  }' "$dir/app.log" | sort

echo "== revenue by item (paid orders)"
echo "item qty revenue"
awk -F, '
  FNR == 1 { next }                         # header of each file
  NR == FNR { price[$1] = $2; next }        # prices.csv: item -> cents
  $4 == "paid" {
    if (!($2 in price)) { print "unknown item " $2 " in orders line " FNR > "/dev/stderr"; next }
    qty[$2] += $3; cents[$2] += $3 * price[$2]
  }
  END { for (i in qty) printf "%s %d %.2f %d\n", i, qty[i], cents[i] / 100, cents[i] }
' "$dir/prices.csv" "$dir/orders.csv" | sort -k4,4nr -k1,1 | cut -d' ' -f1-3
EOF
chmod +x report.sh
./report.sh
