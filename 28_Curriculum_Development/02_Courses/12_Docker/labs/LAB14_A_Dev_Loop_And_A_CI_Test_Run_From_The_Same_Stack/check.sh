#!/usr/bin/env bash
# C12-LAB14 check: static structure, secrets, the Compose Watch dev loop, and the CI test run with its exit code.
# It starts and stops the stack itself, so run it with nothing else using port 8080. Takes a few minutes.
set -uo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c12-lab14}"
FAILS=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; FAILS=$((FAILS + 1)); }
PY=python3; command -v python3 >/dev/null 2>&1 || PY=python
cd "$LAB_DIR" 2>/dev/null || { echo "FAIL no $LAB_DIR (run setup.sh)"; exit 1; }
for f in compose.yaml compose.override.yaml compose.ci.yaml; do
  [ -f "$f" ] || fail "missing $f"
done
[ "$FAILS" -eq 0 ] || exit 1

# --- static structure ---
if "$PY" compose_lint.py compose.yaml --expect-services web,orders-api,inventory-api,worker,postgres,cache,queue,psql | grep -q '^FAIL'; then
  fail "static lint of compose.yaml (python3 compose_lint.py compose.yaml)"
else
  pass "static lint of compose.yaml"
fi
if grep -q 'lab-only-db-password' compose.yaml compose.override.yaml compose.ci.yaml; then
  fail "the database password is still written in a Compose file"
else
  pass "no literal database password in the Compose files"
fi
if grep -q '^secrets:' compose.yaml && grep -q 'db_password' compose.yaml; then
  pass "top-level secrets element with db_password"
else
  fail "no db_password secret in compose.yaml"
fi
if "$PY" -c '
import sys, yaml
base = yaml.safe_load(open("compose.yaml"))
over = yaml.safe_load(open("compose.override.yaml"))
ok = "ports" not in base["services"]["web"] and bool(over["services"]["web"].get("ports"))
watch = (over["services"]["orders-api"].get("develop") or {}).get("watch") or []
ok = ok and {"sync", "sync+restart", "rebuild"} <= {w.get("action") for w in watch}
sys.exit(0 if ok else 1)
'; then
  pass "ports live in the override; watch rules use sync, sync+restart and rebuild"
else
  fail "ports must move to compose.override.yaml and orders-api needs sync, sync+restart and rebuild watch rules"
fi
if docker compose config --services | grep -qx psql; then fail "psql starts without --profile tools"; else pass "psql is hidden unless --profile tools is given"; fi
if docker compose --profile tools config --services | grep -qx psql; then pass "psql appears with --profile tools"; else fail "psql missing with --profile tools"; fi
if docker compose -f compose.yaml -f compose.ci.yaml config -q; then pass "CI file combination is valid"; else fail "docker compose -f compose.yaml -f compose.ci.yaml config reports errors"; fi

# --- the dev loop ---
docker compose down -v --remove-orphans >/dev/null 2>&1
docker compose up -d --build >/dev/null 2>&1
all_healthy() {
  [ "$(docker compose ps -q | wc -l)" -ge 7 ] && [ "$(docker compose ps --format '{{.Health}}' | grep -vc '^healthy$')" -eq 0 ]
}
for _ in $(seq 1 90); do all_healthy && break; sleep 2; done
if all_healthy; then pass "dev stack is up and healthy"; else fail "dev stack did not become healthy"; fi
ID_BEFORE="$(docker compose ps -q orders-api)"
docker compose watch --no-up > "$LAB_DIR/watch.log" 2>&1 &
WPID=$!
sleep 8
NEW="dev-$(date +%s)"
echo "$NEW" > sim/VERSION
GOT=""
for _ in $(seq 1 30); do
  GOT="$(curl -s -m 3 http://127.0.0.1:8080/api/version 2>/dev/null | "$PY" -c 'import json,sys; print(json.load(sys.stdin)["version"])' 2>/dev/null || true)"
  [ "$GOT" = "$NEW" ] && break
  sleep 1
done
kill "$WPID" >/dev/null 2>&1 || true
ID_AFTER="$(docker compose ps -q orders-api)"
if [ "$GOT" = "$NEW" ]; then pass "edit synced into the running service ($NEW)"; else fail "service still reports '${GOT:-nothing}' after the edit (see $LAB_DIR/watch.log)"; fi
if [ -n "$ID_BEFORE" ] && [ "$ID_BEFORE" = "$ID_AFTER" ]; then pass "same container before and after the edit (no rebuild, no recreate)"; else fail "the container was recreated by the edit"; fi

# --- the CI run ---
docker compose down -v --remove-orphans >/dev/null 2>&1
docker compose -f compose.yaml -f compose.ci.yaml run --rm tests
RC=$?
docker compose -f compose.yaml -f compose.ci.yaml down -v --remove-orphans >/dev/null 2>&1
if [ "$RC" -eq 0 ]; then pass "CI run: tests passed and the exit code is 0"; else fail "CI run exited with code $RC"; fi
[ "$FAILS" -eq 0 ] && { echo "All checks passed."; exit 0; }
echo "$FAILS check(s) failed."; exit 1
