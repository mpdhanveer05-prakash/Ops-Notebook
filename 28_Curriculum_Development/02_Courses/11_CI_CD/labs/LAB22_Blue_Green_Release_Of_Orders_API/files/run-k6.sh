#!/usr/bin/env bash
# Run the k6 load script in a container on the host network: run-k6.sh DURATION [BASE]
# Exit status is k6's: non-zero when the failure threshold is crossed.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec docker run --rm --network host -v "$HERE:/scripts:ro" \
  -e "DURATION=${1:-60s}" -e "BASE=${2:-http://127.0.0.1:8080}" -e "RATE=${RATE:-20}" \
  "${K6_IMAGE:-grafana/k6:latest}" run --quiet /scripts/load.js
