#!/usr/bin/env bash
# C16-LAB13 cleanup: stop moto and the gateway, delete the lab folder (and with it all stored objects).
set -euo pipefail
base=${C16_LAB13_DIR:-$HOME/c16-lab13}
for f in gateway.pid moto.pid; do
  if [[ -f $base/$f ]]; then
    pid=$(cat "$base/$f")
    kill "$pid" 2>/dev/null || true
    # Git Bash on Windows: the PID above is an MSYS PID; ask Windows to end the process too
    command -v taskkill >/dev/null 2>&1 && taskkill //F //PID "$(ps -p "$pid" -o winpid= 2>/dev/null | tr -d ' ' || echo 0)" >/dev/null 2>&1 || true
  fi
done
sleep 1
rm -rf "$base"
echo "Stopped the servers and removed $base"
