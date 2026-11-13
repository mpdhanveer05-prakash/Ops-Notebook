#!/usr/bin/env bash
# C16-LAB03 measure: time TCP connect to each public endpoint in endpoints.csv and write measurements.csv.
# Needs internet. No account, no credentials, no resources are created.
# Environment: SAMPLES (default 5), MY_LOCATION (your city, recorded in the file), LAB_DIR.
set -euo pipefail

LAB_DIR="${LAB_DIR:-$HOME/c16-lab03}"
SAMPLES="${SAMPLES:-5}"
MY_LOCATION="${MY_LOCATION:-unknown}"
[ -f "$LAB_DIR/endpoints.csv" ] || { echo "Run setup.sh first (no $LAB_DIR/endpoints.csv)"; exit 1; }

OUT="$LAB_DIR/measurements.csv"
echo "provider,region,location,in_india,samples_ok,median_ms,min_ms,max_ms,date,measured_from" > "$OUT"
TODAY="$(date +%Y-%m-%d)"

tail -n +2 "$LAB_DIR/endpoints.csv" | tr -d '\r' | while IFS=, read -r provider region location india url; do
  vals=""
  for _ in $(seq 1 "$SAMPLES"); do
    # time_connect = seconds until the TCP connection was established (about one round trip)
    t="$(curl -s -o /dev/null -m 10 --connect-timeout 8 -w '%{time_connect}' "$url" 2>/dev/null || true)"
    # a failed connection reports 0.000000
    if [ -n "$t" ] && [ "$t" != "0.000000" ] && [ "$t" != "0" ]; then
      ms="$(awk -v s="$t" 'BEGIN { printf "%.0f", s * 1000 }')"
      vals="$vals $ms"
    fi
  done
  n=$(echo "$vals" | wc -w | tr -d ' ')
  if [ "$n" -eq 0 ]; then
    echo "$provider,$region,$location,$india,0,unreachable,,,$TODAY,$MY_LOCATION" >> "$OUT"
    echo "$provider/$region: unreachable"
    continue
  fi
  sorted="$(echo "$vals" | tr ' ' '\n' | grep . | sort -n)"
  min="$(echo "$sorted" | head -n 1)"
  max="$(echo "$sorted" | tail -n 1)"
  median="$(echo "$sorted" | awk '{ a[NR] = $1 } END { if (NR % 2) print a[(NR + 1) / 2]; else printf "%.0f\n", (a[NR / 2] + a[NR / 2 + 1]) / 2 }')"
  echo "$provider,$region,$location,$india,$n,$median,$min,$max,$TODAY,$MY_LOCATION" >> "$OUT"
  echo "$provider/$region ($location): median ${median} ms (min $min, max $max, $n samples)"
done
echo "Wrote $OUT"
