#!/usr/bin/env bash
# C16-LAB20 load test: run your autoscaler while a three-phase load hits the load balancer (about 70 seconds).
#   8 s at 3 orders/s, 14 s at 9, 26 s at 14, then 26 s at 3
set -euo pipefail
base=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
source "$base/common.sh"
W=$(winpath "$base")
rm -f "$base/autoscaler.log" "$base/stop" "$base/load.json"
"$PYTHON" "$base/autoscaler.py" >"$base/autoscaler.out" 2>&1 &
apid=$!
sleep 1
mc load --url http://127.0.0.1:18000 --profile 8:3,14:9,26:14,26:3 --workers 64 --out "$W/load.json" >"$base/load.out"
touch "$base/stop"
wait "$apid" || true
rm -f "$base/stop"
echo "autoscaler decisions:"; cat "$base/autoscaler.out"
echo "load result: $(cat "$base/load.out")"
