#!/usr/bin/env bash
# canary-check.sh TAG: run TAG as a canary on green, send it traffic, ask Prometheus whether it looks healthy.
set -euo pipefail
. "$(dirname "$0")/common.sh"
TAG="${1:?usage: canary-check.sh TAG}"
JOB="${ANALYSIS_JOB:-orders}"
deploy_to green "$REG/orders-api:$TAG"
for _ in $(seq 1 30); do curl -fs -o /dev/null http://127.0.0.1:3202/readyz && break; sleep 1; done
sleep 7                                              # let Prometheus scrape the fresh counters once
for _ in $(seq 1 150); do curl -s -o /dev/null http://127.0.0.1:3201/orders; done     # baseline (stable = blue)
for _ in $(seq 1 300); do curl -s -o /dev/null http://127.0.0.1:3202/orders; done     # canary (green)
sleep 12
python3 tools/analyze_faulty.py --prom http://127.0.0.1:9090 --window 60 --job "$JOB"
