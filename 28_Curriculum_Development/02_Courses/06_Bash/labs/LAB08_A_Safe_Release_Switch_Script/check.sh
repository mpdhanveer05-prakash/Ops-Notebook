#!/usr/bin/env bash
# C06-LAB08 check: exercise ~/c06-lab08/switch-release.sh (or LAB08_SCRIPT=path) against a local test server
# on 127.0.0.1:18089, in a fresh release layout per case:
#   1 the download fails twice, then works   2 two copies at once   3 killed mid-download
#   4 the version does not exist             5 the same version again   6 --dry-run
# After every case, current must point to a complete release and no temporary files may remain.
#   bash check.sh            the harness
#   bash check.sh --cleaned  confirm cleanup.sh removed ~/c06-lab08
# shellcheck disable=SC2015  # pass and fail always return 0
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
script=${LAB08_SCRIPT:-$HOME/c06-lab08/switch-release.sh}
port=18089
fails=0 server_pid=""
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }

if [[ ${1:-} == --cleaned ]]; then
  [[ -e $HOME/c06-lab08 ]] && fail "$HOME/c06-lab08 still exists" || pass "$HOME/c06-lab08 removed"
  exit $((fails > 0))
fi
[[ -f $script ]] || { echo "FAIL $script not found (run setup.sh, then write it)"; exit 1; }

tmp=$(mktemp -d)
stop_server() { if [[ -n $server_pid ]]; then kill "$server_pid" 2>/dev/null || true; wait "$server_pid" 2>/dev/null || true; server_pid=""; fi; }
# shellcheck disable=SC2329  # called by the EXIT trap
finish() { stop_server; rm -rf "$tmp"; }
trap finish EXIT

# start_server ARGS...: (re)start the test server with the given options, wait until it answers
start_server() {
  stop_server
  : >"$tmp/server.log"
  python3 "$here/files/release_server.py" "$tmp/dist" "$port" --log "$tmp/server.log" "$@" &
  server_pid=$!
  local _
  for _ in $(seq 1 40); do
    curl -s -o /dev/null --max-time 1 "http://127.0.0.1:$port/" 2>/dev/null && { : >"$tmp/server.log"; return 0; }
    sleep 0.25
  done
  echo "FAIL test server did not start on port $port"; exit 1
}
# layout NAME: a fresh release root with current -> releases/1.0.0; prints its path
layout() { local r="$tmp/$1/brewbase-web"; bash "$here/files/make-dist.sh" "$tmp/dist" "$r"; printf '%s\n' "$r"; }
# switch ROOT ARGS...: run the script against ROOT and the test server (fast retries)
switch() {
  local root=$1
  shift
  BB_WEB_ROOT=$root BB_RELEASE_URL="http://127.0.0.1:$port" BB_BACKOFF=0.2 BB_RETRIES=4 BB_TIMEOUT=10 \
    bash "$script" "$@"
}
current_of() { readlink "$1/current" 2>/dev/null || echo none; }
# healthy ROOT CASE: current points to a complete release and no temporary files remain
healthy() {
  local root=$1 name=$2 cur leftovers
  cur=$(current_of "$root")
  [[ -f $root/$cur/index.html ]] && pass "$name: current -> $cur is a complete release" \
                                 || fail "$name: current -> $cur is missing or incomplete"
  leftovers=$(find "$root" -mindepth 1 -maxdepth 1 -name '.*' ! -name '.switch.lock' | head -n 3)
  [[ -z $leftovers ]] && pass "$name: no temporary files left" || fail "$name: leftovers: $leftovers"
}

bash "$here/files/make-dist.sh" "$tmp/dist" "$tmp/seed/brewbase-web" >/dev/null

# 1 download fails twice, then succeeds
r=$(layout retry)
start_server --fail-first 2
switch "$r" 1.1.0 >"$tmp/out" 2>"$tmp/err" && rc=0 || rc=$?
n=$(grep -c . "$tmp/server.log" || true)
[[ $rc -eq 0 && $(current_of "$r") == releases/1.1.0 ]] && pass "1 retries: switched to 1.1.0 after $n requests" \
  || fail "1 retries: exit $rc, current -> $(current_of "$r") (stderr: $(tail -n 1 "$tmp/err"))"
((n == 3)) && pass "1 retries: exactly 3 download attempts" || fail "1 retries: $n requests to the server (expected 3)"
grep -qx 'BB_VERSION=1.1.0' "$r/releases/1.1.0/config.env" 2>/dev/null && pass "1 config.env generated with BB_VERSION=1.1.0" \
  || fail "1 releases/1.1.0/config.env missing or without the line BB_VERSION=1.1.0"
healthy "$r" "1 retries"

# 2 two copies at once: one switches, the other refuses (exit 3) without waiting
r=$(layout parallel)
start_server --delay 3
switch "$r" 1.1.0 >"$tmp/outA" 2>"$tmp/errA" &
a=$!
sleep 1
switch "$r" 1.2.0 >"$tmp/outB" 2>"$tmp/errB" && rcB=0 || rcB=$?
wait "$a" && rcA=0 || rcA=$?
[[ $rcA -eq 0 && $rcB -eq 3 ]] && pass "2 parallel: first exit 0, second refused with exit 3" \
  || fail "2 parallel: first exit $rcA (expected 0), second exit $rcB (expected 3)"
grep -qi 'another' "$tmp/errB" && pass "2 parallel: second explains that another switch is running" \
  || fail "2 parallel: second run's message does not mention another switch: $(head -n 1 "$tmp/errB")"
healthy "$r" "2 parallel"

# 3 killed during the download: nothing changes, nothing is left behind, the lock is released
r=$(layout killed)
start_server --delay 4
switch "$r" 1.2.0 >"$tmp/out" 2>"$tmp/err" &
k=$!
sleep 1.5
kill -TERM "$k"
wait "$k" && rc=0 || rc=$?
[[ $rc -ne 0 && $(current_of "$r") == releases/1.0.0 && ! -e $r/releases/1.2.0 ]] \
  && pass "3 killed: exit $rc, current still releases/1.0.0, no partial release" \
  || fail "3 killed: exit $rc, current -> $(current_of "$r"), releases: $(find "$r/releases" -mindepth 1 -maxdepth 1 -printf '%f ')"
healthy "$r" "3 killed"
start_server
switch "$r" 1.1.0 >/dev/null 2>&1 && pass "3 killed: lock released, the next switch works" || fail "3 killed: next switch failed (stale lock?)"

# 4 version that does not exist: fails after the retries, changes nothing
r=$(layout missing)
start_server
switch "$r" 9.9.9 >"$tmp/out" 2>"$tmp/err" && rc=0 || rc=$?
[[ $rc -ne 0 && $(current_of "$r") == releases/1.0.0 ]] && pass "4 missing version: exit $rc, current unchanged" \
  || fail "4 missing version: exit $rc, current -> $(current_of "$r")"
healthy "$r" "4 missing"

# 5 same version again: idempotent
r=$(layout again)
: >"$tmp/server.log"
switch "$r" 1.0.0 >"$tmp/out" 2>"$tmp/err" && rc=0 || rc=$?
[[ $rc -eq 0 && $(current_of "$r") == releases/1.0.0 && ! -s $tmp/server.log ]] \
  && pass "5 already current: exit 0, no download" || fail "5 already current: exit $rc or it downloaded again"

# 6 dry run changes nothing
switch "$r" --dry-run 1.2.0 >"$tmp/out" 2>"$tmp/err" && rc=0 || rc=$?
[[ $rc -eq 0 && $(current_of "$r") == releases/1.0.0 && ! -e $r/releases/1.2.0 ]] \
  && pass "6 dry run: exit 0, nothing changed" || fail "6 dry run: exit $rc or something changed"

# 7 usage
switch "$r" not-a-version >/dev/null 2>&1 && rc=0 || rc=$?
[[ $rc -eq 2 ]] && pass "7 invalid version: exit 2" || fail "7 invalid version: exit $rc (expected 2)"

if command -v shellcheck >/dev/null; then
  shellcheck "$script" >/dev/null 2>&1 && pass "shellcheck: no findings" || fail "shellcheck: findings; run shellcheck $script"
else fail "shellcheck: not installed"; fi

if ((fails == 0)); then echo "All checks passed."; else echo "$fails check(s) failed."; fi
exit $((fails > 0))
