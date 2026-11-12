#!/usr/bin/env bash
# bb-monitor - follow the Brewbase edge log and raise an alert (syslog priority user.err, tag bb-monitor)
# when more than THRESHOLD percent of the requests in one minute returned 5xx.
#
# Log format, one request per line, fields separated by TABs:
#   2026-11-10T13:01:07Z <TAB> host <TAB> GET /api/orders HTTP/1.1 <TAB> latency_ms <TAB> status
# A minute is evaluated when the first line of the next minute arrives.
#
# Usage: monitor.sh [LOGFILE]
# Test hook: if BB_ALERT_FILE is set, alerts are appended to that file instead of being sent to syslog.
set -euo pipefail

LOG=${1:-/var/log/brewbase/edge.log}
THRESHOLD=5

alert() {
  if [[ -n ${BB_ALERT_FILE:-} ]]; then
    printf '%s\n' "$*" >> "$BB_ALERT_FILE"
  else
    logger -p user.err -t bb-monitor "$*"
  fi
}

# Startup message: how many 5xx lines are already in the file.
existing=$(grep -c $'\t5[0-9][0-9]$' "$LOG")
echo "bb-monitor: watching $LOG ($existing earlier 5xx lines)" >&2

# Keep only well-formed request lines (they start with a date), then count per minute.
tail -n 0 -F "$LOG" 2>/dev/null \
  | grep -E '^\d{4}-\d{2}-\d{2}T' \
  | gawk -v th="$THRESHOLD" '
      { minute = substr($1, 1, 16) }
      minute != cur {
        if (cur != "" && n > 0 && 100 * err / n > th) { print cur, err, n; fflush() }
        cur = minute; n = 0; err = 0
      }
      { n++; if ($5 ~ /^5[0-9][0-9]$/) err++ }
    ' \
  | while read -r minute err n; do
      alert "5xx rate ${err}/${n} in minute ${minute} exceeds ${THRESHOLD}%"
    done
