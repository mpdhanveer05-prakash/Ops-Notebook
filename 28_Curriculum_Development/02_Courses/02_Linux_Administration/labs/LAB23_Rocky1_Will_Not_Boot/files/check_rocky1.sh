#!/usr/bin/env bash
# C02-LAB23 Part B check. Run ON rocky1 as your admin user after recovery:  bash check_rocky1.sh
# It uses sudo, so it also proves that your admin rights are back.
# shellcheck disable=SC2015  # pass and fail always return 0
set -euo pipefail
fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }

if sudo -v; then pass "admin: sudo works for $(id -un)"; else fail "admin: sudo does not work for $(id -un)"; exit 1; fi
id -nG | grep -qw wheel && pass "admin: $(id -un) is in wheel" || fail "admin: $(id -un) is not in wheel (log out and in again after fixing)"

def=$(systemctl get-default 2>/dev/null || true)
[[ $def == multi-user.target ]] && pass "boot: default target is multi-user.target" || fail "boot: default target is '${def:-unresolvable}'"
active=$(systemctl is-active multi-user.target || true)
[[ $active == active ]] && pass "boot: multi-user.target is active now" || fail "boot: multi-user.target is '$active'"
state=$(systemctl is-system-running 2>/dev/null || true)
[[ $state == running ]] && pass "boot: system state is running (no failed units)" \
                        || fail "boot: system state is '$state' ($(systemctl --failed --no-legend --plain | awk '{print $1}' | paste -sd' '))"

# fstab: every active entry exists, or has nofail
while read -r src mp _ opts _; do
  [[ -z $src || $src == \#* ]] && continue
  if [[ ,$opts, == *,nofail,* ]] || sudo findfs "$src" >/dev/null 2>&1 || [[ -e $src ]]; then
    pass "fstab: $mp ($src) is safe at boot"
  else
    fail "fstab: $mp needs $src, which does not exist, and has no nofail"
  fi
done < <(awk '{print $1, $2, $3, $4}' /etc/fstab)

[[ $(getenforce) == Enforcing ]] && pass "selinux: enforcing" || fail "selinux: $(getenforce)"
[[ -e /.autorelabel ]] && fail "selinux: /.autorelabel still pending (reboot once more)" || pass "selinux: no relabel pending"
wrong=$(sudo restorecon -n -v /etc/shadow /etc/passwd /etc/group /etc/gshadow /etc/fstab /etc/systemd/system/default.target 2>&1 || true)
[[ -z $wrong ]] && pass "selinux: labels on the files you edited are correct" || fail "selinux: wrong labels: $wrong"

if ((fails == 0)); then echo "All checks passed. Finish your incident note."; else echo "$fails check(s) failed."; fi
exit $((fails > 0))
