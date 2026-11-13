#!/usr/bin/env bash
# C16-LAB15 cleanup: stops the stand-in servers and deletes the working folder.
set -uo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c16-lab15}"
for f in db.pid store.pid; do
  if [ -f "$LAB_DIR/run/$f" ]; then
    pid=$(cat "$LAB_DIR/run/$f"); kill "$pid" 2>/dev/null || true
    # Git Bash on Windows: also ask Windows to end the process
    command -v taskkill >/dev/null 2>&1 && taskkill //F //PID "$(ps -p "$pid" -o winpid= 2>/dev/null | tr -d ' ' || echo 0)" >/dev/null 2>&1 || true
  fi
done
sleep 1
case "$LAB_DIR" in
  */c16-lab15|*/c16-lab15/) rm -rf "$LAB_DIR"; [ "${1:-}" = "--quiet" ] || echo "Stopped the servers and removed $LAB_DIR" ;;
  *) echo "Refusing to delete $LAB_DIR (not a c16-lab15 folder)"; exit 1 ;;
esac
