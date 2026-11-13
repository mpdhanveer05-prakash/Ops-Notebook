#!/usr/bin/env bash
# C05-LAB07 setup: generate ~/c05-lab07/logs/access.log (50,000 requests + 50 malformed lines) and
# ~/c05-lab07/logs/orders-api.jsonl (20,000 JSON lines, 40 cut off), then verify their published checksums.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
gen="$here/../_shared/gen_brewbase_logs.py"
work="$HOME/c05-lab07"
PY="${PYTHON:-python3}"
mkdir -p "$work/logs"
"$PY" "$gen" access-messy 50000 "$work/logs/access.log"
"$PY" "$gen" json 20000 "$work/logs/orders-api.jsonl"
(cd "$work/logs" && sha256sum -c - <<'SUMS'
b2f5a99fb33f01e2d07667a56729bf305e94a5e618137b63da7064f5ac04201d  access.log
90bceb5a4fab1104be7b029b6155153673b64afda42d6b447e8667ab7682506b  orders-api.jsonl
SUMS
)
wc -l "$work/logs/access.log" "$work/logs/orders-api.jsonl"
echo "Write $work/traffic_report.py (see the lab README)."
