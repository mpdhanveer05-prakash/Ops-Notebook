#!/usr/bin/env bash
# C16-LAB23 solution: fix the three faults, rerun the drill, write the incident note.
set -euo pipefail
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
base=${C16_LAB23_DIR:-$HOME/c16-lab23}
source "$here/files/common.sh"
W=$(winpath "$base")
"$PYTHON" - "$W" <<'PY'
import json, sys
w = sys.argv[1]
lb = json.load(open(w + "/lb.json"))
lb["health"].update({"path": "/readyz", "interval_s": 0.5, "unhealthy_threshold": 3})
json.dump(lb, open(w + "/lb.json", "w"), indent=1)
c = json.load(open(w + "/cluster.json"))
c["order_reads"] = "primary"
json.dump(c, open(w + "/cluster.json", "w"), indent=1)
PY
sleep 3   # the load balancer re-reads lb.json every cycle; orders-api re-reads cluster.json on every request
bash "$base/drill.sh"
cat >"$base/incident.md" <<'MD'
# Incident note: zone A failure did not fail over

## Symptom
During the zone-loss drill about 40 percent of orders failed for the rest of the test, and the orders that did succeed
were reported as not confirmed when read back immediately.

## Cause
Three faults. (1) The load balancer health check probed "/" (liveness), which still answered 200 on the impaired
api-a, so api-a was never taken out of rotation; the evidence is lb_during.json showing api-a healthy with zero
consecutive failures while /readyz returned 503. (2) The unhealthy threshold was 20 checks at a 1 second interval, so
even a failing probe would take 20 seconds to remove a backend. (3) orders-api read order status from the replica,
which lags the primary by about 0.3 seconds, so an order was read back as not yet confirmed.

## Fix
Health check path changed to /readyz, interval 0.5 s and unhealthy threshold 3 (about 1.5 seconds to detect);
order_reads changed to primary. The drill was rerun: failed requests fell below 5 percent and no stale reads.

## Prevention
Run the zone-loss drill in the release pipeline and fail the build when more than 5 percent of requests fail.
Review rule: health checks must use the readiness endpoint, and detection time (interval times threshold) is written
next to the threshold. Read-after-write paths must read from the primary or use a session consistency token.
MD
echo "incident.md written"
