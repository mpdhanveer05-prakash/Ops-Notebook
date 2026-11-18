#!/usr/bin/env bash
# C11-LAB05 check: static checks of the workflow and compose file, then the API integration tests and the
# consumer contract against the stand-in services. Uses Docker Compose when a Docker engine is usable,
# otherwise starts the three stand-ins as plain processes (same tests, no containers).
# Playwright and the hosted run are NOT exercised here (manual, see README).
set -uo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c11-lab05}"
REPO="$LAB_DIR/brewbase"
WF="$REPO/.github/workflows/e2e.yml"
FAILS=0
PIDS=()
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; FAILS=$((FAILS + 1)); }
cleanup() {
  for p in "${PIDS[@]:-}"; do [ -n "$p" ] && kill "$p" >/dev/null 2>&1; done
  if [ "${MODE:-}" = compose ]; then (cd "$REPO" && docker compose down -v --remove-orphans >/dev/null 2>&1); fi
}
trap cleanup EXIT
PY=""
for c in python3 python; do
  if command -v "$c" >/dev/null 2>&1 && "$c" -c 'import yaml' >/dev/null 2>&1; then PY="$c"; break; fi
done
[ -n "$PY" ] || { echo "FAIL no Python with PyYAML"; exit 1; }
[ -f "$WF" ] || { echo "FAIL no $WF"; exit 1; }

# ---------- static ----------
if (cd "$LAB_DIR/tools" && "$PY" - "$WF" "$REPO/compose.yaml" <<'PYEOF'
import sys
import yaml
import wfcheck as w
wf = w.load_workflow(sys.argv[1])
text = open(sys.argv[1], encoding="utf-8").read()
comp = yaml.safe_load(open(sys.argv[2], encoding="utf-8"))
r = w.Report()
r.check((wf.get("permissions") or {}).get("contents") == "read", "workflow permissions are contents: read")
r.check("docker compose up" in text and "--wait" in text, "environment starts with docker compose up --wait")
r.check("playwright" in text.lower(), "workflow runs Playwright")
job = list(w.jobs(wf).values())[0]
steps = job["steps"]
teardown = [s for s in steps if "docker compose down" in str(s.get("run", ""))]
r.check(bool(teardown) and teardown[0].get("if") == "always()", "teardown step uses if: always()")
up = [s for s in steps if s.get("uses", "").startswith("actions/upload-artifact")]
r.check(bool(up) and up[0].get("if") == "failure()", "traces are uploaded when the job fails")
r.check("DROP_READINESS" in text, "workflow can set DROP_READINESS")
svc = comp["services"]
r.check(all(s in svc for s in ("postgres", "queue", "orders-api", "inventory-api", "worker", "web")), "compose has all six services")
r.check(all("healthcheck" in svc[s] for s in ("postgres", "queue", "orders-api", "inventory-api")), "backing services have health checks")
r.check("DROP_READINESS" in str(svc["orders-api"].get("environment")), "orders-api reads DROP_READINESS from the environment")
r.check("1" not in [str(p).split(":")[0] for p in svc["postgres"].get("ports", [])] and "ports" not in svc["postgres"], "PostgreSQL is not published to the host")
bad = w.unpinned_refs(w.uses_refs(wf))
r.check(not bad, "actions use a version, not a moving branch")
r.finish()
PYEOF
); then :; else FAILS=$((FAILS + 1)); fi

# ---------- runtime ----------
if command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; then
  MODE=compose
  BASE=http://127.0.0.1:3000; INV=http://127.0.0.1:5000
  if (cd "$REPO" && docker compose up -d --build --wait --wait-timeout 240 >/tmp/c11-lab05-up.log 2>&1); then
    pass "compose environment is healthy"
  else
    fail "compose environment did not become healthy (see /tmp/c11-lab05-up.log)"
  fi
else
  MODE=process
  BASE=http://127.0.0.1:3300; INV=http://127.0.0.1:5300
  echo "NOTE no Docker engine: running the stand-ins as plain processes"
  (cd "$REPO/orders-api" && PORT=3300 node src/server.js >/tmp/c11-lab05-orders.log 2>&1 & echo $! >/tmp/c11-lab05-orders.pid)
  PORT=5300 "$PY" "$REPO/inventory-api/inventory.py" >/tmp/c11-lab05-inv.log 2>&1 &
  PIDS+=("$!")
  ORDERS_URL="$BASE" INVENTORY_URL="$INV" "$PY" "$REPO/worker/worker.py" >/tmp/c11-lab05-worker.log 2>&1 &
  PIDS+=("$!")
  PIDS+=("$(cat /tmp/c11-lab05-orders.pid)")
  for _ in $(seq 1 30); do curl -s -o /dev/null "$BASE/readyz" && curl -s -o /dev/null "$INV/readyz" && break; sleep 0.5; done
fi

if (cd "$REPO" && BASE_URL="$BASE" INVENTORY_URL="$INV" node --test tests/api/ >/tmp/c11-lab05-api.log 2>&1); then pass "API integration tests"; else fail "API integration tests (see /tmp/c11-lab05-api.log)"; fi
if (cd "$REPO" && BASE_URL="$BASE" node tests/contract_check.js >/tmp/c11-lab05-contract.log 2>&1); then pass "consumer contract web -> orders-api"; else fail "contract check (see /tmp/c11-lab05-contract.log)"; fi

# DROP_READINESS must make readiness fail (fault injection used for the readable-failure demo)
if [ "$MODE" = process ]; then
  (cd "$REPO/orders-api" && DROP_READINESS=true PORT=3301 node src/server.js >/tmp/c11-lab05-drop.log 2>&1 & echo $! >/tmp/c11-lab05-drop.pid)
  PIDS+=("$(cat /tmp/c11-lab05-drop.pid)")
  sleep 2
  code="$(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:3301/readyz)"
  [ "$code" = 503 ] && pass "DROP_READINESS=true makes /readyz return 503" || fail "DROP_READINESS gave HTTP $code"
else
  (cd "$REPO" && docker compose down -v >/dev/null 2>&1)
  if (cd "$REPO" && DROP_READINESS=true docker compose up -d --build --wait --wait-timeout 60 >/tmp/c11-lab05-drop.log 2>&1); then
    fail "environment became healthy although DROP_READINESS=true"
  else
    pass "DROP_READINESS=true makes the environment fail its readiness wait"
  fi
fi
[ "$FAILS" -eq 0 ] && { echo "ALL CHECKS PASSED"; exit 0; }
echo "$FAILS check(s) failed"; exit 1
