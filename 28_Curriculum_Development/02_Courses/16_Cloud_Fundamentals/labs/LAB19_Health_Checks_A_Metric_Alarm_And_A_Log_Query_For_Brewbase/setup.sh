#!/usr/bin/env bash
# C16-LAB19 setup: build the working directory, write the starter configs and start the stack
# (db-a, inventory, api-1, api-2, load balancer, alert evaluator).
set -euo pipefail
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
base=${C16_LAB19_DIR:-$HOME/c16-lab19}
# shellcheck source=files/common.sh
source "$here/files/common.sh"
mkdir -p "$base/logs" "$base/flags/api-1" "$base/flags/api-2"
cp "$here/files/minicloud.py" "$here/files/incident.sh" "$here/files/common.sh" "$base/"
W=$(winpath "$base")
if [[ ! -f $base/cluster.json ]]; then
  cat >"$base/cluster.json" <<JSON
{"primary": "http://127.0.0.1:18101", "replica": null, "order_reads": "primary"}
JSON
  # Starter: the load balancer probes /healthz (liveness). Step 3 of the README changes it.
  cat >"$base/lb.json" <<JSON
{"backends": [
  {"name": "api-1", "url": "http://127.0.0.1:18001", "zone": "A"},
  {"name": "api-2", "url": "http://127.0.0.1:18002", "zone": "A"}],
 "health": {"path": "/healthz", "interval_s": 0.5, "timeout_s": 0.4, "unhealthy_threshold": 3, "healthy_threshold": 2}}
JSON
  # Starter: an alert that can never fire. Step 4 of the README makes it useful.
  cat >"$base/rules.json" <<JSON
{"scrape_interval_s": 1,
 "targets": ["http://127.0.0.1:18001/metrics", "http://127.0.0.1:18002/metrics"],
 "rules": [{"name": "orders_api_error_rate", "type": "error_ratio", "threshold": 1.0, "window_s": 60, "for_s": 120, "missing_data": "ignore", "min_requests": 5}]}
JSON
  cat >"$base/stack.json" <<JSON
{"procs": [
 {"name": "db-a", "argv": ["db", "--port", "18101", "--role", "primary"]},
 {"name": "inventory", "argv": ["inventory", "--port", "18201", "--latency-ms", "5"]},
 {"name": "api-1", "argv": ["api", "--port", "18001", "--zone", "A", "--cluster", "$W/cluster.json", "--log", "$W/logs/api-1.jsonl", "--flags", "$W/flags/api-1", "--inventory", "http://127.0.0.1:18201"]},
 {"name": "api-2", "argv": ["api", "--port", "18002", "--zone", "A", "--cluster", "$W/cluster.json", "--log", "$W/logs/api-2.jsonl", "--flags", "$W/flags/api-2", "--inventory", "http://127.0.0.1:18201"]},
 {"name": "lb", "argv": ["lb", "--port", "18000", "--config", "$W/lb.json"]},
 {"name": "alerts", "argv": ["alerts", "--rules", "$W/rules.json", "--state", "$W/alerts_state.json"]}]}
JSON
fi
mc stack up --dir "$W"
# wait until the load balancer sees both replicas as ready
for _ in $(seq 1 40); do
  n=$(curl -s http://127.0.0.1:18000/lb/status | "$PYTHON" -c 'import sys,json; print(sum(1 for b in json.load(sys.stdin)["backends"].values() if b["healthy"]))' 2>/dev/null || echo 0)
  [[ $n == 2 ]] && break
  sleep 0.5
done
echo "LAB19 ready in $base (load balancer http://127.0.0.1:18000, healthy backends: $n)"
