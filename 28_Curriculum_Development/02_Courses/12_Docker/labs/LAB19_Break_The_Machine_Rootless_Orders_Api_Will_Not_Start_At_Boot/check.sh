#!/usr/bin/env bash
# C12-LAB19 check (run as root): prints PASS/FAIL lines, exits non-zero on any failure.
#   sudo bash check.sh            validate the fixed host
#   sudo bash check.sh --cleaned  verify that cleanup.sh removed everything
set -uo pipefail

U=brewops
FAILS=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; FAILS=$((FAILS + 1)); }
finish() { echo "----"; [ "$FAILS" -eq 0 ] && echo "ALL CHECKS PASSED" || echo "$FAILS check(s) failed"; exit $((FAILS > 0)); }

[ "$(id -u)" -eq 0 ] || { echo "FAIL run as root (sudo bash check.sh)"; exit 2; }

if [ "${1:-}" = "--cleaned" ]; then
  id "$U" >/dev/null 2>&1 && fail "user $U removed" || pass "user $U removed"
  [ ! -d "/home/$U" ] && pass "home directory removed" || fail "home directory /home/$U still exists"
  grep -q "^$U:" /etc/subuid /etc/subgid 2>/dev/null && fail "subordinate ranges removed" || pass "subordinate ranges removed"
  finish
fi

id "$U" >/dev/null 2>&1 || { echo "FAIL user $U missing: run setup.sh first"; exit 1; }
UNIT="/home/$U/.config/containers/systemd/orders-api.container"
[ -f "$UNIT" ] || { echo "FAIL $UNIT missing"; exit 1; }

# fault 1: subordinate ranges of at least 65536 IDs, in both files
ok_range() { awk -F: -v u="$U" '$1 == u && $3 >= 65536 {f = 1} END {exit !f}' "$1"; }
if ok_range /etc/subuid && ok_range /etc/subgid; then pass "subuid and subgid ranges present (65536 or more)"; else fail "subuid and subgid ranges present (65536 or more)"; fi

# fault 2: host port of the publish is 1024 or higher
hostport="$(sed -n 's/^PublishPort=\([0-9]*\):.*/\1/p' "$UNIT" | head -n 1)"
if [ -n "$hostport" ] && [ "$hostport" -ge 1024 ]; then pass "unit publishes a host port of 1024 or more ($hostport)"; else fail "unit publishes a host port of 1024 or more (found '${hostport:-none}')"; fi

# fault 3: bind mount has a SELinux label option
if grep -Eq '^Volume=.*:([a-z,]*,)?[zZ](,|$)' "$UNIT"; then pass "bind mount carries a Z or z label"; else fail "bind mount carries a Z or z label"; fi

# fault 4: lingering
[ "$(loginctl show-user "$U" -p Linger 2>/dev/null)" = "Linger=yes" ] && pass "lingering enabled" || fail "lingering enabled"

# unit hygiene and SELinux
grep -Eq '^Image=[^/]+\.[^/]+/' "$UNIT" && pass "image name is fully qualified" || fail "image name is fully qualified"
if grep -Eiq 'privileged|seccomp=unconfined|label=disable|SecurityLabelDisable' "$UNIT"; then fail "no privileged or confinement opt-out in the unit"; else pass "no privileged or confinement opt-out in the unit"; fi
if command -v getenforce >/dev/null 2>&1; then
  [ "$(getenforce)" = "Enforcing" ] && pass "SELinux is enforcing" || fail "SELinux is enforcing (found $(getenforce))"
else
  pass "SELinux not installed on this distribution (nothing to keep enforcing)"
fi

# the service itself
state="$(systemctl --machine="$U@.host" --user is-active orders-api.service 2>/dev/null || true)"
[ "$state" = "active" ] && pass "service active" || fail "service active (state: ${state:-unknown})"
code="$(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:8080/healthz || true)"
[ "$code" = "200" ] && pass "healthz returns 200" || fail "healthz returns 200 (HTTP $code)"

# the runbook
RB="/home/$U/RUNBOOK.md"
if [ -f "$RB" ]; then
  w="$(wc -w < "$RB")"
  if [ "$w" -ge 150 ] && [ "$w" -le 400 ]; then pass "RUNBOOK.md written (150 to 400 words, $w found)"; else fail "RUNBOOK.md word count 150 to 400 ($w found)"; fi
else
  fail "RUNBOOK.md written"
fi

finish
