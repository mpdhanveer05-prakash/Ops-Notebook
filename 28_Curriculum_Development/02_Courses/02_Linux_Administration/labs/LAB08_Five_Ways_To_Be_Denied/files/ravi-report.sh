#!/bin/bash
# C02-LAB08: Ravi's long-running report job. It stands in for a job Ravi left running in his login session.
# Every 10 seconds it tries to read the daily sales report and writes the result to its journal.
report=/srv/brewbase-sales/daily.csv
while true; do
  if head -n 1 "$report" >/dev/null 2>&1; then
    echo "OK read $report"
  else
    echo "DENIED reading $report (this process has groups: $(id -Gn))"
  fi
  sleep 10
done
