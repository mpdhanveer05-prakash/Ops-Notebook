#!/usr/bin/env bash
# C16-LAB23 setup (broken start): two zones behind a load balancer, with three planted faults:
#   1. the health check probes "/" (liveness) instead of "/readyz" (readiness)
#   2. the unhealthy threshold is 20 checks at 1 s intervals
#   3. orders-api reads order status from the lagging replica
# Zone B holds the primary database; zone A holds a replica (lag 0.3 s).
set -euo pipefail
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
base=${C16_LAB23_DIR:-$HOME/c16-lab23}
source "$here/files/common.sh"
mkdir -p "$base/logs" "$base/flags/api-a" "$base/flags/api-b"
cp "$here/files/minicloud.py" "$here/files/common.sh" "$here/files/drill.sh" "$base/"
W=$(winpath "$base")
if [[ ! -f $base/stack.json ]]; then
  echo '{"primary": "http://127.0.0.1:18102", "replica": "http://127.0.0.1:18101", "order_reads": "replica"}' >"$base/cluster.json"
  cat >"$base/lb.json" <<JSON
{"backends": [
  {"name": "api-a", "url": "http://127.0.0.1:18001", "zone": "A"},
  {"name": "api-b", "url": "http://127.0.0.1:18002", "zone": "B"}],
 "health": {"path": "/", "interval_s": 1.0, "timeout_s": 0.4, "unhealthy_threshold": 20, "healthy_threshold": 2}}
JSON
  cat >"$base/stack.json" <<JSON
{"procs": [
 {"name": "db-a", "argv": ["db", "--port", "18101", "--role", "replica"]},
 {"name": "db-b", "argv": ["db", "--port", "18102", "--role", "primary", "--peer", "http://127.0.0.1:18101", "--lag", "0.3"]},
 {"name": "inventory", "argv": ["inventory", "--port", "18201", "--latency-ms", "5"]},
 {"name": "api-a", "argv": ["api", "--port", "18001", "--zone", "A", "--cluster", "$W/cluster.json", "--log", "$W/logs/api-a.jsonl", "--flags", "$W/flags/api-a", "--inventory", "http://127.0.0.1:18201"]},
 {"name": "api-b", "argv": ["api", "--port", "18002", "--zone", "B", "--cluster", "$W/cluster.json", "--log", "$W/logs/api-b.jsonl", "--flags", "$W/flags/api-b", "--inventory", "http://127.0.0.1:18201"]},
 {"name": "lb", "argv": ["lb", "--port", "18000", "--config", "$W/lb.json"]}]}
JSON
fi
mc stack up --dir "$W"
for _ in $(seq 1 40); do
  n=$(curl -s http://127.0.0.1:18000/lb/status | "$PYTHON" -c 'import sys,json; print(sum(1 for b in json.load(sys.stdin)["backends"].values() if b["healthy"]))' 2>/dev/null || echo 0)
  [[ $n == 2 ]] && break
  sleep 0.5
done
echo "LAB23 ready in $base (broken start): load balancer http://127.0.0.1:18000, healthy backends: $n. Next: bash drill.sh"
