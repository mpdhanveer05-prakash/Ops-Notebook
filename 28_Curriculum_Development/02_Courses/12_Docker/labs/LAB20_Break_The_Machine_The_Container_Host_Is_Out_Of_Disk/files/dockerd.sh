#!/usr/bin/env bash
# Start, stop or restart the isolated lab daemon (root only): dockerd.sh start|stop|restart|status
set -uo pipefail

CFG=/etc/c12lab20/daemon.json
RUNDIR=/run/c12lab20
LOG=/var/lib/c12lab20/dockerd.log
PIDFILE="$RUNDIR/docker.pid"

running() { [ -f "$PIDFILE" ] && kill -0 "$(cat "$PIDFILE")" 2>/dev/null; }

start() {
  running && { echo "lab daemon already running"; return 0; }
  mkdir -p "$RUNDIR"
  nohup dockerd --config-file "$CFG" >> "$LOG" 2>&1 &
  for _ in $(seq 1 60); do
    [ -S "$RUNDIR/docker.sock" ] && DOCKER_HOST="unix://$RUNDIR/docker.sock" docker info >/dev/null 2>&1 && { echo "lab daemon started"; return 0; }
    sleep 1
  done
  echo "lab daemon did not become ready; see $LOG" >&2
  return 1
}

stop() {
  running || { echo "lab daemon not running"; return 0; }
  kill "$(cat "$PIDFILE")"
  for _ in $(seq 1 60); do running || { echo "lab daemon stopped"; return 0; }; sleep 1; done
  echo "lab daemon did not stop in time" >&2
  return 1
}

case "${1:-}" in
  start) start ;;
  stop) stop ;;
  restart) stop && start ;;
  status) running && echo "running (pid $(cat "$PIDFILE"))" || echo "not running" ;;
  *) echo "usage: $0 start|stop|restart|status" >&2; exit 2 ;;
esac
