#!/usr/bin/env bash
# C16-LAB21 solution: write the availability calculation, set a target, run the drill and write the explanation.
set -euo pipefail
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
base=${C16_LAB21_DIR:-$HOME/c16-lab21}
source "$here/files/common.sh"
W=$(winpath "$base")
"$PYTHON" - "$W" <<'PY'
import json, sys
w = sys.argv[1]
lb, api, db = 0.9999, 0.995, 0.999
one = lb * api * db
two = lb * (1 - (1 - api) ** 2) * (1 - (1 - db) ** 2)
json.dump({"one_zone": one, "two_zone": two, "two_zone_downtime_min": (1 - two) * 730 * 60}, open(w + "/availability.json", "w"), indent=1)
json.dump({"max_outage_seconds": 20, "max_failed_pct": 40}, open(w + "/targets.json", "w"), indent=1)
open(w + "/explanation.txt", "w").write(
    "When zone A died the load balancer health check failed api-b too, because /readyz depends on the primary database, "
    "so for a few seconds no backend was healthy until the replica was promoted. After promotion api-b became ready and orders "
    "flowed again. Orders acknowledged in the last fraction of a second before the failure had not yet reached the replica "
    "because of replication lag, which is the real RPO of asynchronous replication. A faster health check and automatic "
    "promotion would shorten the outage; synchronous replication would remove the loss at the cost of latency.\n")
PY
bash "$base/drill.sh"
