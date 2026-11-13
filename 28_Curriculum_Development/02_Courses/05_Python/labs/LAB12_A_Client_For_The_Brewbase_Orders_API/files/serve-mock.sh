#!/usr/bin/env bash
# serve-mock.sh start|stop|status [PORT] - run mock_orders_api.py in the background on 127.0.0.1:PORT.
# The PID is kept in /tmp/c05-mock-orders-PORT.pid and the request log in /tmp/c05-mock-orders-PORT.log.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PY="${PYTHON:-python3}"
action=${1:-status}
port=${2:-8070}
pidfile="/tmp/c05-mock-orders-$port.pid"
logfile="/tmp/c05-mock-orders-$port.log"
running() { [[ -f $pidfile ]] && kill -0 "$(cat "$pidfile")" 2> /dev/null; }
case $action in
  start)
    if running; then echo "mock already running on port $port (pid $(cat "$pidfile"))"; exit 0; fi
    nohup "$PY" "$here/mock_orders_api.py" --port "$port" > "$logfile" 2>&1 &
    echo $! > "$pidfile"
    for _ in $(seq 1 50); do
      if "$PY" -c 'import sys, urllib.request; urllib.request.urlopen(f"http://127.0.0.1:{sys.argv[1]}/healthz", timeout=1)' "$port" 2> /dev/null; then
        echo "mock orders-api running on http://127.0.0.1:$port (pid $(cat "$pidfile"), log $logfile)"; exit 0
      fi
      sleep 0.1
    done
    echo "mock did not start; see $logfile" >&2; exit 1 ;;
  stop)
    if running; then kill "$(cat "$pidfile")"; echo "mock on port $port stopped"; fi
    rm -f "$pidfile" ;;
  status)
    if running; then echo "running (pid $(cat "$pidfile"))"; else echo "not running"; exit 3; fi ;;
  *) echo "usage: $0 start|stop|status [PORT]" >&2; exit 2 ;;
esac
