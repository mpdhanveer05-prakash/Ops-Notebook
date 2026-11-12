#!/usr/bin/env bash
# C02-LAB23 Part B: make rocky1 (Rocky Linux 9) unbootable in three ways and lock you out of admin rights.
#   sudo bash break_rocky1.sh --i-have-a-snapshot
# Run ON rocky1 as your admin user. TAKE A SNAPSHOT FIRST: this changes the boot configuration of the VM.
# Faults: (1) an /etc/fstab entry for a disk that does not exist, without nofail;
#         (2) default.target pointing at a misspelt unit name;
#         (3) root's password set to a random value nobody knows, and your account removed from wheel.
# Nothing happens until you reboot (sudo systemctl reboot); your current sudo still works until then.
set -euo pipefail
((EUID == 0)) || { echo "ERROR: run with sudo" >&2; exit 1; }
[[ ${1:-} == --i-have-a-snapshot ]] || { echo "ERROR: take a snapshot of rocky1, then add --i-have-a-snapshot" >&2; exit 1; }
# shellcheck disable=SC1091
. /etc/os-release
[[ ${ID:-} == rocky ]] || { echo "ERROR: this script is for rocky1 (Rocky Linux 9)" >&2; exit 1; }
user=${LAB_USER:-${SUDO_USER:-}}
[[ -n $user && $user != root ]] || { echo "ERROR: run it with sudo from your admin account, or set LAB_USER" >&2; exit 1; }
id -nG "$user" | grep -qw wheel || { echo "ERROR: $user is not in wheel; nothing to remove" >&2; exit 1; }
passwd -S "$user" | grep -Eq ' (P|PS) ' || { echo "ERROR: $user has no usable password; set one first (sudo passwd $user)" >&2; exit 1; }

record=/root/.lab23-faults
cp -p /etc/fstab /root/fstab.before-lab23

# 1 a disk that "was removed"
gone=$(cat /proc/sys/kernel/random/uuid)
mkdir -p /srv/archive
printf 'UUID=%s /srv/archive            xfs     defaults        0 0\n' "$gone" >>/etc/fstab
systemctl daemon-reload
echo "fstab: UUID=$gone /srv/archive (no such disk, no nofail)" >"$record"

# 2 a typo in the default target
ln -sfn /usr/lib/systemd/system/multi-user.targt /etc/systemd/system/default.target
echo "default.target -> /usr/lib/systemd/system/multi-user.targt" >>"$record"

# 3 unknown root password, no wheel
head -c 24 /dev/urandom | base64 | sed "s/^/root:/" | chpasswd
gpasswd -d "$user" wheel >/dev/null
echo "root: random password; $user removed from wheel" >>"$record"

cat <<EOF

rocky1 is broken. Reboot it now from this session:  sudo systemctl reboot
Then watch the console. Ticket OPS-3402: "rocky1 does not come back after maintenance; Asha has no sudo and
nobody knows the root password." Restore a normal boot to multi-user.target, Asha's admin rights and SELinux
labels, then run files/check_rocky1.sh on rocky1. 'sudo cat $record' shows what was done (afterwards!).
EOF
