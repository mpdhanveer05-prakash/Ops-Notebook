#!/usr/bin/env bash
# Zone-loss drill. Repeatable: it first restores zone A, then runs 40 s of orders at 8 per second.
# At t=8 s zone A fails "grey": api-a keeps running (so "/" still answers) but every order request fails, and the zone A
# database replica (db-a) is lost. The load balancer's view is saved at t=20 s. Run from the lab directory:  bash drill.sh
set -euo pipefail
base=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
source "$base/common.sh"
W=$(winpath "$base")
rm -f "$base/flags/api-a/impaired" "$base/load.json" "$base/lb_during.json" "$base/drill_report.json"
mc stack start db-a --dir "$W" >/dev/null || true
echo "waiting for both backends to be in rotation..."
for _ in $(seq 1 60); do
  n=$(curl -s http://127.0.0.1:18000/lb/status | "$PYTHON" -c 'import sys,json; print(sum(1 for b in json.load(sys.stdin)["backends"].values() if b["healthy"]))' 2>/dev/null || echo 0)
  [[ $n == 2 ]] && break
  sleep 1
done
[[ $n == 2 ]] || { echo "both backends are not healthy before the drill; check 'curl localhost:18000/lb/status'"; exit 1; }
echo "drill: 40 s at 8 orders/s; zone A fails at t=8 s"
mc load --url http://127.0.0.1:18000 --profile 40:8 --out "$W/load.json" >"$base/load.out" &
lp=$!
sleep 8
echo "t=8s   zone A fails: api-a impaired, db-a lost"
touch "$base/flags/api-a/impaired"
mc stack kill db-a --dir "$W" >/dev/null
sleep 12
curl -s http://127.0.0.1:18000/lb/status >"$base/lb_during.json"
echo "t=20s  load balancer snapshot saved to lb_during.json"
wait "$lp" || true
"$PYTHON" - "$W" <<'PY'
import json, sys
w = sys.argv[1]
json.dump({"lb": json.load(open(w + "/lb.json")), "cluster": json.load(open(w + "/cluster.json"))}, open(w + "/drill_report.json", "w"), indent=1)
PY
echo "load result: $(cat "$base/load.out")"
