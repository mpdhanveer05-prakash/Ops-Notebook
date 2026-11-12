#!/bin/bash
# C02-LAB08: brewbase-reporter, a tiny service that appends a line to its log file every 5 seconds.
# It runs as the brewbase account (see brewbase-reporter.service) and exits with status 1 if it cannot write.
log=/var/log/brewbase-reporter/reporter.log
if ! echo "$(date -Is) reporter started as $(id -un)" >> "$log"; then
  echo "brewbase-reporter: FATAL cannot write $log as $(id -un)" >&2
  exit 1
fi
while sleep 5; do
  echo "$(date -Is) report ok" >> "$log" || exit 1
done
