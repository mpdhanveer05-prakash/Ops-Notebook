#!/usr/bin/env bash
# C16-LAB19 incident: send steady order traffic through the load balancer, stop inventory-api for about 9 seconds,
# start it again, and record what the load balancer and the alert evaluator did. Run from the lab directory:
#   bash incident.sh
set -euo pipefail
base=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
source "$base/common.sh"
W=$(winpath "$base")
snap() { curl -s http://127.0.0.1:18000/lb/status >"$base/$1"; }

mark=$(wc -l <"$base/logs/alerts.log" 2>/dev/null || echo 0)
echo "incident: 30 seconds of orders at 8 per second"
mc load --url http://127.0.0.1:18000 --profile 30:8 --out "$W/load.json" >"$base/load.out" &
loadpid=$!
sleep 6
snap lb_before.json
echo "t=6s   stopping inventory-api"
mc stack kill inventory --dir "$W" >/dev/null
sleep 9
snap lb_during.json
echo "t=15s  inventory-api is still down; load balancer snapshot saved"
mc stack start inventory --dir "$W" >/dev/null
echo "t=15s  inventory-api started again"
wait "$loadpid" || true
sleep 8
tail -n +$((mark + 1)) "$base/logs/alerts.log" >"$base/alerts_incident.log" 2>/dev/null || true
echo "alert events during the incident:"
cat "$base/alerts_incident.log"
echo "load result: $(cat "$base/load.out")"
