# C02-L25 Practical assignment: reference solution

Open only after you have a complete answer of your own.

## inventory.sh

Checked with `bash -n` and ShellCheck (no findings) and dry-run on the authors' workstation (Git Bash, where the Linux-only commands are simply reported as missing in the output); not yet run on the course VMs.

```bash
#!/usr/bin/env bash
# inventory.sh - write a dated, read-only Markdown inventory of this server.
# Usage: ./inventory.sh [OUTPUT_DIR]   (default: current directory; run with sudo for listener and shadow details)
# Exit status: 0 = written, 1 = output directory missing
set -u

out_dir=${1:-.}
if [[ ! -d $out_dir ]]; then
  echo "error: $out_dir is not a directory" >&2
  exit 1
fi
out="$out_dir/inventory-$(hostname)-$(date +%F).md"

# section TITLE COMMAND...: a heading and the command's output in a code block
section() {
  local title=$1
  shift
  printf '\n## %s\n\n```text\n$ %s\n' "$title" "$*"
  "$@" 2>&1
  printf '```\n'
}

{
  echo "# Inventory of $(hostname), $(date -u '+%Y-%m-%d %H:%M UTC')"
  section "Identity" hostnamectl
  section "Time" timedatectl
  section "CPU" lscpu
  section "Memory" free -h
  section "Disks" lsblk
  section "Filesystems" df -h -x tmpfs -x devtmpfs
  section "Addresses" ip -br a
  section "Routes" ip route
  section "Hosts file" cat /etc/hosts
  section "Running services" systemctl list-units --type=service --state=running --no-pager
  section "Failed units" systemctl list-units --failed --no-pager
  section "Timers" systemctl list-timers --no-pager
  section "Listeners" ss -tulpn
  section "Recent logins" last -n 10
  # shellcheck disable=SC2016  # $3 is awk's field, not a shell variable
  section "Human accounts" awk -F: '$3 >= 1000 && $3 != 65534' /etc/passwd
  if command -v dnf >/dev/null; then
    section "Reboot needed" dnf -q needs-restarting -r
  else
    section "Reboot needed" ls /var/run/reboot-required
  fi
} >"$out"

echo "written: $out"
```

Design notes: `section` prints a heading and runs a command inside a fenced block, so the file renders as readable Markdown and each output is labelled with the exact command; failures are captured (`2>&1`) rather than stopping the inventory; the file name contains host and date, so inventories accumulate as history.

## Runbook skeleton (rocky1, excerpt)

```text
# Runbook: rocky1
## Purpose        Brewbase lab server (RHEL family): brewbase-orders on :3000, SELinux practice. Owner: asha.
## Access         SSH keys, group ops (AllowGroups ops); console via VirtualBox; sudo through wheel; root locked.
## Services       sshd :22 · brewbase-orders :3000 (user brewbase, MemoryMax=256M) · chronyd · firewalld
                  (zone internal = 192.168.56.0/24) · fail2ban · sysstat timers · dnf-automatic.timer
## Checks         1 timedatectl -> synchronized: yes   2 systemctl --failed -> 0 units
                  3 curl -s http://rocky1:3000/healthz -> {"status": "ok"}   4 sudo ss -tulpn -> only 22, 3000, 323/udp lo
                  5 dnf needs-restarting -r -> exit 0   6 df -h / /var/log/brewbase -> below 80%
## Known issues   GRUB menu visible 5 s (lab convenience; review if VM shared). Lynis: separate /var not done
                  (accepted for lab; review before P01 exposure).
## Change log     2026-11-12 runbook created; baseline re-checked (C02-LAB21 check.sh all PASS).
```

**Maintenance window paragraph (example):** security updates install daily (unattended-upgrades on ubu1, dnf-automatic on rocky1). Every Tuesday 07:00 UTC: check `needrestart -r l` / `dnf needs-restarting -r`; if a reboot is needed, confirm the GRUB default, reboot, then run checks 1-6 and note the result.

## P01 README mapping (example)

| P01 element | Evidence in the repository |
|---|---|
| Two rebuildable VMs | `cloud-init/ubu1.yaml`, `inventory/` |
| Users, groups, sudo | `scripts/onboard.sh`, `runbooks/*` Access |
| Key-only SSH | `notes/LAB19.md`, `notes/LAB20-incident.md` |
| Firewall, unattended upgrades | `checks/lab21-check-ubu1.txt`, `checks/lab21-check-rocky1.txt` |
| systemd service with logs | `units/brewbase-orders.service`, `logrotate/brewbase` |
| Storage by UUID, LVM | `notes/LAB15.md`, fstab excerpts |
| Weekly resource and login report | `scripts/resource-report.sh`, `reports/` (missing: login part - to do) |
| Troubleshooting log | `notes/` incident notes LAB05-LAB25 |

## Marking notes

- Inventory and runbook commands must run as written; untested commands are the most common failure.
- Known issues need a reason and a review condition.
- It is fine, even good, that the mapping lists missing pieces: P01 starts from an honest gap list.
