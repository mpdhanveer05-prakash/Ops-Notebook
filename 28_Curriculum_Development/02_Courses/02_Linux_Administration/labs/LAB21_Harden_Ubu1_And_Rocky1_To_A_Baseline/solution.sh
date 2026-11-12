#!/usr/bin/env bash
# C02-LAB21 reference solution: apply the 15-item baseline on ubu1 (Ubuntu 24.04) or rocky1 (Rocky Linux 9),
# then record the "after" Lynis audit. Keep a second SSH session open while it runs (firewall and sshd change).
# In CI (CI=true) the system is not upgraded and ufw is configured but NOT enabled, so the runner is never cut off.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=files/lab21_common.sh
source "$here/files/lab21_common.sh"

echo "== 1 patch now"
if [[ $IN_CI == true ]]; then
  echo "(CI: skipped)"
elif [[ $FAMILY == debian ]]; then
  as_root apt-get update -qq && as_root env DEBIAN_FRONTEND=noninteractive apt-get upgrade -y -qq
else
  as_root dnf upgrade -y -q --security
fi

echo "== 2-3 automatic security updates and the restart checker"
if [[ $FAMILY == debian ]]; then
  pkg_install unattended-upgrades needrestart
  printf '%s\n' 'APT::Periodic::Update-Package-Lists "1";' 'APT::Periodic::Unattended-Upgrade "1";' \
    | as_root tee /etc/apt/apt.conf.d/20auto-upgrades >/dev/null
else
  pkg_install dnf-automatic dnf-plugins-core
  as_root sed -i -E 's/^upgrade_type[[:space:]]*=.*/upgrade_type = security/; s/^apply_updates[[:space:]]*=.*/apply_updates = yes/' \
    /etc/dnf/automatic.conf
  as_root systemctl enable --now dnf-automatic.timer
fi

echo "== 4 remove the unused legacy service"
as_root systemctl disable --now "$LEGACY_UNIT" 2>/dev/null || true
as_root rm -f "/etc/systemd/system/$LEGACY_UNIT.service"
as_root systemctl daemon-reload

echo "== 5-8 host firewall: SSH and the app port only from $NET"
if [[ $FAMILY == debian ]]; then
  command -v ufw >/dev/null || pkg_install ufw
  as_root ufw default deny incoming
  as_root ufw default allow outgoing
  as_root ufw allow from "$NET" to any port 22 proto tcp comment 'SSH from host-only network'
  as_root ufw allow from "$NET" to any port "$APP_PORT" proto tcp comment 'brewbase-orders'
  if [[ $IN_CI == true ]]; then echo "(CI: rules added, ufw not enabled)"; else as_root ufw --force enable; fi
  as_root ufw show added
else
  as_root firewall-cmd -q --permanent --zone=internal --add-source="$NET"
  for svc in cockpit dhcpv6-client mdns samba-client; do
    as_root firewall-cmd -q --permanent --zone=internal --remove-service="$svc" 2>/dev/null || true
  done
  as_root firewall-cmd -q --permanent --zone=internal --add-service=ssh
  as_root firewall-cmd -q --permanent --zone=internal --add-port="$APP_PORT/tcp"
  for svc in ssh cockpit; do
    as_root firewall-cmd -q --permanent --zone=public --remove-service="$svc" 2>/dev/null || true
  done
  as_root firewall-cmd -q --reload
  as_root firewall-cmd --list-all --zone=internal
fi

echo "== 9 SSH: no root, no passwords (validate before reload)"
command -v sshd >/dev/null || [[ -x /usr/sbin/sshd ]] || pkg_install openssh-server
printf '%s\n' '# C02-LAB21 baseline' 'PermitRootLogin no' 'PasswordAuthentication no' 'KbdInteractiveAuthentication no' \
  | as_root tee "$SSHD_DROPIN" >/dev/null
as_root chmod 600 "$SSHD_DROPIN"
as_root mkdir -p -m 0755 /run/sshd
as_root /usr/sbin/sshd -t
if systemctl is-active --quiet "$(ssh_unit)"; then as_root systemctl reload "$(ssh_unit)"; fi

echo "== 10 fail2ban for SSH"
if [[ $FAMILY == debian ]]; then pkg_install fail2ban python3-systemd; else pkg_install epel-release && pkg_install fail2ban; fi
printf '%s\n' '[sshd]' 'enabled  = true' 'backend  = systemd' 'maxretry = 5' 'findtime = 10m' 'bantime  = 1h' \
  "ignoreip = 127.0.0.1/8 ::1" | as_root tee "$JAIL" >/dev/null
as_root systemctl enable fail2ban >/dev/null 2>&1
as_root systemctl restart fail2ban
for _ in $(seq 20); do as_root fail2ban-client status sshd >/dev/null 2>&1 && break; sleep 0.5; done
as_root fail2ban-client status sshd | head -n 3

echo "== 11 mandatory access control enforcing"
if [[ $FAMILY == debian ]]; then
  as_root aa-status --enabled && echo "AppArmor enabled"
else
  as_root sed -i 's/^SELINUX=.*/SELINUX=enforcing/' /etc/selinux/config
  [[ $(getenforce) == Enforcing ]] || as_root setenforce 1
  getenforce
fi

echo "== 12 sudo use logged to its own file"
echo 'Defaults logfile="/var/log/sudo.log"' | as_root tee "$SUDOERS_LOG.tmp" >/dev/null
as_root chmod 440 "$SUDOERS_LOG.tmp"
as_root visudo -cqf "$SUDOERS_LOG.tmp" && as_root mv "$SUDOERS_LOG.tmp" "$SUDOERS_LOG"
as_root true   # a first logged command

echo "== 13 password quality"
[[ $FAMILY == debian ]] && pkg_install libpam-pwquality
as_root install -d -m 755 /etc/security/pwquality.conf.d
printf '%s\n' '# C02-LAB21 baseline' 'minlen = 12' 'minclass = 3' | as_root tee "$PWQ" >/dev/null

echo "== 14 review listeners"
as_root ss -tulpn

echo "== 15 the 'after' audit"
lynis_run after
echo "Before: $(lynis_index before)  After: $(lynis_index after)"
