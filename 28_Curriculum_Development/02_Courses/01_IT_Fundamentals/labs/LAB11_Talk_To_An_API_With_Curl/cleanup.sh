#!/usr/bin/env bash
# C01-LAB11 cleanup: stop the two servers started by setup.sh and remove ~/c01-lab11.
# Copy requests.txt somewhere else first if you want to keep it. Ubuntu 24.04, no sudo needed.
set -euo pipefail

work="$HOME/c01-lab11"
for name in static-json brewbase-mini; do
  pidfile="$work/$name.pid"
  if [[ -f "$pidfile" ]] && kill "$(cat "$pidfile")" 2>/dev/null; then
    echo "stopped $name (pid $(cat "$pidfile"))"
  fi
done
for port in 8000 8080; do  # wait up to 5 s for each port to close
  for _ in $(seq 50); do (exec 3<>"/dev/tcp/127.0.0.1/$port") 2>/dev/null || break; sleep 0.1; done
done
rm -rf "$work"
echo "removed $work"
