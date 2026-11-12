#!/usr/bin/env bash
# C02-LAB06 check (ubu1 or rocky1): accounts, groups, forced password change, login behaviour and sudo -l.
# Re-runs itself with sudo (it reads /etc/shadow and other users' sudo rights).
#   bash check.sh            check the onboarding
#   bash check.sh --cleaned  check that cleanup.sh removed what the lab created
# pass and fail always return 0, so "A && pass || fail" is a safe if-then-else here.
# shellcheck disable=SC2015
set -euo pipefail
if [[ $EUID -ne 0 ]]; then exec sudo bash "$0" "$@"; fi
STATE=/var/lib/c02-lab06
fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }

if [[ "${1:-}" == --cleaned ]]; then
  [[ -e /etc/sudoers.d/brewbase-ops ]] && fail "/etc/sudoers.d/brewbase-ops still exists" || pass "sudo rule removed"
  [[ -e $STATE ]] && fail "$STATE still exists" || pass "$STATE removed"
  (( fails == 0 )) || exit 1; exit 0
fi

shadow() { getent shadow "$1" | cut -d: -f"$2"; }
in_group() { id -nG "$1" 2>/dev/null | tr ' ' '\n' | grep -x "$2" >/dev/null; }
uid_min=$(awk '$1=="UID_MIN"{print $2}' /etc/login.defs); uid_min=${uid_min:-1000}

for g in ops dev; do getent group "$g" >/dev/null && pass "group $g exists" || fail "group $g missing (groupadd $g)"; done

for spec in asha:ops ravi:ops lena:dev; do
  u=${spec%%:*}; g=${spec#*:}
  if ! id "$u" >/dev/null 2>&1; then fail "user $u missing"; continue; fi
  IFS=: read -r _ _ uid _ _ home shell < <(getent passwd "$u")
  if (( uid >= uid_min )); then pass "$u is a human account (uid $uid)"; else fail "$u has system uid $uid"; fi
  in_group "$u" "$g" && pass "$u is in $g" || fail "$u is not in $g (usermod -aG $g $u)"
  if [[ -d $home && $(stat -c %U "$home") == "$u" ]]; then pass "$u owns home $home"; else fail "$u has no home directory of its own (useradd -m)"; fi
  if [[ $shell == */bash ]] && grep -x "$shell" /etc/shells >/dev/null; then pass "$u logs in with $shell"; else fail "$u shell is '$shell', expected /bin/bash"; fi
  hash=$(shadow "$u" 2); last=$(shadow "$u" 3)
  if [[ $hash == \$* ]]; then pass "$u has a password set"; else fail "$u has no usable password (passwd $u or chpasswd)"; fi
  if [[ $last == 0 ]]; then pass "$u must change the password at first login"; else fail "$u is not forced to change the password (chage -d 0 $u)"; fi
  # a login shell for the user really starts and sees the right groups (runuser needs no password)
  if runuser -u "$u" -- id -nG | tr ' ' '\n' | grep -x "$g" >/dev/null; then pass "a session as $u starts and has group $g"; else fail "a session as $u does not start or lacks $g"; fi
done

# offboarding
if id tom >/dev/null 2>&1; then fail "tom still exists (userdel -r tom)"; else pass "tom's account is removed"; fi
if [[ -e /home/tom ]]; then fail "/home/tom still exists"; else pass "tom's home directory is removed"; fi

# service account
if id brewbase >/dev/null 2>&1; then
  IFS=: read -r _ _ buid _ _ bhome bshell < <(getent passwd brewbase)
  if (( buid < uid_min )); then pass "brewbase is a system account (uid $buid)"; else fail "brewbase uid $buid is in the human range (useradd --system)"; fi
  if [[ $bshell == */nologin || $bshell == */false ]]; then pass "brewbase has no login shell ($bshell)"; else fail "brewbase shell is $bshell"; fi
  if [[ $bhome == /var/lib/brewbase ]]; then pass "brewbase home is /var/lib/brewbase"; else fail "brewbase home is $bhome"; fi
  if [[ $(shadow brewbase 2) != \$* ]]; then pass "brewbase has no usable password"; else fail "brewbase has a password (passwd -l brewbase)"; fi
  if su brewbase -c true </dev/null >/dev/null 2>&1; then fail "an interactive login as brewbase succeeded"; else pass "logging in as brewbase is refused"; fi
  in_group brewbase ops && fail "brewbase must not be in ops" || pass "brewbase has no admin group"
else
  fail "service account brewbase missing"
fi

# sudo rule
f=/etc/sudoers.d/brewbase-ops
if [[ -f $f ]]; then
  [[ $(stat -c '%U %a' "$f") == "root 440" ]] && pass "$f is root-owned, mode 440" || fail "$f is $(stat -c '%U %a' "$f"), expected root 440"
else
  fail "$f missing"
fi
visudo -c >/dev/null 2>&1 && pass "visudo -c: sudoers files parse" || fail "visudo -c reports errors"
can() { sudo -n -l -U "$1" "${@:2}" >/dev/null 2>&1; }
for svc in brewbase-web.service brewbase-orders.service; do
  can asha /usr/bin/systemctl restart "$svc" && pass "asha may: systemctl restart $svc" || fail "asha may not restart $svc"
done
can ravi /usr/bin/systemctl restart brewbase-web.service && pass "ravi may restart brewbase-web.service" || fail "ravi may not restart brewbase-web.service"
can asha /usr/bin/systemctl restart ssh.service && fail "asha may restart ssh.service (rule too wide)" || pass "asha may not restart other services"
can asha /usr/bin/systemctl stop brewbase-web.service && fail "asha may stop services (rule too wide)" || pass "asha may not stop services"
can asha /bin/bash && fail "asha may run a root shell" || pass "asha may not run a root shell"
can lena /usr/bin/systemctl restart brewbase-web.service && fail "lena (dev) has sudo rights" || pass "lena (dev) has no sudo rights"

if (( fails > 0 )); then echo "RESULT: $fails check(s) failed"; exit 1; fi
echo "RESULT: all checks passed"
