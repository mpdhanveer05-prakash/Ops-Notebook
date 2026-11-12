#!/usr/bin/env bash
# A stand-in for a busy application: append one log line to DIR/writer.log every 0.2 seconds.
# Any failed write is recorded in /var/tmp/c02-lab15-writer.err, which is OUTSIDE the volume being grown,
# so check.sh can prove that growing the volume online never interrupted the writer.
# Usage: bash writer.sh DIR      (the lab runs it as a transient systemd unit: lab15-writer.service)
set -uo pipefail
dir=${1:?usage: writer.sh DIR}
err=/var/tmp/c02-lab15-writer.err
n=0
while true; do
  n=$((n + 1))
  if ! printf '%s order-log line %d %s\n' "$(date +%FT%T.%N)" "$n" "$(head -c 60 /dev/zero | tr '\0' 'x')" \
       >> "$dir/writer.log" 2>>"$err"; then
    echo "$(date +%FT%T) write $n failed" >> "$err"
  fi
  sleep 0.2
done
