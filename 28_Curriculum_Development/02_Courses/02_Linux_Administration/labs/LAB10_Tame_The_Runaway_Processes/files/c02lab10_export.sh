#!/bin/bash
# C02-LAB10 'nightly export': a long job (about one hour) that you start in the foreground and must keep running
# after you log out. It writes progress only to export.log, so it does not depend on the terminal.
dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
log="$dir/export.log"
echo "export started (PID $$); progress goes to $log"
for i in $(seq 1 1200); do
  echo "$(date +%T) exported batch $i of 1200" >> "$log"
  sleep 3
done
echo "$(date +%T) export finished" >> "$log"
