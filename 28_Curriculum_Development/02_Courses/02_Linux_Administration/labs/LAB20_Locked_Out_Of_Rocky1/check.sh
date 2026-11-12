#!/usr/bin/env bash
# C02-LAB20 Part A check: is key-only SSH to rocky1-lab back, with nothing weakened?
#   bash check.sh            check your work (uses sudo to read the server's effective settings)
#   bash check.sh --cleaned  confirm cleanup.sh removed everything
# Prints PASS/FAIL lines; exits 0 only if everything passes.
# shellcheck disable=SC2015  # pass and fail always return 0, so "A && pass || fail" is safe here
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=files/lab20_common.sh
source "$here/files/lab20_common.sh"
fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }

if [[ ${1:-} == --cleaned ]]; then
  [[ -e $LAB_UNIT_FILE ]] && fail "$LAB_UNIT_FILE still exists" || pass "practice sshd unit is gone"
  [[ -e $LAB_ETC ]] && fail "$LAB_ETC still exists" || pass "$LAB_ETC is gone"
  id "$LAB_USER" >/dev/null 2>&1 && fail "user $LAB_USER still exists" || pass "user $LAB_USER is gone"
  grep -q "# C02-LAB20" /etc/hosts && fail "/etc/hosts still has the lab entry" || pass "/etc/hosts is clean"
  if command -v nft >/dev/null && as_root nft list table "$LAB_FAMILY" "$LAB_TABLE" >/dev/null 2>&1; then
    fail "nftables table $LAB_FAMILY $LAB_TABLE still exists"
  else
    pass "no lab nftables table"
  fi
  [[ -e $CLIENT_DIR ]] && fail "$CLIENT_DIR still exists" || pass "$CLIENT_DIR is gone"
  exit $((fails > 0))
fi

[[ -f $LAB_UNIT_FILE ]] || { echo "FAIL the practice server is not installed (run setup.sh)"; exit 1; }
cfg="$CLIENT_DIR/ssh_config"

# Layer: name -> address
addr=$(getent hosts "$LAB_NAME" | awk '{print $1; exit}' || true)
[[ $addr == "$LAB_ADDR" ]] && pass "name: $LAB_NAME resolves to $LAB_ADDR" \
                           || fail "name: $LAB_NAME resolves to '${addr:-nothing}', the server is at $LAB_ADDR"

# Layer: firewall (a drop shows up as a connection that never opens)
if command -v nft >/dev/null && as_root nft list ruleset 2>/dev/null | grep -q "dport $LAB_PORT drop"; then
  fail "firewall: an nftables rule drops tcp port $LAB_PORT"
else
  pass "firewall: no rule drops tcp port $LAB_PORT"
fi

# Layer: service
state=$(systemctl is-active "$LAB_UNIT" 2>/dev/null || true)
[[ $state == active ]] && pass "service: $LAB_UNIT is active" || fail "service: $LAB_UNIT is '$state'"
if as_root sshd -t -f "$LAB_ETC/sshd_config" >/dev/null 2>&1; then
  pass "service: sshd -t accepts the configuration"
else
  fail "service: sshd -t rejects the configuration"
fi
port_open "$LAB_ADDR" && pass "service: $LAB_ADDR:$LAB_PORT accepts connections" \
                      || fail "service: $LAB_ADDR:$LAB_PORT does not accept connections"

# Nothing weakened: effective server settings (sshd -T prints the values sshd really uses)
eff=$(as_root sshd -T -f "$LAB_ETC/sshd_config" 2>/dev/null || true)
for want in "permitrootlogin no" "passwordauthentication no" "kbdinteractiveauthentication no" \
            "allowgroups $LAB_USER" "strictmodes yes" "pubkeyauthentication yes"; do
  grep -qx "$want" <<<"$eff" && pass "settings: $want" || fail "settings: expected '$want'"
done

# Authentication: ownership and modes that StrictModes insists on
read -r hmode howner < <(as_root stat -c '%a %U' "/home/$LAB_USER" 2>/dev/null || echo "777 missing") || true
read -r smode sowner < <(as_root stat -c '%a %U' "/home/$LAB_USER/.ssh" 2>/dev/null || echo "777 missing") || true
read -r kmode kowner < <(as_root stat -c '%a %U' "/home/$LAB_USER/.ssh/authorized_keys" 2>/dev/null || echo "777 missing") || true
(( (8#$hmode & 8#022) == 0 )) && [[ $howner == "$LAB_USER" ]] \
  && pass "files: home is $hmode, owned by $howner" || fail "files: home is $hmode owned by $howner (group/other must not write)"
(( (8#$smode & 8#077) == 0 )) && [[ $sowner == "$LAB_USER" ]] \
  && pass "files: ~/.ssh is $smode" || fail "files: ~/.ssh is $smode owned by $sowner (expected 700, owner $LAB_USER)"
(( (8#$kmode & 8#022) == 0 )) && [[ $kowner == "$LAB_USER" ]] \
  && pass "files: authorized_keys is $kmode" || fail "files: authorized_keys is $kmode owned by $kowner (expected 600, owner $LAB_USER)"

# From the client's side: the key works, and the server offers nothing but publickey
if out=$(ssh -F "$cfg" -o BatchMode=yes "$LAB_NAME" 'id -un' 2>&1) && [[ $out == "$LAB_USER" ]]; then
  pass "client: key login as $LAB_USER works"
else
  fail "client: key login fails: $(tail -n 1 <<<"$out")"
fi
methods=$(ssh -F "$cfg" -v -o BatchMode=yes -o PubkeyAuthentication=no "$LAB_NAME" true 2>&1 \
          | sed -n 's/.*Authentications that can continue: //p' | head -n 1 || true)
[[ $methods == publickey ]] && pass "client: server offers only 'publickey'" \
                            || fail "client: server offers '${methods:-unknown}' (expected only publickey)"

if ((fails == 0)); then echo "All checks passed. Write your incident note (README, step 8)."; else echo "$fails check(s) failed."; fi
exit $((fails > 0))
