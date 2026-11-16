#!/usr/bin/env bash
# C12-LAB13 check: static lint, health of every long-running service, and one order that must reach CONFIRMED in 10 s.
set -uo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c12-lab13}"
BASE="${BASE_URL:-http://127.0.0.1:8080}"
FAILS=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; FAILS=$((FAILS + 1)); }
PY=python3; command -v python3 >/dev/null 2>&1 || PY=python

[ -f "$LAB_DIR/compose.yaml" ] || { fail "no compose.yaml in $LAB_DIR (run setup.sh)"; exit 1; }
cd "$LAB_DIR" || exit 1

if "$PY" compose_lint.py compose.yaml --expect-services web,orders-api,inventory-api,worker,postgres,cache,queue | grep -q '^FAIL'; then
  fail "static lint (run: python3 compose_lint.py compose.yaml --expect-services web,orders-api,inventory-api,worker,postgres,cache,queue)"
else
  pass "static lint: seven services, no version key, valid depends_on"
fi
if docker compose config -q 2>/dev/null; then pass "docker compose config accepts the file"; else fail "docker compose config reports errors"; fi

# every running service must report healthy (migrate is a one-shot job and is not listed by plain ps)
UNHEALTHY="$(docker compose ps --format '{{.Service}} {{.Health}}' 2>/dev/null | awk '$2 != "healthy" {print $1}' | tr '\n' ' ')"
COUNT="$(docker compose ps --format '{{.Service}}' 2>/dev/null | wc -l | tr -d ' ')"
if [ "$COUNT" -ge 7 ] && [ -z "$UNHEALTHY" ]; then pass "$COUNT services running and healthy"; else fail "services not healthy or missing: ${UNHEALTHY:-fewer than 7 running}"; fi

if docker compose ps -a --format '{{.Service}} {{.State}} {{.ExitCode}}' 2>/dev/null | grep -q '^migrate exited 0'; then
  pass "migrate job exited with code 0"
else
  fail "migrate job did not complete successfully"
fi

RESP="$(curl -fsS -m 5 -X POST -H 'Content-Type: application/json' -d '{"item":"latte","qty":1}' "$BASE/api/orders" 2>/dev/null || true)"
ID="$(printf '%s' "$RESP" | "$PY" -c 'import json,sys; print(json.load(sys.stdin)["id"])' 2>/dev/null || true)"
if [ -z "$ID" ]; then
  fail "POST $BASE/api/orders did not return an order id"
else
  STATUS=""
  for _ in $(seq 1 20); do
    STATUS="$(curl -fsS -m 5 "$BASE/api/orders/$ID" 2>/dev/null | "$PY" -c 'import json,sys; print(json.load(sys.stdin)["status"])' 2>/dev/null || true)"
    [ "$STATUS" = "CONFIRMED" ] && break
    sleep 0.5
  done
  if [ "$STATUS" = "CONFIRMED" ]; then pass "order $ID reached CONFIRMED within 10 s"; else fail "order $ID is ${STATUS:-unknown} after 10 s"; fi
fi
[ "$FAILS" -eq 0 ] && { echo "All checks passed."; exit 0; }
echo "$FAILS check(s) failed."; exit 1
