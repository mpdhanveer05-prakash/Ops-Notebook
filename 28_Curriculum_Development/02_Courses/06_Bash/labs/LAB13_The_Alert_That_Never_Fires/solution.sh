#!/usr/bin/env bash
# C06-LAB13 reference solution: install the repaired monitor.sh and add a regression sample.
# The five fixes (each marked FIX n in the script):
#   1 grep -c returns 1 when the log has no 5xx yet -> set -e killed the script at startup
#   2 \d is PCRE; in grep -E it is a literal "d", so no line passed the filter
#   3 grep block-buffers when writing to a pipe -> --line-buffered
#   4 the log is TAB-separated and the request contains spaces -> awk -F'\t'
#   5 lines from the Windows host end in CR, so "503\r" never matched -> strip \r
set -euo pipefail
cd "$HOME/c06-lab13"
cat > monitor.sh <<'EOF'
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
# FIX 1: grep -c prints 0 and exits 1 when nothing matches; accept that, but still stop on errors (2).
existing=$(grep -c $'\t5[0-9][0-9]\r\?$' "$LOG" || [[ $? -eq 1 ]])
echo "bb-monitor: watching $LOG ($existing earlier 5xx lines)" >&2

# Keep only well-formed request lines (they start with a date), then count per minute.
# FIX 2: POSIX classes instead of \d.  FIX 3: --line-buffered so each line reaches awk at once.
# FIX 4: -F'\t' so the request (which contains spaces) stays one field.  FIX 5: strip a trailing CR.
tail -n 0 -F "$LOG" 2>/dev/null \
  | grep --line-buffered -E '^[0-9]{4}-[0-9]{2}-[0-9]{2}T' \
  | gawk -F'\t' -v th="$THRESHOLD" '
      { sub(/\r$/, "") }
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
EOF
chmod +x monitor.sh

# Regression sample: the burst from the Windows host that used to be missed (TAB-separated, CRLF),
# followed by one line of the next minute so the burst minute is evaluated. Expect exactly one alert.
mkdir -p samples
{
  for i in $(seq 0 99); do
    status=200; (( i % 5 == 0 )) && status=503
    printf '2026-11-10T13:03:%02dZ\tedge-win1\tPOST /api/orders HTTP/1.1\t%d\t%s\r\n' $((i % 60)) $((30 + i)) "$status"
  done
  printf '2026-11-10T13:04:00Z\tedge-win1\tGET /api/menu HTTP/1.1\t12\t200\r\n'
} > samples/regression.log
echo "installed the repaired monitor.sh and samples/regression.log"
