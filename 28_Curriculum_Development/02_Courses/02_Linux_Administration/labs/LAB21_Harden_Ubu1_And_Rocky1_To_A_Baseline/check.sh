#!/usr/bin/env bash
# C02-LAB21 check: verify the 15-item baseline on ubu1 (Ubuntu 24.04) or rocky1 (Rocky Linux 9).
#   bash check.sh            (uses sudo to read firewall, sshd, fail2ban and sudoers state)
#   bash check.sh --cleaned  confirm cleanup.sh removed the lab's own artefacts (the baseline itself stays)
# Prints PASS/FAIL/SKIP lines; exits 0 only if nothing FAILs. SKIP lines appear only in CI (CI=true).
# shellcheck disable=SC2015  # pass, fail and skip always return 0
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=files/lab21_common.sh
source "$here/files/lab21_common.sh"
fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }
skip() { echo "SKIP $*"; }
# Capture first, then grep: "cmd | grep -q" can fail under pipefail when grep exits early (SIGPIPE).
listening() { grep -Eq "[:.]$1\$" <<<"$(as_root ss -tlnH 2>/dev/null | awk '{print $4}')"; }

if [[ ${1:-} == --cleaned ]]; then
  [[ -e /etc/systemd/system/$LEGACY_UNIT.service ]] && fail "legacy unit file still exists" || pass "legacy unit file is gone"
  [[ -e /srv/lab21-legacy ]] && fail "/srv/lab21-legacy still exists" || pass "/srv/lab21-legacy is gone"
  [[ -e $WORK ]] && fail "$WORK still exists" || pass "$WORK is gone"
  exit $((fails > 0))
fi

# 1 patched
if [[ $IN_CI == true ]]; then
  skip "1 patched: not checked in CI"
elif [[ $FAMILY == debian ]]; then
  n=$(as_root apt-get -s -o Debug::NoLocking=1 upgrade 2>/dev/null | grep -c '^Inst .*-security' || true)
  ((n == 0)) && pass "1 patched: no pending security updates" || fail "1 patched: $n security update(s) pending"
else
  n=$(as_root dnf -q updateinfo list --security --available 2>/dev/null | grep -c . || true)
  ((n == 0)) && pass "1 patched: no pending security advisories" || fail "1 patched: $n security advisory line(s) pending"
fi

# 2 automatic security updates, 3 restart checker
if [[ $FAMILY == debian ]]; then
  dpkg -s unattended-upgrades >/dev/null 2>&1 && [[ $(apt-config shell v APT::Periodic::Unattended-Upgrade) == "v='1'" ]] \
    && pass "2 automatic security updates: unattended-upgrades enabled" || fail "2 automatic security updates: unattended-upgrades not installed or not enabled"
  command -v needrestart >/dev/null && pass "3 restart checker: needrestart installed" || fail "3 restart checker: needrestart missing"
else
  conf=/etc/dnf/automatic.conf
  systemctl is-enabled --quiet dnf-automatic.timer 2>/dev/null && grep -Eq '^upgrade_type[[:space:]]*=[[:space:]]*security' "$conf" \
    && grep -Eq '^apply_updates[[:space:]]*=[[:space:]]*yes' "$conf" \
    && pass "2 automatic security updates: dnf-automatic.timer, security only, applied" || fail "2 automatic security updates: dnf-automatic not set up"
  dnf needs-restarting --help >/dev/null 2>&1 && pass "3 restart checker: dnf needs-restarting available" || fail "3 restart checker: dnf needs-restarting missing"
fi

# 4 unused service removed
if systemctl is-enabled --quiet "$LEGACY_UNIT" 2>/dev/null || systemctl is-active --quiet "$LEGACY_UNIT" 2>/dev/null || listening "$LEGACY_PORT"; then
  fail "4 unused service: $LEGACY_UNIT still enabled, running or listening on $LEGACY_PORT"
else
  pass "4 unused service: $LEGACY_UNIT removed"
fi

# 5-8 firewall
if [[ $FAMILY == debian ]]; then
  if ! command -v ufw >/dev/null; then
    fail "5-8 firewall: ufw is not installed"
  else
    grep -q '^DEFAULT_INPUT_POLICY="DROP"' /etc/default/ufw && pass "5 firewall: incoming default is deny" || fail "5 firewall: incoming default is not deny"
    added=$(as_root ufw show added 2>/dev/null || true)
    grep -Eq "^ufw allow from ${NET//./\\.} to any port 22 proto tcp" <<<"$added" \
      && pass "6 firewall: SSH allowed from $NET" || fail "6 firewall: no rule 'allow from $NET to any port 22 proto tcp'"
    grep -Eq "^ufw allow from ${NET//./\\.} to any port $APP_PORT proto tcp" <<<"$added" \
      && pass "7 firewall: port $APP_PORT allowed from $NET" || fail "7 firewall: no rule for port $APP_PORT from $NET"
    if grep -Eq "^ufw allow (in )?(22|22/tcp|ssh|OpenSSH|$APP_PORT|$APP_PORT/tcp)( |\$)" <<<"$added"; then
      fail "6-7 firewall: a rule opens SSH or $APP_PORT to everyone"
    fi
    if [[ $IN_CI == true ]]; then
      skip "8 firewall active: ufw is never enabled on a CI runner"
    else
      [[ $(as_root ufw status) == "Status: active"* ]] && pass "8 firewall active: ufw is active" || fail "8 firewall active: ufw is inactive"
    fi
  fi
else
  if systemctl is-active --quiet firewalld; then
    pass "8 firewall active: firewalld is running"
    as_root firewall-cmd --zone=internal --list-sources | grep -qw -- "$NET" \
      && pass "5 firewall: $NET is handled by zone internal" || fail "5 firewall: $NET is not a source of zone internal"
    svcs=$(as_root firewall-cmd --zone=internal --list-services)
    [[ $svcs == ssh ]] && pass "6 firewall: zone internal allows only service ssh" || fail "6 firewall: zone internal services are '$svcs' (expected only ssh)"
    as_root firewall-cmd --zone=internal --list-ports | grep -qw "$APP_PORT/tcp" \
      && pass "7 firewall: $APP_PORT/tcp open in zone internal" || fail "7 firewall: $APP_PORT/tcp not open in zone internal"
    pub=$(as_root firewall-cmd --zone=public --list-services)
    grep -Eqw 'ssh|cockpit' <<<"$pub" && fail "5 firewall: zone public still allows '$pub' to everyone" || pass "5 firewall: zone public allows only '$pub'"
  else
    fail "5-8 firewall: firewalld is not running"
  fi
fi

# 9 sshd
eff=$(as_root /usr/sbin/sshd -T 2>/dev/null || true)
grep -qx 'permitrootlogin no' <<<"$eff" && grep -qx 'passwordauthentication no' <<<"$eff" && grep -qx 'kbdinteractiveauthentication no' <<<"$eff" \
  && pass "9 sshd: root login and password methods off (sshd -T)" || fail "9 sshd: sshd -T does not show permitrootlogin/passwordauthentication/kbdinteractiveauthentication no"

# 10 fail2ban
systemctl is-active --quiet fail2ban && as_root fail2ban-client status sshd >/dev/null 2>&1 \
  && pass "10 fail2ban: active with an sshd jail" || fail "10 fail2ban: not active or no sshd jail"

# 11 MAC
if [[ $FAMILY == debian ]]; then
  as_root aa-status --enabled 2>/dev/null && pass "11 MAC: AppArmor enabled" || fail "11 MAC: AppArmor not enabled"
else
  [[ $(getenforce) == Enforcing ]] && grep -q '^SELINUX=enforcing' /etc/selinux/config \
    && pass "11 MAC: SELinux enforcing now and at boot" || fail "11 MAC: SELinux is $(getenforce) (config: $(sed -n 's/^SELINUX=//p' /etc/selinux/config))"
fi

# 12 sudo logging
if as_root grep -qs '^Defaults[[:space:]]\+logfile="\?/var/log/sudo.log' "$SUDOERS_LOG" && as_root visudo -cq >/dev/null 2>&1; then
  as_root true; as_root test -s /var/log/sudo.log && pass "12 sudo: logged to /var/log/sudo.log, sudoers valid" || fail "12 sudo: /var/log/sudo.log is empty"
else
  fail "12 sudo: no valid 'Defaults logfile=\"/var/log/sudo.log\"' in $SUDOERS_LOG"
fi

# 13 password quality
pam=/etc/pam.d/common-password; [[ $FAMILY == rhel ]] && pam=/etc/pam.d/system-auth
minlen=$(sed -n 's/^[[:space:]]*minlen[[:space:]]*=[[:space:]]*\([0-9]*\).*/\1/p' /etc/security/pwquality.conf /etc/security/pwquality.conf.d/*.conf 2>/dev/null | tail -n 1)
grep -q pam_pwquality "$pam" 2>/dev/null && ((${minlen:-0} >= 12)) \
  && pass "13 passwords: pam_pwquality with minlen $minlen" || fail "13 passwords: pam_pwquality missing or minlen ${minlen:-unset} < 12"

# 14 listeners reviewed: nothing unexpected on TCP outside loopback (not in CI: runners have their own services)
if [[ $IN_CI == true ]]; then
  skip "14 listeners: runner services vary"
else
  extra=$(as_root ss -tlnH | awk '{print $4}' | grep -Ev '^(127\.|\[::1\]|\[::ffff:127\.)' | grep -Ev "[:.](22|$APP_PORT)\$" | paste -sd' ' || true)
  [[ -z $extra ]] && pass "14 listeners: only SSH and $APP_PORT outside loopback" || fail "14 listeners: also listening on $extra (explain or remove)"
fi

# 15 Lynis before and after
b=$(lynis_index before); a=$(lynis_index after)
if [[ -n $b && -n $a ]]; then
  ((a >= b)) && pass "15 Lynis: hardening index $b -> $a" || fail "15 Lynis: index went down ($b -> $a)"
else
  fail "15 Lynis: missing $WORK/lynis-before.dat or lynis-after.dat"
fi

if ((fails == 0)); then echo "Baseline verified. Explain the three highest-impact Lynis changes in $WORK/notes.md."; else echo "$fails check(s) failed."; fi
exit $((fails > 0))
