#!/usr/bin/env bash
# C05-LAB15 contract test: runs a brewctl command line against a mock orders-api and checks exit codes and output streams.
#   BREWCTL_CMD="python -m brewctl.cli" bash contract.sh [path/to/access.log]
# BREWCTL_CMD is word-split on purpose, so it may be several words. Prints PASS/FAIL per case; exits 1 on any FAIL.
set -uo pipefail
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
cmd=${BREWCTL_CMD:?set BREWCTL_CMD, e.g. "python -m brewctl.cli"}
log=${1:-data/access.log}
py=${PYTHON:-python3}
port=${CONTRACT_PORT:-3110}
good=http://127.0.0.1:$port
notready=http://127.0.0.1:$((port + 1))
dead=http://127.0.0.1:$((port + 2))   # nothing listens here
fails=0

"$py" "$here/mock_orders_api.py" "$port" >/dev/null &
p1=$!
MOCK_READY=0 "$py" "$here/mock_orders_api.py" $((port + 1)) >/dev/null &
p2=$!
tmp=$(mktemp -d)
trap 'kill $p1 $p2 2>/dev/null; rm -rf "$tmp"' EXIT
for _ in $(seq 1 50); do
  curl -fs "$good/healthz" >/dev/null 2>&1 && curl -fs "$notready/healthz" >/dev/null 2>&1 && break
  sleep 0.2
done

export BREWCTL_TOKEN=contract-token
export BREWCTL_API=$good
export XDG_CONFIG_HOME=$tmp/none     # no user config file can leak into the test
unset BREWCTL_OUTPUT BREWCTL_TIMEOUT BREWCTL_CONFIG NO_COLOR

# expect NAME EXPECTED_CODE [ARGS...]: stdout goes to $tmp/out, stderr to $tmp/err
expect() {
  local name=$1 want=$2
  shift 2
  local unset_args=() v
  for v in ${UNSET:-}; do unset_args+=(-u "$v"); done
  # stdin is an empty pipe, never a terminal; UNSET="NAME ..." removes variables for this one case
  # shellcheck disable=SC2086
  printf '' | env "${unset_args[@]}" $cmd "$@" >"$tmp/out" 2>"$tmp/err"
  local got=${PIPESTATUS[1]}
  if [[ $got -eq $want ]]; then echo "PASS $name (exit $got)"; else echo "FAIL $name: exit $got, wanted $want"; fails=$((fails + 1)); fi
}
ok() { if "$@"; then echo "PASS   ... $DESC"; else echo "FAIL   ... $DESC"; fails=$((fails + 1)); fi; }
DESC=""

expect "version" 0 --version
expect "help documents every command" 0 --help
DESC="--help mentions orders, health and logs"; ok grep -q "orders" "$tmp/out"; ok grep -q "health" "$tmp/out"; ok grep -q "logs" "$tmp/out"

expect "logs report, 1.0% errors is WARN not failure" 0 --output json logs report "$log"
DESC="stdout is valid JSON with status WARN"; ok bash -c "'$py' -c 'import json,sys; assert json.load(open(sys.argv[1]))[\"status\"]==\"WARN\"' '$tmp/out'"
expect "logs report, CRIT fails the check" 1 logs report "$log" --warn 0.1 --crit 0.5
expect "logs report, missing file is bad input" 2 logs report /nonexistent/access.log
expect "logs report, warn above crit is bad input" 2 logs report "$log" --warn 9 --crit 5
expect "unknown command is bad input" 2 frobnicate

expect "orders list, table" 0 orders list
DESC="table lists order 101"; ok grep -q 101 "$tmp/out"
expect "orders list, json" 0 --output json orders list --status PENDING
DESC="JSON holds three PENDING orders across two pages"
ok bash -c "'$py' -c 'import json,sys; d=json.load(open(sys.argv[1])); assert [o[\"id\"] for o in d]==[101,102,105], d' '$tmp/out'"
UNSET=BREWCTL_TOKEN expect "orders list without a token is bad input" 2 orders list
BREWCTL_TOKEN= expect "empty token is bad input" 2 orders list
expect "orders list, API unreachable" 3 --api "$dead" --timeout 1 orders list
DESC="nothing on stdout when the API is unreachable"; ok test ! -s "$tmp/out"
DESC="error message went to stderr"; ok grep -q "cannot reach" "$tmp/err"

expect "cancel --dry-run changes nothing" 0 orders cancel 101 --dry-run
expect "list still shows 101 PENDING" 0 --output json orders list --status PENDING
DESC="101 is still PENDING"; ok grep -q '"id": 101' "$tmp/out"
expect "cancel without --yes and without a terminal is refused" 2 orders cancel 101
expect "cancel with a non-numeric ID is bad input" 2 orders cancel abc --yes
expect "cancel one order" 0 orders cancel 101 --yes
expect "cancel, one fails (409) and one works: partial failure" 1 orders cancel 103 105 --yes
expect "cancel, every ID fails" 3 orders cancel 103 999 --yes
expect "--quiet success prints nothing" 0 --quiet orders cancel 102 --yes
DESC="stdout empty with --quiet"; ok test ! -s "$tmp/out"
echo 104 | $cmd orders cancel - --yes >"$tmp/out" 2>"$tmp/err"
got=$?
if [[ $got -eq 0 ]]; then echo "PASS cancel IDs read from stdin (exit 0)"; else echo "FAIL cancel IDs from stdin: exit $got"; fails=$((fails + 1)); fi

expect "health, both endpoints ok" 0 health
expect "health, /readyz answers 503" 1 --api "$notready" health
expect "health, API unreachable" 3 --api "$dead" --timeout 1 health

# precedence: flag > env > config file > default
printf 'api = "%s"\n' "$dead" >"$tmp/bad.toml"
UNSET=BREWCTL_API expect "config file alone (points at a dead port)" 3 --config "$tmp/bad.toml" --timeout 1 health
BREWCTL_API=$good expect "environment beats the config file" 0 --config "$tmp/bad.toml" health
BREWCTL_API=$dead expect "flag beats the environment" 0 --api "$good" health
BREWCTL_OUTPUT=xml expect "invalid BREWCTL_OUTPUT is bad input" 2 health

echo
if [[ $fails -eq 0 ]]; then echo "contract: all checks passed"; else echo "contract: $fails check(s) failed"; fi
exit $((fails > 0))
