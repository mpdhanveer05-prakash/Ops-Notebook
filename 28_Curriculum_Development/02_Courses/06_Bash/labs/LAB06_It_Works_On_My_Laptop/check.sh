#!/usr/bin/env bash
# C06-LAB06 check: run the four scripts in ~/c06-lab06/bin the way the deploy does - directly, with a
# minimal environment (env -i) and as root (sudo env -i) - and check their output, plus the guards.
#   bash check.sh            the harness (after setup.sh it must FAIL; after your fixes it must PASS)
#   bash check.sh --cleaned  confirm cleanup.sh removed ~/c06-lab06
# Set LAB06_NO_SUDO=1 only on a machine without sudo: the root runs are then skipped (reported as INFO).
# shellcheck disable=SC2015  # pass and fail always return 0
set -euo pipefail
work="$HOME/c06-lab06"
bin="$work/bin"
fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }

if [[ ${1:-} == --cleaned ]]; then
  [[ -e $work ]] && fail "$work still exists" || pass "$work removed"
  exit $((fails > 0))
fi
[[ -d $bin ]] || { echo "FAIL $bin missing (run setup.sh)"; exit 1; }

modes=(env)
if [[ ${LAB06_NO_SUDO:-0} == 1 ]]; then echo "INFO LAB06_NO_SUDO=1: skipping the runs as root"
elif ((EUID == 0)) || sudo -n true 2>/dev/null; then modes+=(sudo)
else fail "sudo needs a password; run 'sudo -v' first (or LAB06_NO_SUDO=1 without sudo)"; fi

tmp=$(mktemp -d)
chmod 0755 "$tmp"
# shellcheck disable=SC2329  # called by the EXIT trap
cleanup() { if ((EUID == 0)) || [[ ${modes[*]} == *sudo* ]]; then sudo rm -rf "$tmp" 2>/dev/null || rm -rf "$tmp"; else rm -rf "$tmp"; fi; }
trap cleanup EXIT

# run MODE SCRIPT ARGS...: run like the deploy does; stdout to $tmp/out, stderr to $tmp/err
run() {
  local mode=$1 script=$2
  shift 2
  if [[ $mode == sudo ]]; then
    (cd / && sudo env -i PATH=/usr/bin:/bin LANG=C "$bin/$script" "$@") >"$tmp/out" 2>"$tmp/err"
  else
    (cd / && env -i PATH=/usr/bin:/bin HOME="$HOME" LANG=C "$bin/$script" "$@") >"$tmp/out" 2>"$tmp/err"
  fi
}
show() { printf '%s' "$(head -c 160 "$tmp/err" | tr '\r\n' '^ ')"; }

for mode in "${modes[@]}"; do
  run "$mode" disk-report.sh && rc=0 || rc=$?
  [[ $rc -eq 0 ]] && grep -Eqx 'disk-report: OK [0-9]+ filesystems' "$tmp/out" \
    && pass "[$mode] disk-report.sh" || fail "[$mode] disk-report.sh: exit $rc; stderr: $(show)"

  run "$mode" menu-count.sh && rc=0 || rc=$?
  [[ $rc -eq 0 && $(<"$tmp/out") == "menu-count: 4 items" ]] \
    && pass "[$mode] menu-count.sh" || fail "[$mode] menu-count.sh: exit $rc; stderr: $(show)"

  run "$mode" sync-status.sh && rc=0 || rc=$?
  [[ $rc -eq 0 && $(<"$tmp/out") == "sync-status: bbctl says OK" ]] \
    && pass "[$mode] sync-status.sh" || fail "[$mode] sync-status.sh: exit $rc; stderr: $(show)"

  out="$tmp/letters-$mode"
  run "$mode" welcome-letters.sh "$work/data/customers.txt" "$out" && rc=0 || rc=$?
  n=$(find "$out" -type f 2>/dev/null | wc -l)
  if [[ $rc -eq 0 && $n -eq 4 && -f "$out/Ben_O'Neil.txt" ]] \
     && grep -qx 'Dear Cafe Luna Ltd, welcome to Brewbase.' "$out/Cafe_Luna_Ltd.txt" 2>/dev/null; then
    pass "[$mode] welcome-letters.sh: 4 letters, names with spaces intact"
  else
    fail "[$mode] welcome-letters.sh: exit $rc, $n letter file(s) (expected 4); stderr: $(show)"
  fi
done

# Guards that stop the faults coming back
crlf=()
for f in "$bin"/*.sh; do [[ $(tr -dc '\r' <"$f" | wc -c) -eq 0 ]] || crlf+=("${f##*/}"); done
((${#crlf[@]} == 0)) && pass "no CRLF line endings in bin/" || fail "CR characters (Windows line endings) in: ${crlf[*]}"
grep -Eq '^\*\.sh[[:space:]].*eol=lf' "$work/.gitattributes" 2>/dev/null \
  && pass ".gitattributes keeps *.sh at LF" || fail "no $work/.gitattributes with '*.sh text eol=lf'"
posix_sh=$(command -v dash || echo sh)   # dash is /bin/sh on Ubuntu
(cd "$bin" && "$posix_sh" menu-count.sh) >/dev/null 2>"$tmp/err" && rc=0 || rc=$?
[[ $rc -eq 2 ]] && grep -qi bash "$tmp/err" && pass "menu-count.sh refuses to run under sh with a clear message (exit 2)" \
  || fail "sh menu-count.sh: exit $rc; expected exit 2 and a message saying it needs bash"
grep -q 'command -v' "$bin/sync-status.sh" && pass "sync-status.sh checks for its tool with command -v" \
  || fail "sync-status.sh has no 'command -v' guard for bbctl"
grep -q '[[:space:]]alias[[:space:]]' "$bin/sync-status.sh" && fail "sync-status.sh still relies on an alias" || true
if command -v shellcheck >/dev/null; then
  shellcheck "$bin"/*.sh >/dev/null 2>&1 && pass "shellcheck: no findings in bin/" || fail "shellcheck: findings; run shellcheck $bin/*.sh"
else fail "shellcheck: not installed"; fi

if ((fails == 0)); then echo "All checks passed."; else echo "$fails check(s) failed."; fi
exit $((fails > 0))
