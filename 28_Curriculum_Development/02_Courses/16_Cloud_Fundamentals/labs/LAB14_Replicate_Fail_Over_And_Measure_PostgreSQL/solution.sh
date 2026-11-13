#!/usr/bin/env bash
# C16-LAB14 solution (simulation path): produces results-async.txt, results-sync.txt and a sample comparison.md.
# The Compose path has no one-shot solution: failing over is the exercise (see README steps 3 to 7).
set -euo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c16-lab14}"
PY=python3; command -v python3 >/dev/null 2>&1 && python3 -c "import sys" >/dev/null 2>&1 || PY=python
mkdir -p "$LAB_DIR"
SIM="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/files/replsim.py"
"$PY" "$SIM" --mode async --rate 40 --lag-ms 250 --out "$LAB_DIR/results-async.txt" >/dev/null
"$PY" "$SIM" --mode sync  --rate 40 --rtt-ms 2   --out "$LAB_DIR/results-sync.txt" >/dev/null
async_lost=$(awk -F= '/^LOST_ORDERS/ {print $2}' "$LAB_DIR/results-async.txt")
fo=$(awk -F= '/^FAILOVER_SECONDS/ {print $2}' "$LAB_DIR/results-async.txt")
cat > "$LAB_DIR/comparison.md" <<EOF
# Failover comparison

## Measured
Asynchronous replication (simulation, 40 orders per second, 250 ms lag): $async_lost acknowledged orders were missing on the replica after the primary died.
Synchronous replication (2 ms round trip): 0 lost orders, at the price of about 2 ms added to every commit and writes that wait if the standby is unreachable.
Failover took $fo seconds (detect 5 s, promote 2 s, reconnect 3 s: assumed values in the model).

## Managed service promise
A managed multi-zone database standby is described by providers as synchronously replicated, with automatic failover that usually takes tens of seconds to a few minutes; read replicas are asynchronous and may lag. Check the current documentation and SLA of the provider you choose before relying on any figure.

## Conclusion
Recovery point objective (RPO): async has a nonzero RPO of roughly the replication lag times the write rate; sync has an RPO near zero. Recovery time objective (RTO): dominated by detection and reconnection, not by promotion. For Brewbase orders choose a synchronous standby in a second zone for the primary and asynchronous replicas only for reporting.
EOF
echo "solution (simulation) written to $LAB_DIR"
