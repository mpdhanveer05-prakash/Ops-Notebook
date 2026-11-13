#!/usr/bin/env bash
# C16-LAB20 setup: start db, two orders-api replicas and a load balancer; install the autoscaler starter.
set -euo pipefail
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
base=${C16_LAB20_DIR:-$HOME/c16-lab20}
source "$here/files/common.sh"
mkdir -p "$base/logs"
cp "$here/files/minicloud.py" "$here/files/common.sh" "$here/files/run_test.sh" "$base/"
[[ -f $base/autoscaler.py ]] || cp "$here/files/autoscaler_starter.py" "$base/autoscaler.py"
W=$(winpath "$base")
if [[ ! -f $base/stack.json ]]; then
  echo '{"primary": "http://127.0.0.1:18101", "replica": null, "order_reads": "primary"}' >"$base/cluster.json"
  cat >"$base/lb.json" <<JSON
{"backends": [
  {"name": "api-1", "url": "http://127.0.0.1:18001", "zone": "A"},
  {"name": "api-2", "url": "http://127.0.0.1:18002", "zone": "A"}],
 "health": {"path": "/readyz", "interval_s": 0.5, "timeout_s": 0.4, "unhealthy_threshold": 3, "healthy_threshold": 2}}
JSON
  cat >"$base/stack.json" <<JSON
{"procs": [
 {"name": "db-a", "argv": ["db", "--port", "18101", "--role", "primary"]},
 {"name": "api-1", "argv": ["api", "--port", "18001", "--zone", "A", "--cluster", "$W/cluster.json", "--log", "$W/logs/api-1.jsonl", "--capacity", "1", "--work-ms", "100"]},
 {"name": "api-2", "argv": ["api", "--port", "18002", "--zone", "A", "--cluster", "$W/cluster.json", "--log", "$W/logs/api-2.jsonl", "--capacity", "1", "--work-ms", "100"]},
 {"name": "lb", "argv": ["lb", "--port", "18000", "--config", "$W/lb.json"]}]}
JSON
fi
mc stack up --dir "$W"
for _ in $(seq 1 40); do
  n=$(curl -s http://127.0.0.1:18000/lb/status | "$PYTHON" -c 'import sys,json; print(sum(1 for b in json.load(sys.stdin)["backends"].values() if b["healthy"]))' 2>/dev/null || echo 0)
  [[ $n == 2 ]] && break
  sleep 0.5
done
echo "LAB20 ready in $base: 2 replicas behind http://127.0.0.1:18000 (healthy: $n). Edit $base/autoscaler.py, then run: bash run_test.sh"
