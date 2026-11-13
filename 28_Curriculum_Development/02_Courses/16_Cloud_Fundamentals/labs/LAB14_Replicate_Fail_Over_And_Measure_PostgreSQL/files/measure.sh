#!/usr/bin/env bash
# measure.sh MODE: after the failover, compute the lost orders and the failover time from writer.sh's logs and write results-MODE.txt.
# MODE is async or sync (the replication mode you tested). Run it from the lab folder with the Compose project still up.
set -euo pipefail
MODE="${1:?usage: measure.sh async|sync}"
cd "$(dirname "${BASH_SOURCE[0]}")"
OUT="${LAB_DIR:-$HOME/c16-lab14}"
docker compose exec -T replica psql -U postgres -d brewbase -Atc "SELECT id FROM orders ORDER BY id" | sort > "$OUT/present.txt"
sort "$OUT/acked.log" > "$OUT/acked.sorted"
lost=$(comm -23 "$OUT/acked.sorted" "$OUT/present.txt" | wc -l | tr -d ' ')
acked=$(wc -l < "$OUT/acked.log" | tr -d ' ')
ff=$(awk '/^FIRST_FAILURE/ {print $2}' "$OUT/events.log")
fa=$(awk '/^FIRST_ACK_AFTER_FAILURE/ {print $2}' "$OUT/events.log")
[ -n "$ff" ] && [ -n "$fa" ] || { echo "events.log has no failure and recovery times: did the failover finish?"; exit 1; }
secs=$(awk -v a="$ff" -v b="$fa" 'BEGIN { printf "%.1f", b - a }')
{
  echo "MODE=$MODE"
  echo "ORDERS_ACKNOWLEDGED=$acked"
  echo "LOST_ORDERS=$lost"
  echo "FAILOVER_SECONDS=$secs"
  echo "SOURCE=compose"
} | tee "$OUT/results-$MODE.txt"
