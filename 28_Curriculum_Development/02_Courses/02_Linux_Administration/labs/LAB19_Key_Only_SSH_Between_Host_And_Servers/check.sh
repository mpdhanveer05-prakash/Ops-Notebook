#!/usr/bin/env bash
# C02-LAB19 check.
#   After setup.sh (practice server, CI):  bash check.sh   checks the lab-only sshd on 127.0.0.1:2222
#   On ubu1 or rocky1 (real lab):          bash check.sh   checks the system sshd configuration and its offered methods
#   bash check.sh --cleaned                confirm cleanup.sh removed the practice server
# Re-runs itself with sudo. Exits 0 only if everything passes.
set -euo pipefail
[[ $EUID -eq 0 ]] || exec sudo bash "$0" "$@"

state=/var/lib/c02-lab19
conf=/etc/c02-lab19
client=$state/client
fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }

if [[ ${1:-} == --cleaned ]]; then
  systemctl is-active --quiet c02-lab19-sshd && fail "practice sshd still runs" || pass "practice sshd stopped"
  [[ -e $conf ]] && fail "$conf still exists" || pass "$conf removed"
  [[ -e $state ]] && fail "$state still exists" || pass "lab state removed"
  exit $((fails > 0))
fi

effective() {   # effective() CONFIG USER -> lowercase "key value" lines as sshd would apply them
  /usr/sbin/sshd -T -f "$1" -C "user=$2,host=localhost,addr=127.0.0.1" 2>/dev/null
}
want() {        # want LINES KEY VALUE
  grep -qx "$2 $3" <<< "$1" && pass "effective $2 is $3" || fail "effective $2 is '$(grep "^$2 " <<< "$1" | cut -d' ' -f2-)', expected $3"
}
offered() {     # what the server offers when the client has no key to try
  ssh -p "$1" -o BatchMode=yes -o PubkeyAuthentication=no -o StrictHostKeyChecking=no \
      -o UserKnownHostsFile=/dev/null "$2@127.0.0.1" true 2>&1 | grep -o 'Permission denied ([^)]*)' | head -n1
}

if [[ -f $state/sim ]]; then
  echo "(practice server mode: 127.0.0.1:2222)"
  /usr/sbin/sshd -t -f "$conf/sshd_config" && pass "sshd -t accepts the configuration" || fail "sshd -t reports an error"
  eff=$(effective "$conf/sshd_config" asha)
  want "$eff" permitrootlogin no
  want "$eff" passwordauthentication no
  want "$eff" kbdinteractiveauthentication no
  want "$eff" allowgroups ops
  ls "$conf"/sshd_config.d/*.conf >/dev/null 2>&1 && pass "hardening lives in a drop-in" || fail "no drop-in in $conf/sshd_config.d"
  m=$(offered 2222 asha)
  [[ $m == 'Permission denied (publickey)' ]] && pass "server offers only publickey ($m)" || fail "server offers: ${m:-no answer}"
  m=$(offered 2222 root)
  [[ $m == 'Permission denied (publickey)' ]] && pass "root cannot use a password either" || fail "root login offers: ${m:-no answer}"
  if [[ -f $client/config ]]; then
    [[ $(ssh -F "$client/config" lab-ubu1 'id -un' 2>/dev/null) == asha ]] && pass "asha (ops) logs in with her key" || fail "asha cannot log in with her key"
    ssh -F "$client/config" -o User=tom -o IdentityFile="$client/id_tom" lab-ubu1 true >/dev/null 2>&1 \
      && fail "tom (not in ops) could log in" || pass "tom (not in ops) is refused despite a valid key"
    ssh -F "$client/config" lab-rocky1 true >/dev/null 2>&1 && pass "ProxyJump alias lab-rocky1 works" || fail "ProxyJump alias lab-rocky1 fails"
    grep -q 'ProxyJump' "$client/config" && pass "client config uses ProxyJump" || fail "client config has no ProxyJump"
  else
    fail "no client config at $client/config"
  fi
  home=$(getent passwd asha | cut -d: -f6)
  [[ $(stat -c '%U %a' "$home/.ssh") == "asha 700" && $(stat -c '%U %a' "$home/.ssh/authorized_keys") == "asha 600" ]] \
    && pass "asha's ~/.ssh is 700 and authorized_keys 600" || fail "wrong owner/mode on asha's ~/.ssh or authorized_keys"
else
  echo "(VM mode: checking this machine's sshd, $(hostname))"
  /usr/sbin/sshd -t && pass "sshd -t accepts the configuration" || fail "sshd -t reports an error"
  member=$(getent group ops | cut -d: -f4 | cut -d, -f1)
  if [[ -n $member ]]; then
    eff=$(effective /etc/ssh/sshd_config "$member")
    want "$eff" permitrootlogin no
    want "$eff" passwordauthentication no
    want "$eff" kbdinteractiveauthentication no
    want "$eff" allowgroups ops
    m=$(offered 22 "$member")
    [[ $m == 'Permission denied (publickey)' ]] && pass "server offers only publickey" || fail "server offers: ${m:-no answer}"
    home=$(getent passwd "$member" | cut -d: -f6)
    [[ -s $home/.ssh/authorized_keys && $(stat -c %a "$home/.ssh/authorized_keys") == 600 ]] \
      && pass "$member has authorized_keys with mode 600" || fail "$member has no authorized_keys with mode 600"
  else
    fail "group ops has no members"
  fi
  grep -lsE '^[[:space:]]*PasswordAuthentication[[:space:]]+no' /etc/ssh/sshd_config.d/*.conf >/dev/null \
    && pass "hardening is in /etc/ssh/sshd_config.d" || fail "no drop-in in /etc/ssh/sshd_config.d sets PasswordAuthentication no"
fi

if ((fails == 0)); then echo "All checks passed."; else echo "$fails check(s) failed."; fi
exit $((fails > 0))
