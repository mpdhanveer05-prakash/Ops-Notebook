# C02-LAB25 Inherit a neglected server

> Lesson: [C02-L25 Day-to-day server operations and handover](../../lessons/L25_Day_To_Day_Server_Operations_And_Handover.md) · Tier: `local-vm` · Cost: free · About 90 minutes · Status: draft (scripts not yet run on the course VMs)

## Objective

A setup script turns a Rocky Linux 9 VM into **legacy1**: a server whose administrator left without writing anything down. Its clock is five hours behind with time synchronisation disabled, a kernel update is installed but was never booted, a unit has been failing unnoticed, an unknown service listens on the network, and there is no documentation. Inventory it, fix the faults, schedule the reboot correctly, and write a one-page runbook.

## Environment and cost

A Rocky Linux 9 VM you can break: a **linked clone of rocky1** (recommended; name it legacy1) or rocky1 itself after a snapshot. Free. Internet access through NAT is needed for the kernel step and for time synchronisation. **Take a snapshot first** (`before-lab25`). On Hyper-V, switch off the VM's *Time synchronization* integration service for the lab, or the host will quietly correct the clock.

## Prerequisites

- C02-L25 read; C02-L21 (patching, restarts), C02-L22 (resources), C02-L23 (boot, kernels) and C02-L24 (scripts) done.
- Your admin account on the VM with sudo and SSH keys.

## Tools and versions

| Tool | Notes |
|---|---|
| Rocky Linux 9.x, systemd 252 | `hostnamectl`, `timedatectl`, `systemctl`, `journalctl` |
| chrony | `chronyd`, `chronyc tracking`, `chronyc sources` |
| dnf with dnf-plugins-core | `dnf needs-restarting -r`, `rpm -q kernel-core` |
| util-linux, iproute2 | `lscpu`, `lsblk`, `ip -br a`, `ss -tulpn` |

## What you will build (sketch)

```text
handover note ─► INVENTORY (read-only) ─► FINDINGS ─► FIX one at a time ─► REBOOT in a window ─► VERIFY ─► RUNBOOK
                 hostnamectl timedatectl   clock 5h behind      chronyd on      kernel = newest      check.sh  purpose, access,
                 lscpu lsblk ip -br a      failed unit          fix ExecStart                                  services, checks,
                 systemctl --failed        :8081 listener       disable it                                     known issues
                 ss -tulpn  needs-restarting  pending kernel
```

## Steps

### Step 1: create legacy1

```bash
# on the VM, as your admin user, after the snapshot
cd ~/lab25 && bash setup.sh --i-have-a-snapshot
```

(Copy the lab folder there first with `scp -r ~/c02-labs/LAB25_Inherit_A_Neglected_Server legacy1:lab25`.) Read the handover note it prints. That is all the information you get.

### Step 2: inventory before you touch anything

Run the inventory commands of lesson section 4.5 and save the output: `bash -c '...' > ~/inventory-$(date +%F).txt` or simply copy it into your notes. Write down every finding, with the command that showed it. Do not fix anything yet.

### Step 3: fix, one finding at a time

For each finding: evidence, decision, one change, verification. Expect to deal with time, a failed unit, a listener, and a pending reboot. For anything you stop or disable, record why. Copy files before editing them.

### Step 4: schedule and perform the reboot

Decide when the reboot would happen on a real server (lesson 4.4) and write it in the runbook. In the lab, perform it now: `sudo systemctl reboot`. After the reboot, check the kernel and the clock again.

### Step 5: write the runbook

Create `~/runbook-legacy1.md` with Markdown headings for **Purpose**, **Access**, **Services**, **Checks** and **Known issues** (lesson 4.7). It must mention each unit you changed and how time is synchronised.

## Validation

```bash
bash check.sh
```

```text
PASS time: NTP synchronisation is enabled
PASS time: chronyd is enabled and running
PASS time: the clock is synchronised
PASS units: no failed units
PASS units: nightly-report runs /opt/legacy/bin/nightly-report.sh, which exists
PASS listeners: legacy-debug is stopped and disabled
PASS listeners: nothing listens on port 8081
PASS kernel: running 5.14.0-...el9_x.x86_64 is the newest installed
PASS kernel: no reboot pending
PASS hostname: legacy1
PASS runbook: has a 'purpose' section
...
PASS runbook: 34 non-empty lines
All checks passed. legacy1 is yours, and documented.
```

`solution.sh` is a reference walk-through; read it after you pass. In automated runs (CI) only the unit and listener faults are applied, and the time, kernel and hostname lines print `SKIP`.

## Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `dnf` errors about metadata or certificates "not yet valid" | The clock is behind | Fix time first: that is why time is the first item |
| `timedatectl` says synchronized: no for minutes | chronyd has no reachable sources, or is still slewing | `chronyc sources -v`; `sudo chronyc makestep` once sources are reachable |
| Clock jumps back after you fixed it | Hypervisor time sync fighting chrony, or chronyd disabled again | Check `systemctl is-enabled chronyd`; turn off hypervisor time sync for the lab |
| "kernel: running X, newest installed Y" after reboot | GRUB default points to an older kernel | `sudo grubby --default-kernel`; `sudo grubby --set-default /boot/vmlinuz-Y` (C02-L23) |
| check says the hostname is wrong | You renamed the server | Agreeing a new name is a change for the owner; keep `legacy1` and document it |
| `nightly-report` still failed after fixing the path | `daemon-reload` or `reset-failed` missing | `sudo systemctl daemon-reload && sudo systemctl reset-failed nightly-report && sudo systemctl start nightly-report` |

## Cleanup

`bash cleanup.sh` removes the lab's units and `/opt/legacy` (`bash check.sh --cleaned` confirms). Keep the runbook: it is part of your P01 portfolio. If you used a clone, delete the clone when done; if you used rocky1, restore its hostname with `sudo hostnamectl set-hostname rocky1` or revert to the snapshot.

## Stretch goals

1. Turn your inventory commands into `inventory.sh` (C02-L24 style) that writes a dated Markdown file, ShellCheck-clean.
2. Add a "Change log" section to the runbook and record every change you made with date and reason.
3. Ask a classmate to follow only your runbook to check legacy1's health; fix every step they could not follow.
