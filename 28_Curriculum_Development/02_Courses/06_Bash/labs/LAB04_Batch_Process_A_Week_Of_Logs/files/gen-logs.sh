#!/usr/bin/env bash
# gen-logs.sh DIR - write one week of deterministic Brewbase log files into DIR (C06-LAB04).
# Awkward on purpose: two files are gzip-compressed, two have spaces in their names, one has no
# trailing newline, and some INFO messages contain the word ERROR.
set -euo pipefail
dir=${1:?usage: gen-logs.sh DIR}
mkdir -p "$dir"
services=(orders web inventory payments)
messages=("request completed" "cache refreshed" "payment gateway timeout" "stock level low" "order queued")

# day_file DAY LINES -> log text on stdout (no trailing newline after the last line)
day_file() {
  local day=$1 lines=$2 j level svc msg sep=""
  for ((j = 1; j <= lines; j++)); do
    if (( (day * 7 + j) % 11 == 0 )); then level=ERROR
    elif (( (day + j) % 5 == 0 )); then level=WARN
    else level=INFO; fi
    svc=${services[(day + j) % ${#services[@]}]}
    msg=${messages[(day * j) % ${#messages[@]}]}
    (( j % 13 == 0 )) && msg="retrying after ERROR from upstream"
    printf '%s2026-11-%02dT%02d:%02d:%02dZ %s %s %s id=%d' "$sep" "$day" $((j % 24)) $(((j * 7) % 60)) $(((j * 13) % 60)) \
      "$level" "$svc" "$msg" $((day * 1000 + j))
    sep=$'\n'
  done
}

day_file 2 40 >"$dir/brewbase-2026-11-02.log";            echo >>"$dir/brewbase-2026-11-02.log"
day_file 3 55 | gzip -n >"$dir/brewbase-2026-11-03.log.gz.tmp"
day_file 4 33 >"$dir/brewbase 2026-11-04 (rotated).log";  echo >>"$dir/brewbase 2026-11-04 (rotated).log"
day_file 5 22 >"$dir/brewbase-2026-11-05.log"             # no trailing newline; last line is an ERROR
printf '\n2026-11-05T23:59:59Z ERROR orders final flush failed id=5999' >>"$dir/brewbase-2026-11-05.log"
{ day_file 6 61; echo; } | gzip -n >"$dir/brewbase-2026-11-06.log.gz"
day_file 7 18 >"$dir/brewbase-2026-11-07 old.log";        echo >>"$dir/brewbase-2026-11-07 old.log"
day_file 8 47 >"$dir/brewbase-2026-11-08.log";            echo >>"$dir/brewbase-2026-11-08.log"
# 2026-11-03 also needs its final newline inside the compressed data
{ gzip -dc "$dir/brewbase-2026-11-03.log.gz.tmp"; echo; } | gzip -n >"$dir/brewbase-2026-11-03.log.gz"
rm -f "$dir/brewbase-2026-11-03.log.gz.tmp"
