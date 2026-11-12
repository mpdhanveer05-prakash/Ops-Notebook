#!/usr/bin/env bash
# C02-LAB19 setup for the PRACTICE SERVER (rehearsal mode, and what CI runs): a second, lab-only sshd listening on
# 127.0.0.1:2222 with its own configuration in /etc/c02-lab19, starting from a weak baseline (root and password
# logins allowed). The machine's real sshd on port 22 and its configuration are never touched.
# Accounts: asha (group ops) and tom (not in ops), created if missing (the C02-LAB07 accounts).
# Ubuntu 24.04 or Rocky Linux 9. Needs root. The real lab on ubu1/rocky1 needs no setup: follow README.md.
set -euo pipefail
[[ $EUID -eq 0 ]] || exec sudo bash "$0" "$@"

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
state=/var/lib/c02-lab19
conf=/etc/c02-lab19
bash "$here/cleanup.sh" >/dev/null 2>&1 || true
mkdir -p "$state/client" "$conf/sshd_config.d"
touch "$state/sim"

if [[ ! -x /usr/sbin/sshd ]]; then
  if command -v apt-get >/dev/null; then
    DEBIAN_FRONTEND=noninteractive apt-get install -y -q openssh-server
    systemctl disable --now ssh.socket ssh.service 2>/dev/null || true   # the lab only needs the binary
  else
    dnf install -y -q openssh-server
  fi
  touch "$state/installed-openssh"
fi
command -v ssh >/dev/null || { echo "setup: the ssh client is missing" >&2; exit 1; }

getent group ops >/dev/null || { groupadd ops; echo group:ops >> "$state/created"; }
for u in asha tom; do
  id "$u" >/dev/null 2>&1 || { useradd -m -s /bin/bash "$u"; echo "user:$u" >> "$state/created"; }
done
usermod -aG ops asha
if id -nG tom | tr ' ' '\n' | grep -qx ops; then gpasswd -d tom ops >/dev/null; fi

ssh-keygen -q -t ed25519 -N '' -C 'c02-lab19 practice host key' -f "$conf/ssh_host_ed25519_key"
cat > "$conf/sshd_config" <<'EOF'
# Practice sshd for C02-LAB19: 127.0.0.1:2222 only. Drop-ins first, so their values win (first value wins).
Include /etc/c02-lab19/sshd_config.d/*.conf
Port 2222
ListenAddress 127.0.0.1
HostKey /etc/c02-lab19/ssh_host_ed25519_key
PidFile /run/c02-lab19-sshd.pid
UsePAM yes
# A weak starting point, as found on many neglected servers:
PermitRootLogin yes
PasswordAuthentication yes
KbdInteractiveAuthentication yes
Subsystem sftp internal-sftp
EOF
chmod 600 "$conf/sshd_config"

if command -v getenforce >/dev/null && [[ $(getenforce) == Enforcing ]]; then
  # SELinux lets sshd bind only ports of type ssh_port_t (22 by default).
  semanage port -a -t ssh_port_t -p tcp 2222 2>/dev/null || semanage port -m -t ssh_port_t -p tcp 2222
  touch "$state/selinux-port"
fi
mkdir -p /run/sshd && chmod 0755 /run/sshd          # privilege-separation directory (Ubuntu)
/usr/sbin/sshd -t -f "$conf/sshd_config"
systemd-run --quiet --unit=c02-lab19-sshd /usr/sbin/sshd -D -e -f "$conf/sshd_config"
sleep 1
ss -ltn 'sport = :2222'
echo "setup: practice sshd on 127.0.0.1:2222 (weak baseline). Users: asha (ops), tom. See README.md, rehearsal mode."
