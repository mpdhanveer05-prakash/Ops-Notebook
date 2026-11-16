#!/usr/bin/env bash
# Usage: measure_stop.sh <label> <image> [extra docker run args...]
# Starts c12-lab04-<label>, waits until it logs "listening", times "docker stop" and prints: label,seconds,exit_code
set -euo pipefail
label="$1"; image="$2"; shift 2
name="c12-lab04-$label"
docker rm -f "$name" >/dev/null 2>&1 || true
docker run -d --name "$name" "$@" "$image" >/dev/null
for _ in $(seq 1 40); do
  if docker logs "$name" 2>&1 | grep -q listening; then break; fi
  sleep 0.25
done
start="$(date +%s.%N)"
docker stop "$name" >/dev/null
end="$(date +%s.%N)"
secs="$(awk -v s="$start" -v e="$end" 'BEGIN { printf "%.1f", e - s }')"
code="$(docker inspect --format '{{.State.ExitCode}}' "$name")"
docker rm "$name" >/dev/null
echo "$label,$secs,$code"
