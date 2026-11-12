#!/usr/bin/env bash
# C02-LAB20 Part B check. Run ON ubu1 as your ops user (no sudo):  bash check_from_ubu1.sh [rocky1]
# Tests from the client's side that key-only SSH to rocky1 works by name and that nothing was weakened.
# shellcheck disable=SC2015  # pass and fail always return 0, so "A && pass || fail" is safe here
set -euo pipefail
target=${1:-rocky1}
fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }
opts=(-o BatchMode=yes -o ConnectTimeout=5)
# One remote command collects everything the server-side checks need (no sudo on rocky1 is required).
remote_cmd='systemctl is-active sshd firewalld | paste -sd " "; stat -c "%a %U" ~ ~/.ssh ~/.ssh/authorized_keys | paste -sd " "; getenforce; hostname -I'

addr=$(getent hosts "$target" | awk '{print $1; exit}' || true)
[[ -n $addr ]] && pass "name: $target resolves to $addr" || fail "name: $target does not resolve"

# shellcheck disable=SC2029  # remote_cmd is meant to be expanded here, on the client
if remote=$(ssh "${opts[@]}" "$target" "$remote_cmd" 2>&1); then
  pass "client: key login to $target works"
  read -r s_sshd s_fw <<<"$(sed -n 1p <<<"$remote")"
  read -r hm ho sm so km ko <<<"$(sed -n 2p <<<"$remote")"
  selinux=$(sed -n 3p <<<"$remote")
  addrs=$(sed -n 4p <<<"$remote")
  grep -qw -- "$addr" <<<"$addrs" && pass "name: $addr is really $target's address" \
                                  || fail "name: $target has addresses '$addrs', not $addr"
  [[ $s_sshd == active ]] && pass "server: sshd is active" || fail "server: sshd is '$s_sshd'"
  [[ $s_fw == active ]] && pass "server: firewalld is still active" || fail "server: firewalld is '$s_fw' (do not switch it off)"
  if [[ -n ${hm:-} ]] && (( (8#$hm & 8#022) == 0 )); then pass "server: home is $hm"; else fail "server: home mode is '${hm:-?}' (group/other must not write)"; fi
  if [[ -n ${sm:-} ]] && (( (8#$sm & 8#077) == 0 )); then pass "server: ~/.ssh is $sm"; else fail "server: ~/.ssh mode is '${sm:-?}' (expected 700)"; fi
  if [[ -n ${km:-} ]] && (( (8#$km & 8#022) == 0 )); then pass "server: authorized_keys is $km"; else fail "server: authorized_keys mode is '${km:-?}'"; fi
  if [[ -n ${ho:-} && $ho == "${so:-}" && $so == "${ko:-}" ]]; then pass "server: files owned by $ho"; else fail "server: owners are ${ho:-?}/${so:-?}/${ko:-?}"; fi
  [[ $selinux == Enforcing ]] && pass "server: SELinux is enforcing" || fail "server: SELinux is '$selinux'"
else
  fail "client: key login to $target fails: $(tail -n 1 <<<"$remote")"
fi

methods=$(ssh "${opts[@]}" -v -o PubkeyAuthentication=no "$target" true 2>&1 \
          | sed -n 's/.*Authentications that can continue: //p' | head -n 1 || true)
if [[ -n $methods && ! $methods =~ password && ! $methods =~ keyboard-interactive ]]; then
  pass "server offers: $methods (no password methods)"
else
  fail "server offers: '${methods:-unknown}' (password methods must be off)"
fi
if ssh "${opts[@]}" "root@$target" true >/dev/null 2>&1; then fail "root can log in over SSH"; else pass "root login is refused"; fi

if ((fails == 0)); then echo "All checks passed. Finish your incident note and runbook entry."; else echo "$fails check(s) failed."; fi
exit $((fails > 0))
