#!/usr/bin/env bash
# C16-LAB19 solution: probe /readyz, make the alert useful, run the incident, find a failing request in the logs.
set -euo pipefail
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
base=${C16_LAB19_DIR:-$HOME/c16-lab19}
source "$here/files/common.sh"
W=$(winpath "$base")

"$PYTHON" - "$W" <<'PY'
import json, sys
w = sys.argv[1]
lb = json.load(open(w + "/lb.json"))
lb["health"]["path"] = "/readyz"
json.dump(lb, open(w + "/lb.json", "w"), indent=1)
rules = json.load(open(w + "/rules.json"))
rules["rules"][0].update({"threshold": 0.1, "window_s": 5, "for_s": 2, "missing_data": "breaching"})
json.dump(rules, open(w + "/rules.json", "w"), indent=1)
PY
sleep 2   # the load balancer re-reads lb.json each health cycle; the evaluator re-reads rules.json each scrape
bash "$base/incident.sh"

"$PYTHON" - "$W" <<'PY'
import glob, json, sys
w = sys.argv[1]
for path in sorted(glob.glob(w + "/logs/api-*.jsonl")):
    for line in open(path, encoding="utf-8"):
        rec = json.loads(line)
        if rec.get("status") == 502:
            open(w + "/failing_request.txt", "w").write(rec["request_id"] + "\n")
            print("failing request:", rec["request_id"], "-", rec.get("error"))
            raise SystemExit(0)
raise SystemExit("no 502 found in the logs")
PY
