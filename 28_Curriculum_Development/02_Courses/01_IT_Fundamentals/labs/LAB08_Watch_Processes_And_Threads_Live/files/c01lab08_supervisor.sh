#!/usr/bin/env bash
# C01-LAB08: parent process of the ticket printer (written for this course).
# It starts the printer as its child, waits for it, and records how the child ended.
cd "$(dirname "$0")" || exit 1
mkdir -p .state
echo "$$" > .state/supervisor.pid
python3 c01lab08_ticket_printer.py &
child=$!
echo "$child" > .state/printer.pid
wait "$child"
status=$?
echo "$(date +%H:%M:%S) supervisor pid=$$: ticket printer (PID $child) ended with exit status $status" >> printer.log
