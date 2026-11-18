#!/usr/bin/env bash
# canary-check.sh TAG: run TAG as a canary on green, send it traffic, and ask Prometheus. Uses the full analysis,
# where no data, too few requests and bad numbers all fail.
set -euo pipefail
. "$(dirname "$0")/common.sh"
TAG="${1:?usage: canary-check.sh TAG}"
JOB="${ANALYSIS_JOB:-orders-api}"
digest="$(registry_digest "$TAG")"
[ -n "$digest" ] || { echo "no such tag in the registry: $TAG"; exit 1; }
deploy_to green "$REG/orders-api@$digest"
for _ in $(seq 1 30); do curl -fs -o /dev/null http://127.0.0.1:3202/readyz && break; sleep 1; done
sleep 7
for _ in $(seq 1 150); do curl -s -o /dev/null http://127.0.0.1:3201/orders; done
for _ in $(seq 1 300); do curl -s -o /dev/null http://127.0.0.1:3202/orders; done
sleep 12
python3 tools/analyze.py --prom http://127.0.0.1:9090 --window 60 --job "$JOB" --track canary --baseline stable
