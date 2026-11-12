#!/usr/bin/env bash
# C02-LAB20 Part B: break SSH access to rocky1 (Rocky Linux 9) in three ways. Run ON rocky1, from its hypervisor
# console or an SSH session, as your ops user:   sudo bash break_rocky1.sh
# Take a snapshot of rocky1 first. Your current SSH session survives; new logins will fail.
# Faults: (1) a typo in the sshd hardening drop-in, then a restart; (2) a firewalld rule that drops port 22 in the
# zone of the interface that faces ubu1; (3) the ops user's home directory made group-writable.
set -euo pipefail
((EUID == 0)) || { echo "ERROR: run with sudo" >&2; exit 1; }
# shellcheck disable=SC1091
. /etc/os-release
[[ ${ID:-} == rocky ]] || { echo "ERROR: this script is for rocky1 (Rocky Linux 9)" >&2; exit 1; }
user=${LAB_USER:-${SUDO_USER:-}}
[[ -n $user && $user != root ]] || { echo "ERROR: run it with sudo from your ops account, or set LAB_USER" >&2; exit 1; }
peer=${LAB_PEER:-ubu1}
systemctl is-active --quiet firewalld || { echo "ERROR: firewalld is not running; start it first" >&2; exit 1; }

record=/root/.lab20-faults
: >"$record"

# 1. A typo in the drop-in that holds PasswordAuthentication (or a new drop-in if C02-LAB19's file is missing)
dropin=$(grep -lE '^[[:space:]]*PasswordAuthentication[[:space:]]+no' /etc/ssh/sshd_config.d/*.conf 2>/dev/null | head -n 1 || true)
if [[ -z $dropin ]]; then
  dropin=/etc/ssh/sshd_config.d/40-hardening.conf
  printf '%s\n' 'PermitRootLogin no' 'PasswordAuthentication no' 'KbdInteractiveAuthentication no' 'AllowGroups ops' >"$dropin"
  chmod 600 "$dropin"
fi
sed -i -E 's/^([[:space:]]*)PasswordAuthentication([[:space:]]+no)/\1PasswordAuthentcation\2/' "$dropin"
echo "sshd: typo 'PasswordAuthentcation' in $dropin, then systemctl restart sshd" >>"$record"

# 2. A firewalld rich rule that drops port 22 in the zone of the interface that faces ubu1
peer_ip=$(getent hosts "$peer" | awk '{print $1; exit}' || true)
[[ -n $peer_ip ]] || { echo "ERROR: cannot resolve $peer; set LAB_PEER to ubu1's host-only address" >&2; exit 1; }
iface=$(ip -o route get "$peer_ip" | sed -n 's/.* dev \([^ ]*\).*/\1/p')
zone=$(firewall-cmd --get-zone-of-interface="$iface" 2>/dev/null || firewall-cmd --get-default-zone)
rule='rule family="ipv4" port port="22" protocol="tcp" drop'
firewall-cmd -q --permanent --zone="$zone" --add-rich-rule="$rule"
firewall-cmd -q --reload
echo "firewalld: zone $zone (interface $iface): $rule" >>"$record"

# 3. A group-writable home: sshd's StrictModes then ignores the user's authorized_keys
chmod g+w "/home/$user"
echo "home: chmod g+w /home/$user" >>"$record"

systemctl restart sshd 2>/dev/null || true
cat <<TICKET

rocky1 is broken (3 faults on this server). When you have finished, 'sudo cat $record' shows what was done.
Now run files/break_ubu1.sh on ubu1, then work from ubu1 (and from the rocky1 console only when you must).
TICKET
