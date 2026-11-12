#!/usr/bin/env bash
# C02-LAB08 check: does every complaint work again, as the affected identity, without widening access?
#   sudo bash check.sh            check your work (re-runs itself with sudo)
#   sudo bash check.sh --cleaned  confirm cleanup.sh removed everything
# Prints PASS/FAIL lines; exits 0 only if everything passes.
set -euo pipefail
[[ $EUID -eq 0 ]] || exec sudo bash "$0" "$@"

state=/var/lib/c02-lab08
paths=(/srv/brewbase-menu /srv/brewbase-sales /var/log/brewbase-reporter /etc/brewbase-lab08)
fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }

if [[ ${1:-} == --cleaned ]]; then
  for p in "${paths[@]}" "$state" /usr/local/libexec/c02-lab08 /usr/local/sbin/c02-lab08-deploy \
           /etc/systemd/system/c02-lab08-ravi-report.service /etc/systemd/system/brewbase-reporter.service \
           /usr/share/nginx/html/brewbase; do
    [[ -e $p ]] && fail "$p still exists" || pass "$p is gone"
  done
  exit $((fails > 0))
fi

[[ -f $state/created ]] || { echo "FAIL the lab is not set up: run setup.sh first"; exit 1; }

# 1 Asha reads the menu.
if runuser -u asha -- head -n 1 /srv/brewbase-menu/today/menu.csv >/dev/null 2>&1; then
  pass "1 asha can read /srv/brewbase-menu/today/menu.csv"
else
  fail "1 asha still cannot read /srv/brewbase-menu/today/menu.csv"
fi

# 2 Ravi's running job has the reports group and the report stays private to the group.
gid=$(getent group reports | cut -d: -f3)
pid=$(systemctl show -p MainPID --value c02-lab08-ravi-report.service 2>/dev/null || echo 0)
if [[ $pid != 0 && -r /proc/$pid/status ]] && grep -E '^Groups:' "/proc/$pid/status" | grep -qw "$gid"; then
  pass "2 ravi's running report job (PID $pid) has group reports"
else
  fail "2 ravi's running report job does not have group reports (PID ${pid:-none})"
fi
mode=$(stat -c %a /srv/brewbase-sales/daily.csv)
(( 8#$mode & 8#0007 )) && fail "2 daily.csv is readable by others (mode $mode): that is not the fix" \
                       || pass "2 daily.csv is still private to its owner and group (mode $mode)"

# 3 brewbase-reporter runs as brewbase and writes its log.
user=$(systemctl show -p User --value brewbase-reporter.service)
[[ $user == brewbase ]] && pass "3 brewbase-reporter still runs as brewbase" || fail "3 brewbase-reporter runs as '${user:-root}', not brewbase"
state3=$(systemctl is-active brewbase-reporter.service || true)
[[ $state3 == active ]] && pass "3 brewbase-reporter is active" || fail "3 brewbase-reporter is '$state3'"
log=/var/log/brewbase-reporter/reporter.log
if [[ -f $log ]] && (( $(date +%s) - $(stat -c %Y "$log") <= 30 )) && [[ $(stat -c %U "$log") == brewbase ]]; then
  pass "3 $log is owned by brewbase and was written in the last 30 s"
else
  fail "3 $log is missing, not owned by brewbase, or not written recently"
fi

# 4 (rocky1 only) the web page is served with SELinux still enforcing.
if [[ -f $state/fault4 ]]; then
  [[ $(getenforce) == Enforcing ]] && pass "4 SELinux is still enforcing" || fail "4 SELinux is $(getenforce): set it back to enforcing"
  code=$(curl -s -o /dev/null -w '%{http_code}' --max-time 5 http://127.0.0.1/brewbase/ || true)
  [[ $code == 200 ]] && pass "4 http://127.0.0.1/brewbase/ returns 200" || fail "4 http://127.0.0.1/brewbase/ returns ${code:-no answer}"
  ctx=$(stat -c %C /usr/share/nginx/html/brewbase/index.html 2>/dev/null || true)
  [[ $ctx == *:httpd_sys_content_t:* ]] && pass "4 index.html has type httpd_sys_content_t" || fail "4 index.html context is '$ctx'"
else
  echo "SKIP 4 (SELinux fault applies only on rocky1)"
fi

# 5 The deploy change is in place and the file is no longer immutable.
conf=/etc/brewbase-lab08/orders.env
attrs=$(lsattr -d "$conf" 2>/dev/null | awk '{print $1}')
[[ $attrs == *i* ]] && fail "5 $conf is still immutable ($attrs)" || pass "5 $conf is no longer immutable"
grep -qx 'ORDERS_PORT=3000' "$conf" && pass "5 $conf has ORDERS_PORT=3000 (deploy ran)" || fail "5 $conf does not have ORDERS_PORT=3000: rerun the deploy"

# Least privilege: nothing world-writable in any lab path.
ww=$(find "${paths[@]}" -perm -0002 -print 2>/dev/null | head -n 3)
[[ -z $ww ]] && pass "no lab path is world-writable" || fail "world-writable paths: $ww"

if ((fails == 0)); then echo "All checks passed. Write your five incident notes."; else echo "$fails check(s) failed."; fi
exit $((fails > 0))
