#!/usr/bin/env bash
# Promote the zone B replica (db-b) to primary and point both api replicas at it. Run from the lab directory.
set -euo pipefail
base=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
source "$base/common.sh"
curl -s -X POST http://127.0.0.1:18102/promote >/dev/null
"$PYTHON" - "$(winpath "$base")" <<'PY'
import json, sys
p = sys.argv[1] + "/cluster.json"
c = json.load(open(p))
c["primary"], c["replica"] = "http://127.0.0.1:18102", None
json.dump(c, open(p, "w"))
PY
echo "promoted db-b; cluster.json now points at http://127.0.0.1:18102"
