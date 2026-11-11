#!/usr/bin/env bash
# C01-LAB08 reference solution: what a learner types, as a script. Ubuntu 24.04, no sudo.
set -euo pipefail

LAB_DIR="${LAB_DIR:-$HOME/c01-lab08}"
cd "$LAB_DIR"

# 1. Find the printer process and read its PID, parent, thread count and state.
pid="$(pgrep -f 'c01lab08_ticket_printer.py' | head -n 1 || true)"
if [ -z "$pid" ]; then
  echo "solution: the ticket printer is not running; run setup.sh first" >&2
  exit 1
fi
ppid="$(ps -o ppid= -p "$pid" | tr -d ' ')"
threads="$(ps -o nlwp= -p "$pid" | tr -d ' ')"
state="$(ps -o stat= -p "$pid" | tr -d ' ' | cut -c1)"
ps -o pid,ppid,nlwp,stat,cmd -p "$pid"

# 2. Run the CPU burner (short run) and the memory filler (small amounts).
python3 c01lab08_cpu_burner.py --workers 2 --seconds 3
python3 c01lab08_memory_filler.py --mib-per-step 50 --steps 2 --hold 1

# 3. Ask the printer politely to stop, then force it when it ignores the request.
kill -TERM "$pid"
sleep 2
signal_used=TERM
if kill -0 "$pid" 2>/dev/null; then
  kill -KILL "$pid"
  signal_used=KILL
fi
for _ in $(seq 1 20); do
  kill -0 "$pid" 2>/dev/null || break
  sleep 0.5
done
sleep 1   # give the supervisor a moment to write the exit status

# 4. Record the answers.
{
  echo "printer_pid=$pid"
  echo "printer_ppid=$ppid"
  echo "printer_threads=$threads"
  echo "printer_state=$state"
  echo "burner_children=2"
  echo "stop_signal=$signal_used"
} > answers.txt
echo "solution: answers written to $LAB_DIR/answers.txt"
