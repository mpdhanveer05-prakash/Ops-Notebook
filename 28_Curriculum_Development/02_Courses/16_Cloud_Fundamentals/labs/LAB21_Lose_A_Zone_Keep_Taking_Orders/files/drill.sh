#!/usr/bin/env bash
# Zone-loss drill: 40 s of orders at 8 per second; at t=8 s zone A (api-a and db-a) is killed; after
# PROMOTE_AFTER seconds (default 5, your detection and decision time) the replica is promoted. Run from the lab directory:
#   bash drill.sh            or    PROMOTE_AFTER=20 bash drill.sh
set -euo pipefail
base=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
source "$base/common.sh"
W=$(winpath "$base")
after=${PROMOTE_AFTER:-5}
role=$(curl -s http://127.0.0.1:18102/status | "$PYTHON" -c 'import sys,json; print(json.load(sys.stdin)["role"])' 2>/dev/null || echo none)
[[ $role == replica ]] || { echo "db-b is '$role', not a replica: run 'bash cleanup.sh && bash setup.sh' for a fresh start"; exit 1; }
rm -f "$base/load.json" "$base/acked.txt" "$base/drill_report.json"
echo "drill: 40 s at 8 orders/s; zone A dies at t=8 s; promotion after $after s"
mc load --url http://127.0.0.1:18000 --profile 40:8 --out "$W/load.json" --ids "$W/acked.txt" >"$base/load.out" &
lp=$!
sleep 8
echo "t=8s   KILL zone A (api-a, db-a)"
mc stack kill api-a --dir "$W" >/dev/null
mc stack kill db-a --dir "$W" >/dev/null
sleep "$after"
echo "t=$((8 + after))s  promote db-b"
bash "$base/promote.sh"
wait "$lp" || true
"$PYTHON" - "$W" "$after" <<'PY'
import json, sys
from urllib import request
w, after = sys.argv[1], int(sys.argv[2])
ids = [l.strip() for l in open(w + "/acked.txt") if l.strip()]
missing = []
for i in ids:
    try:
        request.urlopen("http://127.0.0.1:18102/read?id=" + i, timeout=1).read()
    except Exception:
        missing.append(i)
json.dump({"acknowledged_orders": len(ids), "missing_after_failover": len(missing), "promote_after_s": after,
           "missing_ids": missing[:20]}, open(w + "/drill_report.json", "w"), indent=1)
print("acknowledged orders:", len(ids), "  lost at failover (replication lag):", len(missing))
PY
echo "load result: $(cat "$base/load.out")"
