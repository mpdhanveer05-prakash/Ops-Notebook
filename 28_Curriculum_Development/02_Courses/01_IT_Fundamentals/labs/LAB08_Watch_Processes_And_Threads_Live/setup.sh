#!/usr/bin/env bash
# C01-LAB08 setup: copy the lab programs to ~/c01-lab08 and start the hung ticket printer.
# Ubuntu 24.04. No sudo needed. Safe to run again: it stops an earlier run and starts fresh.
set -euo pipefail

LAB_DIR="${LAB_DIR:-$HOME/c01-lab08}"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PATTERN='c01lab08_(ticket_printer|supervisor|cpu_burner|memory_filler)'

for tool in python3 ps pgrep pkill setsid; do
  command -v "$tool" >/dev/null 2>&1 || { echo "setup: '$tool' is required but not installed" >&2; exit 1; }
done

# Stop anything left from an earlier run.
pkill -KILL -f "$PATTERN" 2>/dev/null || true
sleep 1

mkdir -p "$LAB_DIR/.state"
cp "$HERE"/files/c01lab08_* "$LAB_DIR"/
chmod +x "$LAB_DIR"/c01lab08_*
rm -f "$LAB_DIR/printer.log" "$LAB_DIR/burner.log" "$LAB_DIR/filler.log" "$LAB_DIR"/.state/*.pid
if [ -f "$LAB_DIR/answers.txt" ]; then
  mv "$LAB_DIR/answers.txt" "$LAB_DIR/answers.txt.bak"
fi
cp "$HERE/files/answers_template.txt" "$LAB_DIR/answers.txt"

# Start the supervisor in its own session so it keeps running after this script and the terminal end.
nohup setsid bash "$LAB_DIR/c01lab08_supervisor.sh" >/dev/null 2>&1 &

# Wait (up to 10 s) until the printer has written its first log line.
for _ in $(seq 1 20); do
  if [ -s "$LAB_DIR/.state/printer.pid" ] && grep -q "started 3 worker threads" "$LAB_DIR/printer.log" 2>/dev/null; then
    echo "setup: lab ready in $LAB_DIR; the ticket printer is running and hung."
    exit 0
  fi
  sleep 0.5
done
echo "setup: the ticket printer did not start; see $LAB_DIR/printer.log" >&2
exit 1
