#!/usr/bin/env bash
# C01-LAB12 cleanup: stop every brewbase-mini and test-site process the lab started, then remove ~/brewbase-mini.
# Copy brewbase_mini.py elsewhere first if you want to keep your /hours version. Ubuntu 24.04, no sudo needed.
set -euo pipefail

work="$HOME/brewbase-mini"
port_open() { (exec 3<>"/dev/tcp/127.0.0.1/$1") 2>/dev/null; }

if [[ -f "$work/.lab12/decoy.pid" ]]; then
  kill "$(cat "$work/.lab12/decoy.pid")" 2>/dev/null && echo "stopped the test site" || true
fi
pkill -f "http.server 8080 --bind 0.0.0.0 --directory $work/old-test-site" 2>/dev/null || true
pkill -f 'python3[^ ]* .*brewbase_mini\.py' 2>/dev/null && echo "stopped brewbase-mini" || true
for port in 8080 8081; do
  for _ in $(seq 50); do port_open "$port" || break; sleep 0.1; done
done
rm -rf "$work"
echo "removed $work"
