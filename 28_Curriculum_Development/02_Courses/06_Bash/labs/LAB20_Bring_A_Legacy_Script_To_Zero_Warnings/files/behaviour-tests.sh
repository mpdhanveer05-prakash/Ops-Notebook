#!/usr/bin/env bash
# behaviour-tests.sh SCRIPT - what provision.sh must keep doing after the clean-up (C06-LAB20).
# Prints PASS/FAIL lines; exits 0 only if every case passes.
# shellcheck disable=SC2015  # "test && ok || bad" is safe: ok and bad always return 0
set -euo pipefail
script=$(readlink -f -- "${1:?usage: behaviour-tests.sh path/to/provision.sh}")
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
fails=0
ok() { echo "PASS $*"; }
bad() {
  echo "FAIL $*"
  fails=$((fails + 1))
}
expect() { # expect DESCRIPTION WANTED_STATUS COMMAND...
  local d=$1 want=$2 rc=0
  shift 2
  "$@" >"$tmp/out" 2>"$tmp/err" || rc=$?
  if ((rc == want)); then ok "$d (exit $rc)"; else bad "$d: exit $rc, expected $want; stderr: $(head -c 200 "$tmp/err")"; fi
}

expect "no arguments is a usage error" 2 bash "$script"
expect "-h prints usage" 0 bash "$script" -h
grep -q '^usage:' "$tmp/out" && ok "-h output starts with usage:" || bad "-h output has no usage line"
expect "unknown option is a usage error" 2 bash "$script" -x "$tmp/r0"

expect "default services" 0 bash "$script" "$tmp/r1"
for s in orders menu inventory; do
  [[ -f $tmp/r1/$s/etc/$s.conf ]] && ok "$s.conf created" || bad "$s.conf missing"
done
grep -qx 'port=3001' "$tmp/r1/menu/etc/menu.conf" && ok "menu port is 3001" || bad "menu port wrong"
grep -q '^total: 6 file(s)' "$tmp/out" && ok "summary counts 6 files (3 configs + 3 templates)" || bad "summary wrong: $(tail -n1 "$tmp/out")"

expect "root with spaces" 0 bash "$script" "$tmp/with space" orders
[[ -f "$tmp/with space/orders/etc/orders.conf" ]] && ok "config written under a path with spaces" ||
  bad "no config under a path with spaces"
grep -qx "log_dir=$tmp/with space/orders/log" "$tmp/with space/orders/etc/orders.conf" 2>/dev/null && ok "log_dir keeps the space" ||
  bad "log_dir wrong"

expect "dry run" 0 bash "$script" -n "$tmp/r2" orders
[[ ! -e $tmp/r2 ]] && ok "dry run creates nothing" || bad "dry run created $tmp/r2"
grep -q '^DRY: mkdir -p' "$tmp/out" && ok "dry run prints DRY lines" || bad "dry run printed no DRY lines"

expect "bad service name" 2 bash "$script" "$tmp/r3" 'Bad Name'

mkdir -p "$tmp/r4/orders/log" "$tmp/elsewhere"
touch "$tmp/r4/orders/log/a.old" "$tmp/elsewhere/keep.old"
(cd "$tmp/elsewhere" && bash "$script" "$tmp/r4" orders >/dev/null 2>&1) || true
[[ ! -e $tmp/r4/orders/log/a.old ]] && ok "old logs removed" || bad "old log not removed"
[[ -e $tmp/elsewhere/keep.old ]] && ok "files outside ROOT untouched" || bad "deleted a file outside ROOT"

exit $((fails > 0))
