#!/usr/bin/env bash
# C12-LAB15 reference solution: replaces the four faulty settings (by installing the healthy file) and writes a sample incident note.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c12-lab15}"
[ -f "$LAB_DIR/compose.yaml" ] || { echo "run setup.sh first"; exit 1; }
cp "$HERE/files/solution_compose.yaml" "$LAB_DIR/compose.yaml"
cd "$LAB_DIR"
docker compose up -d --build
for _ in $(seq 1 90); do
  if [ "$(docker compose ps -q | wc -l)" -ge 7 ] && [ "$(docker compose ps --format '{{.Health}}' | grep -vc '^healthy$')" -eq 0 ]; then break; fi
  sleep 2
done
cat > incident.md <<'NOTE'
# Incident note: orders stuck in PENDING (SAMPLE SOLUTION)

## Symptom
Orders created through the web page stayed PENDING and never became CONFIRMED. The web page showed intermittent 502 errors when several orders were placed at the same time.

## Timeline
1. Placed an order: 201 PENDING, status never changed. Checked the request path service by service.
2. docker compose ps -a: the worker was in state Created, not running. inventory-api was unhealthy.
3. inventory-api answered /healthz but /readyz returned 503 because DROP_READINESS was set; the worker waits for a healthy inventory-api, so it never started.
4. After removing DROP_READINESS the worker started but logged a name resolution error for host "rabbitmq": the queue service is called "queue".
5. After correcting QUEUE_HOST the worker restarted repeatedly: WORKER_CRASH_RATE was set to 0.3, so it exited on about three messages in ten.
6. The 502 errors: web logs showed "upstream prematurely closed connection"; orders-api logged "database pool exhausted" because FAIL_DB_POOL_SIZE was 1.

## Causes
- inventory-api: DROP_READINESS set, readiness check failing, worker blocked by depends_on service_healthy.
- worker: QUEUE_HOST pointed at "rabbitmq" instead of "queue".
- worker: WORKER_CRASH_RATE=0.3 left in the configuration (a failure-injection switch).
- orders-api: FAIL_DB_POOL_SIZE=1 allowed one database request at a time; concurrent requests were dropped, which nginx reports as 502.

## Fix
Removed the three failure switches, corrected QUEUE_HOST, re-ran docker compose up -d. Verified with 20 orders placed four at a time: all 201, all CONFIRMED within seconds; docker compose ps shows every service healthy.

## Prevention
Keep failure-injection switches out of the base file (allow them only in a clearly named override); validate the service names used in configuration with a smoke test that places one order; alert on orders older than one minute that are still PENDING; make docker compose config output part of review.
NOTE
docker compose ps
