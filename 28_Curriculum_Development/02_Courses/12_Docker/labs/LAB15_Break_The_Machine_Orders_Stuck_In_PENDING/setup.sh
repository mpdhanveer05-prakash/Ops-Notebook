#!/usr/bin/env bash
# C12-LAB15 setup: starts the Brewbase stand-in stack with four hidden faults ("handed over by the previous on-call engineer").
# Needs Docker Engine with Compose v2 on Linux. Not run on the authoring machine (no Docker there).
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c12-lab15}"
docker compose version >/dev/null 2>&1 || { echo "Compose v2 not found"; exit 1; }

if [ -f "$LAB_DIR/compose.yaml" ]; then
  (cd "$LAB_DIR" && docker compose down -v --remove-orphans) >/dev/null 2>&1 || true
fi
mkdir -p "$LAB_DIR"
cp -r "$HERE/files/sim" "$HERE/files/web" "$LAB_DIR/"
cp "$HERE/files/compose_lint.py" "$LAB_DIR/"
cp "$HERE/files/broken_compose.yaml" "$LAB_DIR/compose.yaml"
cat > "$LAB_DIR/incident.md" <<'TEMPLATE'
# Incident note: orders stuck in PENDING

## Symptom
(What did users and the web page show? Since when? How did you reproduce it?)

## Timeline
(Each step: what you looked at, what you saw, what you concluded.)

## Causes
(One line per fault: service, setting, why it breaks the request path.)

## Fix
(What you changed, and how you verified it.)

## Prevention
(What would catch each fault earlier: tests, health checks, alerts, review rules.)
TEMPLATE

cd "$LAB_DIR" || exit 1
# Start the web tier first, then the worker; the worker will not start (read why in the README task list).
docker compose up -d --build web orders-api inventory-api >setup.log 2>&1 || true
docker compose up -d worker >>setup.log 2>&1 || true
echo "The stack was started from $LAB_DIR/compose.yaml. Users report: orders never confirm and the web page shows intermittent 502 errors."
echo "Start with the README, task 1. (Startup output was written to setup.log; read it only when you reach the matching step.)"
