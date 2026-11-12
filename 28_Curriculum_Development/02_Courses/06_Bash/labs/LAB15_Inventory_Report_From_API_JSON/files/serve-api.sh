#!/usr/bin/env bash
# serve-api.sh - a local stub of the Brewbase inventory and orders APIs (C06-LAB15).
# Serves DIR over HTTP on 127.0.0.1:PORT with Python's built-in web server:
#   GET /inventory.json   GET /orders.json
# Usage: serve-api.sh start DIR [PORT]   |   serve-api.sh stop [PORT]      (default port 8065)
set -euo pipefail
cmd=${1:?usage: serve-api.sh start DIR [PORT] | stop [PORT]}
if [[ $cmd == start ]]; then
  dir=${2:?directory to serve}; port=${3:-8065}
  pidfile="${TMPDIR:-/tmp}/c06-lab15-api.$port.pid"
  if [[ -f $pidfile ]] && kill -0 "$(cat "$pidfile")" 2>/dev/null; then
    echo "stub already running on port $port"; exit 0
  fi
  python3 -m http.server "$port" --bind 127.0.0.1 --directory "$dir" > /dev/null 2>&1 &
  echo $! > "$pidfile"
  for _ in $(seq 1 50); do                       # wait up to 5 s for the port to answer
    if curl -fsS -o /dev/null "http://127.0.0.1:$port/"; then echo "stub serving $dir on http://127.0.0.1:$port"; exit 0; fi
    sleep 0.1
  done
  echo "stub did not start" >&2; exit 1
elif [[ $cmd == stop ]]; then
  port=${2:-8065}
  pidfile="${TMPDIR:-/tmp}/c06-lab15-api.$port.pid"
  if [[ -f $pidfile ]]; then kill "$(cat "$pidfile")" 2>/dev/null || true; rm -f "$pidfile"; fi
  echo "stub on port $port stopped"
else
  echo "usage: serve-api.sh start DIR [PORT] | stop [PORT]" >&2; exit 2
fi
