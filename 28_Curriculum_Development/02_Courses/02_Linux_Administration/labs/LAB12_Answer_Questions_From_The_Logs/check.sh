#!/usr/bin/env bash
# C02-LAB12 check: persistent journal, the eight answers (compared as SHA-256 hashes, so this file does not
# reveal them), and a rotated, compressed log set.
#   sudo bash check.sh            check your work (re-runs itself with sudo)
#   sudo bash check.sh --cleaned  confirm cleanup.sh removed the lab's files
# Prints PASS/FAIL lines; exits 0 only if everything passes.
set -euo pipefail
[[ $EUID -eq 0 ]] || exec sudo bash "$0" "$@"
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
J=/var/lib/c02-lab12/brewbase-day.journal
fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }

if [[ ${1:-} == --cleaned ]]; then
  for p in /var/lib/c02-lab12 /etc/logrotate.d/brewbase /etc/systemd/journald.conf.d/50-c02-persistent.conf \
           "$here/answers.txt"; do
    [[ -e $p ]] && fail "$p still exists" || pass "$p is gone"
  done
  exit $((fails > 0))
fi

[[ -f $J ]] || { echo "FAIL $J not found: run setup.sh first"; exit 1; }
boots=$(journalctl --file "$J" --list-boots --no-pager 2>/dev/null | grep -cE '^ *-?[0-9]+ +[0-9a-f]{32}' || true)
[[ $boots == 2 ]] && pass "the synthetic journal holds 2 boots" || fail "the synthetic journal holds '$boots' boots (expected 2): rerun setup.sh"

# Part 1: persistent journal with a size limit.
storage=$(grep -hsE '^\s*Storage=' /etc/systemd/journald.conf /etc/systemd/journald.conf.d/*.conf | tail -n 1 | cut -d= -f2 | tr -d ' ' || true)
[[ $storage == persistent ]] && pass "journald Storage=persistent" || fail "journald Storage is '${storage:-auto (default)}', expected persistent"
maxuse=$(grep -hsE '^\s*SystemMaxUse=' /etc/systemd/journald.conf /etc/systemd/journald.conf.d/*.conf | tail -n 1 | cut -d= -f2 | tr -d ' ' || true)
[[ -n $maxuse ]] && pass "journald SystemMaxUse=$maxuse" || fail "no SystemMaxUse= limit set"
[[ -d /var/log/journal ]] && pass "/var/log/journal exists" || fail "/var/log/journal does not exist"
probe="c02lab12-probe-$$"
logger -t c02-lab12 "$probe"
sleep 1
if journalctl -D /var/log/journal --no-pager -q -t c02-lab12 2>/dev/null | grep -q "$probe"; then
  pass "a new test entry reached the persistent journal in /var/log/journal"
else
  fail "a new test entry did not reach /var/log/journal (restart systemd-journald, then journalctl --flush)"
fi

# Part 2: the eight answers.
expected=(
  765a1fbf831486247ba3bda9f8400f21ad075d71cb87cc6e2861593e80611260   # q1
  d4735e3a265e16eee03f59718b9b5d03019c07d8b6c51f90da3a666eec13ab35   # q2
  19581e27de7ced00ff1ce50b2047e7a567c76b1cbaebabe5ef03f7c3017bb5b7   # q3
  eb4b2dd34d5ba9aff5f39480c21f10aff75f58d1bfe56c0d153cb60b63533992   # q4
  ac1964eb089654e01f7bfb4871e0cd31ea4d2aa6e6e48774b6b9917b1341dbf6   # q5
  f8be3bd172cc24dd3f3bc10a23defe1ae44ecf5a07c9acfc502041683a62410c   # q6
  c790085da017df8a20e922d4055a88792995c1cd8b7795eb494a9cb8f5924ebe   # q7
  7902699be42c8a8e46fbbb4501726517e86b22c56a189f7625a6da49081b2451   # q8
)
norm() {   # lower case, no spaces or CR, no trailing ".service", HH:MM:SS -> HH:MM
  local v
  v=$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]' | tr -d ' \r')
  v=${v%.service}
  [[ $v =~ ^([0-9]{2}:[0-9]{2}):[0-9]{2}$ ]] && v=${BASH_REMATCH[1]}
  printf '%s' "$v"
}
for i in 1 2 3 4 5 6 7 8; do
  raw=$(sed -n "s/^q$i=//p" "$here/answers.txt" 2>/dev/null | head -n 1)
  got=$(norm "$raw" | sha256sum | cut -c1-64)
  [[ $got == "${expected[$((i - 1))]}" ]] && pass "q$i is correct" || fail "q$i ('$raw') is not correct"
done

# Part 3: logrotate policy and a forced rotation.
policy=/etc/logrotate.d/brewbase
if [[ -f $policy ]]; then
  pass "$policy exists"
  grep -q '/var/log/brewbase/\*\.log' "$policy" && pass "it covers /var/log/brewbase/*.log" || fail "it does not cover /var/log/brewbase/*.log"
  grep -qE '^\s*rotate\s+[0-9]+' "$policy" && pass "it keeps a fixed number of old logs (rotate N)" || fail "no 'rotate N' line"
  grep -qE '^\s*compress\b' "$policy" && pass "it compresses old logs" || fail "no 'compress' line"
  logrotate -d "$policy" >/dev/null 2>&1 && pass "logrotate -d accepts the policy" || fail "logrotate -d reports an error in the policy"
else
  fail "no $policy"
fi
for f in menu access; do
  gz=/var/log/brewbase/$f.log.1.gz
  if [[ -f $gz ]] && gzip -t "$gz" 2>/dev/null && zcat "$gz" | grep -q 'C02-LAB12 marker'; then
    pass "$gz is a valid compressed rotation of $f.log"
  else
    fail "$gz is missing, not gzip, or not the rotated $f.log (force a rotation with logrotate -f)"
  fi
  [[ -f /var/log/brewbase/$f.log ]] && pass "$f.log exists again for new writes" || fail "$f.log is missing after rotation"
done

if ((fails == 0)); then echo "All checks passed."; else echo "$fails check(s) failed."; fi
exit $((fails > 0))
