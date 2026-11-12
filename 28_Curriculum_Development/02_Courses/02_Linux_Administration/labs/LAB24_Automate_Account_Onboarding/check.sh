#!/usr/bin/env bash
# C02-LAB24 check: test ~/lab24/onboard.sh (or LAB24_SCRIPT=path) with the checker's own CSV files.
#   bash check.sh            runs your script as root three times: test CSV, same CSV again, malformed CSV
#   bash check.sh --cleaned  confirm cleanup.sh removed the test accounts and groups
# Test accounts all start with "lab24"; they are removed first so every run starts clean.
# shellcheck disable=SC2015  # pass and fail always return 0
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
script=${LAB24_SCRIPT:-$HOME/lab24/onboard.sh}
fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }
as_root() { if ((EUID == 0)); then "$@"; else sudo "$@"; fi; }
test_users() { getent passwd | cut -d: -f1 | grep '^lab24' || true; }
remove_test_accounts() {
  local u g
  for u in $(test_users); do as_root userdel -r "$u" >/dev/null 2>&1 || true; done
  for g in lab24ops lab24dev; do getent group "$g" >/dev/null && as_root groupdel "$g"; done
  return 0
}

if [[ ${1:-} == --cleaned ]]; then
  [[ -z $(test_users) ]] && pass "no lab24 test accounts" || fail "test accounts remain: $(test_users | paste -sd' ')"
  if getent group lab24ops >/dev/null || getent group lab24dev >/dev/null; then fail "test groups remain"; else pass "no lab24 test groups"; fi
  exit $((fails > 0))
fi

# The script itself
[[ -f $script ]] || { echo "FAIL $script not found (run setup.sh, then write it)"; exit 1; }
[[ -x $script ]] && pass "script: $script is executable" || fail "script: not executable (chmod +x $script)"
first=$(head -n 1 "$script")
[[ $first == '#!/usr/bin/env bash' || $first == '#!/bin/bash' ]] && pass "script: shebang '$first'" \
                                                               || fail "script: first line '$first' is not a Bash shebang"
if command -v shellcheck >/dev/null; then
  if out=$(shellcheck "$script" 2>&1); then pass "shellcheck: no warnings"; else fail "shellcheck: $(grep -c '^In ' <<<"$out") finding(s); run: shellcheck $script"; fi
else
  fail "shellcheck: not installed (run setup.sh)"
fi

remove_test_accounts

# Run 1: create accounts
out1=$(as_root bash "$script" "$here/files/test-users.csv" 2>&1) && rc1=0 || rc1=$?
[[ $rc1 -eq 0 ]] && pass "run 1: exit status 0" || fail "run 1: exit status $rc1 (expected 0). Output: $(tail -n 3 <<<"$out1")"
declare -A grp=([lab24amir]=lab24ops [lab24bea]=lab24ops [lab24chen]=lab24dev)
declare -A name=([lab24amir]="Amir Haddad" [lab24bea]="Bea Novak" [lab24chen]="Chen Wei")
for u in lab24amir lab24bea lab24chen; do
  if ! entry=$(getent passwd "$u"); then fail "run 1: user $u was not created"; continue; fi
  IFS=: read -r _ _ _ _ gecos home shell <<<"$entry"
  id -nG "$u" | grep -qw "${grp[$u]}" && pass "run 1: $u is in ${grp[$u]}" || fail "run 1: $u is not in ${grp[$u]} (groups: $(id -nG "$u"))"
  [[ $gecos == "${name[$u]}" ]] && pass "run 1: $u full name '$gecos'" || fail "run 1: $u full name is '$gecos', expected '${name[$u]}'"
  as_root test -d "$home" && [[ $shell == /bin/bash ]] && pass "run 1: $u has home $home and shell $shell" \
                                                       || fail "run 1: $u home '$home' missing or shell '$shell' is not /bin/bash"
  maxd=$(as_root getent shadow "$u" | cut -d: -f5)
  [[ $maxd == 90 ]] && pass "run 1: $u password expires after 90 days" || fail "run 1: $u maximum password age is '${maxd:-unset}', expected 90"
done
grep -Eqi 'created|summary' <<<"$out1" && pass "run 1: prints what it did" || fail "run 1: prints no summary of what it did"

# Run 2: same file again must change nothing and still succeed
before=$(getent passwd | grep -c '^lab24' || true)
out2=$(as_root bash "$script" "$here/files/test-users.csv" 2>&1) && rc2=0 || rc2=$?
after=$(getent passwd | grep -c '^lab24' || true)
[[ $rc2 -eq 0 ]] && pass "run 2: exit status 0 (safe to run twice)" || fail "run 2: exit status $rc2 on the second run"
[[ $before == "$after" ]] && pass "run 2: no accounts added or removed" || fail "run 2: account count changed ($before -> $after)"
grep -Eqi 'skip|exist' <<<"$out2" && pass "run 2: reports existing users as skipped" || fail "run 2: no 'skip'/'exists' message for existing users"

# Run 3: malformed lines give a non-zero exit, valid lines are still processed
out3=$(as_root bash "$script" "$here/files/test-malformed.csv" 2>&1) && rc3=0 || rc3=$?
[[ $rc3 -ne 0 ]] && pass "run 3: malformed CSV gives exit status $rc3" || fail "run 3: malformed CSV gives exit status 0"
getent passwd lab24dana >/dev/null && pass "run 3: the valid line (lab24dana) was still processed" \
                                    || fail "run 3: lab24dana (a valid line) was not created"
getent passwd lab24eve lab24finn >/dev/null && fail "run 3: an account was created from a malformed line" \
                                            || pass "run 3: no accounts from malformed lines"
grep -Eqi 'line|error|malformed|invalid' <<<"$out3" && pass "run 3: explains the bad lines" || fail "run 3: no message about the bad lines"

if ((fails == 0)); then echo "All checks passed."; else echo "$fails check(s) failed."; fi
exit $((fails > 0))
