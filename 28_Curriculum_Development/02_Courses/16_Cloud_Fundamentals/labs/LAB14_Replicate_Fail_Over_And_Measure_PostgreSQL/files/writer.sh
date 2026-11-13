#!/usr/bin/env bash
# writer.sh: stands in for orders-api. Inserts orders with increasing ids and records every ACKNOWLEDGED id (the insert returned success).
# After a failure it keeps trying the other server, like a client with a list of hosts. Stop it with Ctrl-C.
# Usage (from the lab folder, with the Compose project running):  bash files/writer.sh [MAX_ORDERS]
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
MAX="${1:-100000}"
OUT="${LAB_DIR:-$HOME/c16-lab14}"
mkdir -p "$OUT"
: > "$OUT/acked.log"; : > "$OUT/events.log"
targets=(primary replica); cur=0; first_fail=""; last_ok_after_fail=""
now() { date +%s.%N; }
for ((i = 1; i <= MAX; i++)); do
  while true; do
    if timeout 3 docker compose exec -T "${targets[$cur]}" psql -U postgres -d brewbase -v ON_ERROR_STOP=1 -Atc "INSERT INTO orders(id) VALUES ($i)" >/dev/null 2>&1; then
      echo "$i" >> "$OUT/acked.log"
      if [ -n "$first_fail" ] && [ -z "$last_ok_after_fail" ]; then last_ok_after_fail=$(now); echo "FIRST_ACK_AFTER_FAILURE $last_ok_after_fail via ${targets[$cur]}" >> "$OUT/events.log"; fi
      break
    fi
    [ -z "$first_fail" ] && { first_fail=$(now); echo "FIRST_FAILURE $first_fail via ${targets[$cur]}" >> "$OUT/events.log"; }
    cur=$(( (cur + 1) % 2 ))
    sleep 0.2
  done
  sleep 0.05
done
