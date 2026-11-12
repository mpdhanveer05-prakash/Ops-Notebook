#!/usr/bin/env bash
# C02-LAB25 reference solution: inventory legacy1, fix what the inventory shows, write the runbook, and say
# when to reboot. On the VM the kernel item needs that reboot afterwards (sudo systemctl reboot), then check.sh.
# In CI (CI=true) the clock and kernel steps are skipped, as in setup.sh.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=files/lab25_common.sh
source "$here/files/lab25_common.sh"

echo "== inventory (read-only)"
hostnamectl 2>/dev/null | sed -n '1,8p' || hostname
timedatectl || true
lscpu | sed -n '1,8p'
lsblk -o NAME,SIZE,TYPE,MOUNTPOINTS 2>/dev/null || lsblk
ip -br a
systemctl list-units --failed --no-pager || true
as_root ss -tulpn
echo "running kernel $(uname -r), newest installed $(newest_kernel)"

echo "== 1 time: re-enable synchronisation (chronyd steps a large offset at start-up)"
if [[ $IN_CI == true ]]; then
  echo "(CI: skipped)"
else
  as_root systemctl enable --now "$(time_unit)"
  as_root timedatectl set-ntp true
  if [[ $FAMILY == rhel ]]; then
    as_root chronyc -a makestep >/dev/null || true
    chronyc waitsync 30 0.5 >/dev/null 2>&1 || true
    chronyc tracking | sed -n '1,6p'
  fi
  timedatectl | grep -E 'synchronized|NTP service'
fi

echo "== 2 the failed unit: find out why, fix the path"
systemctl status "$FAILED_UNIT" --no-pager | head -n 8 || true
as_root journalctl -u "$FAILED_UNIT" -n 5 --no-pager || true
as_root sed -i "s|^ExecStart=/usr/local/bin/nightly-report.sh|ExecStart=$LEGACY_DIR/bin/nightly-report.sh|" \
  "/etc/systemd/system/$FAILED_UNIT.service"
as_root systemctl daemon-reload
as_root systemctl reset-failed "$FAILED_UNIT" || true
as_root systemctl start "$FAILED_UNIT"
systemctl show -p Result --value "$FAILED_UNIT"

echo "== 3 the unknown listener: identify, then stop and disable (it served $LEGACY_DIR, including a password)"
systemctl status "$DEBUG_UNIT" --no-pager | head -n 6 || true
as_root systemctl disable --now "$DEBUG_UNIT"

echo "== 4 runbook"
cat >"$RUNBOOK" <<EOF
# Runbook: legacy1

## Purpose
Runs the Brewbase nightly disk and uptime report (\`$FAILED_UNIT.service\`, writes /var/tmp/nightly-report.txt).
Owner: ops team (taken over $(date -u +%F)). No customer-facing service.

## Access
- SSH as members of the ops group, keys only (C02-L19 hardening). Console via the hypervisor.
- Admin rights through sudo (wheel). Root is locked.

## Services
| Unit | Purpose | Expected state |
|---|---|---|
| sshd | Remote administration | active, port 22 |
| $(time_unit) | Time synchronisation (chrony) | active, synchronised |
| $FAILED_UNIT | Nightly report job, script in $LEGACY_DIR/bin | oneshot, last result success |
| $DEBUG_UNIT | Old debug web server on port $DEBUG_PORT that exposed $LEGACY_DIR | DISABLED on purpose, do not re-enable |

## Checks
1. \`timedatectl\` shows "System clock synchronized: yes"; \`chronyc tracking\` offset in milliseconds.
2. \`systemctl --failed\` is empty.
3. \`sudo ss -tulpn\` shows only sshd (22) and chronyd (323/udp, loopback).
4. \`dnf needs-restarting -r\` says no reboot needed; \`uname -r\` equals the newest \`rpm -q kernel-core\`.
5. \`df -h /\` below 80%.

## Known issues
- $LEGACY_DIR/conf/app.ini contains a plain-text password; it was exposed by $DEBUG_UNIT. Rotate it with the
  application owner (ticket to be raised) and restrict the file to root (chmod 600).
- The report job has no schedule yet (it ran only at boot). Scheduling is C06; until then run it by hand if needed.
- Kernel updates are applied automatically but need a planned reboot in the Tuesday 07:00 UTC window.

## Change log
- $(date -u +%F): clock re-synchronised (chronyd enabled), report job path fixed, debug service disabled,
  reboot scheduled for the pending kernel.
EOF
as_root chmod 600 "$LEGACY_DIR/conf/app.ini"
echo "runbook written: $RUNBOOK"

echo "== 5 kernel"
if [[ $IN_CI == true ]]; then
  echo "(CI: skipped)"
elif reboot_pending; then
  echo "A reboot is required to run kernel $(newest_kernel). In real life: announce it and use the maintenance"
  echo "window. In the lab: sudo systemctl reboot   then run: bash check.sh"
fi
