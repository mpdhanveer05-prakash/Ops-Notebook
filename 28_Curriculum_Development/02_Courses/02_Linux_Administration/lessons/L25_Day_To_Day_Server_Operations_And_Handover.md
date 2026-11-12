---
id: C02-L25
course: C02
module: C02-M8
title: Day-to-day server operations and handover
level: intermediate
type: hands-on
estimated_minutes: 150
prerequisites: [C02-L21, C02-L23, C02-L24]
environment: local-vm
cost: "Free"
tools: ["rocky1 (or a linked clone, legacy1): Rocky Linux 9 (C02-L02)", "ubu1: Ubuntu Server 24.04 LTS", "systemd 252 / 255 (hostnamectl, timedatectl, systemctl)", "chrony (Rocky default; Ubuntu 24.04 defaults to systemd-timesyncd)", "dnf needs-restarting (dnf-plugins-core), needrestart (Ubuntu)", "util-linux and iproute2 (lscpu, lsblk, ip, ss)", "diff, cp"]
diagrams: []
labs: [C02-LAB25]
deprecations: []
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# Day-to-day server operations and handover

## 1. Lesson introduction

Most of a server's life is not installation or incidents. It is the quiet daily work: keeping the clock right, applying updates and rebooting at a sensible time, making small configuration changes without breaking anything, and knowing what the server is for. When that work is neglected, nothing happens for weeks, and then several small problems surface together: log times that do not line up with anything, a security update that was installed but never took effect because nobody rebooted, a job that has silently failed every night, a forgotten debug service still listening on the network.

Sooner or later you will **inherit** such a server. A colleague changes teams, a contractor leaves, a company is acquired, and you receive a hostname and a sentence: "It runs some reporting. It's yours now." What you do in the first hour decides whether you own the server or it owns you: look before you touch, write down what you find, fix the faults in a safe order, and leave a runbook so that the next person does not start from zero.

**The problem this lesson solves:** you will configure time synchronisation, time zone and hostname correctly and understand why clock drift breaks systems; plan updates and reboots and detect when a restart is needed; take over an undocumented server with a repeatable inventory; diagnose the faults typical of neglect; and write a runbook. This is the last lesson of C02, so it also shows how everything you have built feeds into **project P01**.

## 2. Prerequisites

- Patching, automatic updates and restart checks with needrestart / `dnf needs-restarting` (C02-L21).
- Boot targets, kernels and GRUB defaults, and `journalctl -b -1` (C02-L23).
- Simple Bash scripts with arguments and exit codes (C02-L24).
- systemd units, failed states and the journal (C02-L11 to L13); `ss -tulpn` (C02-L18, C02-L21).
- Snapshots and linked clones in your hypervisor (C02-L02).

**Self-check:**
1. Which command shows every unit that is in the failed state?
2. On Rocky, which command tells you whether a reboot is needed after updates, and what does its exit status mean?
3. Which command maps a listening port to the process and unit that owns it?

## 3. Learning objectives

After this lesson you will be able to:

1. **Configure** time synchronisation, time zone and hostname correctly, and **explain** why clock drift breaks systems.
2. **Plan and apply** updates with reboots, detecting when a reboot or service restart is required.
3. **Take over** an undocumented server: inventory it, find its problems and **produce** a runbook.
4. **Diagnose** faults caused by clock skew, pending reboots and failed units during a handover.

## 4. Conceptual explanation

### 4.1 Time: why a few minutes matter

Computers keep time with a hardware clock that drifts: a few seconds a day is normal, and VMs drift more because they share CPUs and can be paused or restored from snapshots. **Time synchronisation** corrects the clock continuously against reference servers using NTP (Network Time Protocol; the protocol itself is C04).

Things that break when clocks are wrong, roughly in order of how small an error breaks them:

| Clock error | What breaks |
|---|---|
| Seconds | Correlating logs across servers ("which came first?"), distributed databases and consensus systems (C26), metrics graphs |
| A few minutes | Kerberos and Active Directory logins (default tolerance 5 minutes), one-time password codes (30-second windows), signed cloud API requests (providers reject requests with large skew), JWT/OIDC tokens with short lifetimes |
| Hours | Scheduled jobs run at the wrong time; caches and certificates that are "not valid yet" or "expired" near their boundaries; package-manager metadata and signatures that appear to come from the future |
| Days or more | Almost every TLS connection fails; software believes licences, certificates and passwords expired |

Two rules follow. **Every server synchronises its time**, always. And **servers run in UTC**: logs from servers in different countries line up, and nothing jumps during daylight-saving changes. People read local time; servers record UTC.

**The tools:**

- **`timedatectl`** shows and sets local time, time zone and whether synchronisation is on (`System clock synchronized: yes`, `NTP service: active`). `sudo timedatectl set-timezone UTC`; `sudo timedatectl set-ntp true` turns the distribution's sync service on.
- **chrony** (`chronyd` daemon, `chronyc` client) is the default on Rocky 9 and on Ubuntu from 25.10. Its configuration is `/etc/chrony.conf` (Rocky) or `/etc/chrony/chrony.conf` (Ubuntu). `chronyc tracking` shows the current offset and the reference; `chronyc sources -v` lists the servers it uses. By default it **steps** (jumps) the clock only when the error is large and the daemon has just started (`makestep` line), and otherwise **slews** it gradually, so time never runs backwards on a running system.
- **systemd-timesyncd** is the simpler client that Ubuntu 24.04 uses by default; `timedatectl timesync-status` shows its state. Installing chrony on Ubuntu replaces it. For these labs, either is fine as long as one is active.

**What changed:** old guides use `ntpd` and `ntpdate`; both are gone from current Rocky and Ubuntu defaults. Use chrony (or timesyncd).

### 4.2 Hostname and /etc/hosts

A server's **hostname** identifies it in prompts, logs, monitoring and certificates. `hostnamectl` shows it with the machine's OS, kernel and hardware summary; `sudo hostnamectl set-hostname NAME` changes the *static* hostname stored in `/etc/hostname`. Rules for servers:

- Use short, lowercase, meaningful names (`ubu1`, `brewbase-db1`), the same in your inventory, DNS and monitoring.
- Keep `/etc/hosts` consistent: if a line maps the server's old name to an address, update it; a stale entry makes `sudo` warn ("unable to resolve host") or programs connect to the wrong place (C02-L18, C02-L20).
- **Do not rename a server you inherit** without agreement: monitoring, backups, certificates and other servers may depend on the name. Record it instead, and change it later as a planned change.

### 4.3 Configuration change habits

Most outages follow a change. A few habits make changes safe and reversible on a single server (at scale, configuration management takes over: C14, starting with C14-L01):

1. **Copy before you edit:** `sudo cp -p /etc/chrony.conf /etc/chrony.conf.$(date +%F)`. `-p` keeps owner, mode and times.
2. **Look at what you changed:** `diff -u /etc/chrony.conf.2026-11-12 /etc/chrony.conf`. A one-line intended change that shows up as ten changed lines is a warning.
3. **Validate before applying** where a validator exists: `sshd -t`, `visudo -c`, `nginx -t`, `systemd-analyze verify`, `findmnt --verify`, `chronyd -p` (prints the parsed configuration).
4. **Apply, then verify from the outside** (the user's view, not only "the command printed nothing").
5. **Keep notes:** date, what, why, how to undo. A simple change log at the end of the runbook is enough.

### 4.4 Updates, restarts and reboots

C02-L21 set up automatic security updates. Day-to-day operations add **planning**:

- **Maintenance window:** an agreed, announced time when changes that interrupt service (reboots, major upgrades) may happen, for example "Tuesday 07:00-08:00 UTC". Users know to expect it; you avoid surprising anyone.
- **Detect what is needed** after updates:

| | Ubuntu 24.04 | Rocky Linux 9 |
|---|---|---|
| Reboot required? | File `/var/run/reboot-required` exists (and `/var/run/reboot-required.pkgs` lists why) | `dnf needs-restarting -r`: exit 1 and "Reboot is required" if core packages (kernel, glibc, systemd, ...) changed since boot |
| Which services need a restart? | `sudo needrestart -r l` (list only) | `sudo dnf needs-restarting -s` |
| Running vs installed kernel | `uname -r` vs `ls /boot/vmlinuz-*` | `uname -r` vs `rpm -q kernel-core` |

- **A safe reboot** in a window: announce; check that the server is healthy *before* (so you know what "normal" is); confirm the GRUB default is the new kernel (`grubby --default-kernel`, C02-L23); reboot from the console or a session you can lose; afterwards verify the kernel (`uname -r`), failed units, services and the application from the user's side; note it.
- **Never "update and walk away"** on a Friday evening, and never leave a server running an old kernel for months because "rebooting is scary": that is exactly how a neglected server accumulates risk. If reboots are scary, that is a finding in itself (no runbook, no tested recovery).

### 4.5 Taking over a server: inventory first

When you inherit a server, spend the first part of your time **only looking**. Every command below is read-only:

| Question | Command | What to note |
|---|---|---|
| What is it? | `hostnamectl` | Hostname, OS and version, kernel, virtualisation, hardware model |
| What time does it think it is? | `timedatectl`; `chronyc tracking` | Time zone, synchronised or not, offset |
| What hardware does it have? | `lscpu`, `free -h`, `lsblk`, `df -h` | CPUs, memory, disks and how full they are |
| How is it connected? | `ip -br a`, `ip route`, `cat /etc/hosts` | Addresses, default route, name mappings |
| What runs here? | `systemctl list-units --type=service --state=running`, `systemctl list-unit-files --state=enabled` | Services running and enabled at boot |
| What is broken? | `systemctl list-units --failed`, `journalctl -p err -b` | Failed units and recent errors |
| What listens on the network? | `sudo ss -tulpn` | Every port, process and address |
| What is pending? | `dnf needs-restarting -r` / `/var/run/reboot-required`, `dnf check-update` / `apt list --upgradable` | Reboots and updates waiting |
| Who uses it? | `last -n 20`, `getent passwd \| awk -F: '$3 >= 1000'`, `getent group wheel sudo` | Recent logins, human accounts, admins |
| What runs on a schedule? | `systemctl list-timers`, `ls /etc/cron.*`, `crontab -l -u USER` | Jobs (scheduling itself is C06-L17/L18) |

Save the output with the date (it is your "before" picture), then turn it into a list of **findings**: each one a fact with its evidence ("`ss -tulpn`: python3 listens on 0.0.0.0:8081, unit legacy-debug.service, not documented"). Only then decide what to change.

### 4.6 The usual faults of a neglected server, and the order to fix them

| Fault | How it shows | Fix | Why this order |
|---|---|---|---|
| **Clock skew, sync off** | `timedatectl`: not synchronised; log times wrong; TLS or package errors near certificate/metadata boundaries | Enable the sync service (`systemctl enable --now chronyd`, `timedatectl set-ntp true`), confirm with `chronyc tracking` | **First:** many other tools (package managers, TLS, logs you are about to read) depend on correct time |
| **Failed units** | `systemctl --failed`; `systemctl status UNIT` shows the error and exit code | Read the journal for the unit; fix the cause (path, permission, configuration); `daemon-reload`, `reset-failed`, start, confirm; or disable it deliberately and document why | A failed unit may be a job someone relies on |
| **Unknown listeners** | `ss -tulpn` shows a port nobody documented | Identify process → unit → package and purpose; ask the owner; stop and disable if unneeded (C02-L21) | Exposed services are a security risk; deciding needs the facts first |
| **Pending reboot** | `needs-restarting -r` / `reboot-required`; `uname -r` older than the newest kernel | Check the GRUB default, schedule it in a window, reboot, verify | **Last:** reboot once, after the other fixes, and prove the whole server comes back healthy |
| **No documentation** | You are reading this table | Write the runbook as you go | So the next person starts from facts |

### 4.7 Writing a runbook

A **runbook** is the short, practical document that lets someone who has never seen the server operate it: check its health, recognise known problems and do routine tasks. It is not a design document or a diary. A one-page runbook for a single server has five sections (on-call teams use the same idea at scale; C22-L07 covers how runbooks support an on-call rotation):

| Section | Contains |
|---|---|
| **Purpose** | What the server does, for whom, who owns it, how important it is |
| **Access** | How to log in (SSH, groups, keys), console access, where credentials are stored (not the credentials) |
| **Services** | Each service or job: unit name, purpose, port, expected state, where its config and logs live |
| **Checks** | Numbered health checks with exact commands and what "healthy" looks like |
| **Known issues** | Accepted problems, workarounds, deliberately disabled things and why, with review dates |

A change log at the end (date, change, reason) is a useful addition. Write commands that work as written, and test each one while you write it.

### 4.8 From C02 to project P01

**P01 Linux administration environment** is the capstone of this course (its full specification is written in a later phase of this programme; the brief it starts from is research seed B1). It asks you to build and operate two servers to a written specification and document them like a professional. Almost everything comes from labs you have done:

| P01 element (from the B1 brief) | Where you learned it |
|---|---|
| Two VMs, rebuildable | C02-L02 (cloud-init rebuild) |
| Users, groups and sudo to a specification | C02-L06, C02-L07, C02-LAB24 (onboarding script) |
| Key-only SSH | C02-L19, C02-L20 |
| Host firewall (ufw/nftables or firewalld) and unattended upgrades | C02-L21 (baseline) |
| A systemd service with logs | C02-L11 to L13 (brewbase-orders, journal, logrotate) |
| Storage, mounts by UUID, LVM | C02-L14, C02-L15 |
| Weekly report of disk, CPU and login activity | C02-L22 (sar history, report), C02-L21 (`last`, `lastb`, sudo log) |
| README with a troubleshooting log | Every incident note from LAB05 to LAB25, and this lesson's runbook |

Start a Git repository for P01 now (Git in depth is C09): put in your runbooks, incident notes, `onboard.sh`, your baseline check results and inventory outputs. When the P01 specification arrives, most of the evidence will already be there.

### Key terms

| Term | What it means | Often confused with |
|---|---|---|
| Clock skew | Difference between a machine's clock and true time (or another machine's) | Time zone difference |
| NTP / chrony | Protocol / daemon that keeps the clock synchronised | `date -s` (a one-off manual setting) |
| Step vs slew | Jump the clock at once vs adjust it gradually | |
| UTC | Coordinated Universal Time, the reference for server clocks | GMT/local time with daylight saving |
| Static hostname | The configured name in `/etc/hostname` | A DNS name pointing at the server |
| Maintenance window | Agreed time for disruptive changes | "Whenever it is quiet" |
| Pending reboot | Updates installed that need a reboot to take effect | A failed update |
| Inventory | Read-only snapshot of what a server is and runs | Asset register (organisation-wide) |
| Finding | A fact plus its evidence | An opinion or a fix |
| Runbook | Practical guide to operate and check a system | Design document, incident note |

## 5. Architecture and working principles

### 5.1 The handover workflow

```text
 handover note ──► 1 INVENTORY (read-only, saved with date)
                       │
                       ▼
                   2 FINDINGS (fact + evidence each)
                       │  order: time ─► failed units ─► listeners ─► updates/reboot ─► docs
                       ▼
                   3 FIX one finding at a time: copy before edit ─► change ─► validate ─► verify ─► note
                       │
                       ▼
                   4 REBOOT in a window (default kernel checked), then verify everything again
                       │
                       ▼
                   5 RUNBOOK: purpose · access · services · checks · known issues (+ change log)
```

The time service sits underneath everything else: it is a dependency of logging, package management, TLS and authentication, which is why it is fixed first. The reboot is last because it tests all other fixes at once: a server that comes back healthy after a clean reboot is genuinely fixed.

### 5.2 Working principles

- **Look before you touch; write before you forget.** The inventory is your evidence and your undo reference.
- **One change, one verification, one note.**
- **Fix dependencies first** (time, then what relies on it).
- **Prefer documenting over deleting** when you do not know why something exists: disable, observe, ask, then remove.
- **Reboot deliberately, never accidentally:** in a window, with the default kernel checked, and verified afterwards.
- **Leave it better documented than you found it.** The runbook is the deliverable that outlives your memory.

## 6. Real-world engineering examples

**The nightly job that stopped in March.** A team inherits a reporting server during a reorganisation. The inventory shows `report-export.service` failed; the journal says the script it runs was moved during a tidy-up months earlier. Finance had been building their monthly figures by hand since then, assuming "the export was retired". Fixing one path restored months of manual work, and the runbook gained a check: `systemctl --failed` must be empty, alerted by monitoring (C25).

**The clock that broke logins.** Users of an internal service start failing to log in through the company's single sign-on, but only on one server. Its clock is seven minutes fast: time synchronisation was switched off during a firewall change that blocked NTP, and nobody switched it back on. Signed login tokens issued by the identity provider look like they come from the future and are rejected. `timedatectl` shows "System clock synchronized: no"; enabling chrony and opening the NTP path fixed it. The prevention item: time synchronisation is part of the monitoring checks.

**The kernel that was never booted.** A security scan reports a kernel vulnerability on a server that "has all updates". It does: the fixed kernel was installed weeks ago, but the server had not rebooted since. `dnf needs-restarting -r` had been saying "Reboot is required" the whole time. The team adds a monthly reboot window and a dashboard of servers with pending reboots.

## 7. Technical demonstration

The demonstration uses **rocky1** (Rocky Linux 9) unless marked, with a snapshot taken first. It only changes the time zone, chrony's state (restored) and makes a copy-before-edit example.

> **About the outputs:** formats follow systemd 252, chrony 4.x and dnf on Rocky 9, but these commands have not yet been run on the course VMs by the authors. Times, offsets, names and versions will differ.

### 7.1 What is this machine?

```bash
# rocky1
hostnamectl
```

```text
 Static hostname: rocky1
       Icon name: computer-vm
         Chassis: vm 🖴
      Machine ID: 3f1c...
         Boot ID: 9d2a...
  Virtualization: oracle
Operating System: Rocky Linux 9.x (Blue Onyx)
     CPE OS Name: cpe:/o:rocky:rocky:9::baseos
          Kernel: Linux 5.14.0-503.21.1.el9_5.x86_64
    Architecture: x86-64
 Hardware Vendor: innotek GmbH
  Hardware Model: VirtualBox
```

One command answers "what is it, what OS, which kernel, physical or virtual". `Virtualization: oracle` means VirtualBox.

### 7.2 Time: check, set UTC, inspect chrony

```bash
# rocky1
timedatectl
sudo timedatectl set-timezone UTC
chronyc tracking
chronyc sources
```

```text
               Local time: Thu 2026-11-12 11:52:07 UTC
           Universal time: Thu 2026-11-12 11:52:07 UTC
                 RTC time: Thu 2026-11-12 11:52:07
                Time zone: UTC (UTC, +0000)
System clock synchronized: yes
              NTP service: active
          RTC in local TZ: no
Reference ID    : C0A80001 (time.example.net)
Stratum         : 3
Ref time (UTC)  : Thu Nov 12 11:50:44 2026
System time     : 0.000214533 seconds fast of NTP time
Last offset     : +0.000083120 seconds
...
MS Name/IP address         Stratum Poll Reach LastRx Last sample
===============================================================================
^* time.example.net              2   7   377    85   +112us[ +195us] +/-   18ms
^- ...
```

Healthy: synchronised, NTP service active, an offset well under a millisecond, and a selected source (`^*`). The source names come from the `pool` line in `/etc/chrony.conf`. On ubu1 (Ubuntu 24.04), `timedatectl` looks the same and `timedatectl timesync-status` shows systemd-timesyncd's server and offset instead of `chronyc`.

### 7.3 What skew looks like (and how chrony corrects it)

On the snapshot-protected rocky1, stop synchronisation, set the clock wrong, then let chrony fix it:

```bash
# rocky1 (snapshot first)
sudo timedatectl set-ntp false            # stops chronyd
sudo date -s "5 hours ago"
timedatectl | grep -E 'Universal|synchronized|NTP service'
sudo timedatectl set-ntp true             # starts chronyd again
sudo chronyc -a makestep                  # step now instead of waiting
chronyc waitsync 30 0.5; timedatectl | grep -E 'Universal|synchronized'
```

```text
           Universal time: Thu 2026-11-12 06:53:40 UTC
System clock synchronized: no
              NTP service: inactive
200 OK
...
           Universal time: Thu 2026-11-12 11:53:52 UTC
System clock synchronized: yes
```

`makestep` jumps the clock immediately; without it, the `makestep` rule in `chrony.conf` steps large errors only in the first updates after chronyd starts, and otherwise slews slowly. Afterwards, `journalctl` entries written during the wrong period carry wrong times, which is why you note skew in the incident timeline.

### 7.4 Is a reboot or restart needed?

```bash
# rocky1
uname -r; rpm -q kernel-core | sort -V | tail -n 1
sudo dnf needs-restarting -r; echo "exit $?"
sudo dnf needs-restarting -s
# ubu1
ls /var/run/reboot-required* 2>/dev/null || echo "no reboot required"
```

```text
5.14.0-503.21.1.el9_5.x86_64
kernel-core-5.14.0-503.21.1.el9_5.x86_64
No core libraries or services have been updated since boot-up.
Reboot should not be necessary.
exit 0
no reboot required
```

Running kernel equals the newest installed, and both checks are clean. After a kernel update the Rocky check prints "Reboot is required to fully utilize these updates" and exits 1; on Ubuntu `/var/run/reboot-required` appears.

### 7.5 Copy, change, diff

```bash
# rocky1: example: add a comment to chrony.conf safely
sudo cp -p /etc/chrony.conf /etc/chrony.conf.$(date +%F)
echo '# Time sources: public pool (see runbook)' | sudo tee -a /etc/chrony.conf >/dev/null
diff -u /etc/chrony.conf.$(date +%F) /etc/chrony.conf
sudo chronyd -p | head -n 3
```

```text
--- /etc/chrony.conf.2026-11-12
+++ /etc/chrony.conf
@@ ... @@
 ...
+# Time sources: public pool (see runbook)
pool 2.rocky.pool.ntp.org iburst
sourcedir /run/chrony-dhcp
driftfile /var/lib/chrony/drift
```

The diff shows exactly one added line. `chronyd -p` parses the file and prints the effective configuration without starting a daemon: a validator. A real change would be followed by `sudo systemctl restart chronyd` and `chronyc tracking`.

### 7.6 A first inventory in one go

```bash
# rocky1
{ hostnamectl; timedatectl; lscpu | head -n 8; lsblk; df -h -x tmpfs; ip -br a;
  systemctl list-units --failed --no-pager; sudo ss -tulpn; sudo dnf needs-restarting -r; } \
  > ~/inventory-$(hostname)-$(date +%F).txt 2>&1
wc -l ~/inventory-*.txt
```

```text
96 /home/asha/inventory-rocky1-2026-11-12.txt
```

The braces group the commands so one redirection captures them all. Keep this file: it is the "before" picture. The lab asks you to do the same on legacy1, and stretch goal 1 turns it into a script.

## 8. Hands-on lab

The full lab is in [`../labs/LAB25_Inherit_A_Neglected_Server/README.md`](../labs/LAB25_Inherit_A_Neglected_Server/README.md). Summary:

- **Objective:** take over "legacy1", a Rocky Linux 9 VM with its clock five hours behind and chrony disabled, a kernel update installed but not booted, a unit that has been failing unnoticed, an unknown listening service and no documentation. Inventory it, fix the faults in a safe order, reboot it correctly and write a one-page runbook.
- **Environment and cost:** a linked clone of rocky1 (or rocky1 after a snapshot), tier `local-vm`; free; about 90 minutes.
- **You will:** run `setup.sh --i-have-a-snapshot`, read the handover note, run the inventory, list findings with evidence, fix them one at a time, reboot in a "window", and write `~/runbook-legacy1.md`.
- **Validation:** `check.sh` confirms time sync, no failed units, the listener gone, running kernel = newest installed with no reboot pending, the hostname kept, and a runbook with the five required sections.

## 9. Common mistakes and troubleshooting

| Mistake or symptom | Why it hurts | Better |
|---|---|---|
| Fixing things before taking an inventory | You lose the "before" picture and may destroy evidence | Inventory first, saved to a dated file |
| Rebooting first "to see if it helps" | Hides the failed unit's history and, with the clock wrong, scrambles log times further | Fix time and units, then reboot once in a window |
| Setting the time by hand with `date -s` and leaving it | It drifts again; nothing records that it was wrong | Enable chrony/timesyncd; check `chronyc tracking` |
| Server in a local time zone | Logs from different servers do not line up; daylight-saving jumps | `timedatectl set-timezone UTC` |
| `systemctl reset-failed` without fixing the cause | The failure comes back at the next run, now unnoticed | Read the journal, fix, start, then reset |
| Deleting an unknown service immediately | It might be needed; nobody can tell you after it is gone | Identify, ask, disable and observe, document, then remove |
| Renaming the inherited server | Monitoring, backups and other systems break | Keep the name; plan a rename as a change |
| Reboot boots the old kernel again | GRUB default points to it | `grubby --default-kernel` before rebooting (C02-L23) |
| A runbook nobody can follow | Commands untested, steps implicit | Test every command while writing; ask someone else to try it |
| dnf errors right after the clock was fixed | Cached metadata from the "future" | `sudo dnf clean metadata`, then retry |

**Debugging time problems:** `timedatectl` (is sync on?), `chronyc sources -v` (are servers reachable? `^?` means not), `chronyc tracking` (offset), `journalctl -u chronyd`, and whether UDP port 123 outbound is allowed by the firewall (C02-L21; NTP itself in C04).

## 10. Best practices

- **Every server: time synced, UTC, a meaningful hostname consistent with inventory and `/etc/hosts`.**
- **Automatic security updates plus a regular reboot window**, with a check for pending reboots in your monitoring or weekly review.
- **Copy, diff, validate, apply, verify, note** for every manual change; move to configuration management (C14) when you manage more than a few servers.
- **A runbook per server or service**, kept next to the configuration in Git, reviewed after every incident.
- **Inventory on arrival and periodically:** the same commands, saved with dates, make change visible.
- **Handover is a process:** when *you* leave a server, give the next person the runbook, the open known issues and a walk-through.

## 11. Knowledge check

1. **(Multiple choice)** Which skew is most likely to break Kerberos/Active Directory logins first?
   a) 2 seconds b) 7 minutes c) 1 hour d) Only differences of more than a day
2. **(Multiple choice)** On Rocky, `dnf needs-restarting -r` exits with 1. What does that mean?
   a) dnf failed b) Updates are available c) Core packages changed since boot; a reboot is required d) A service needs restarting, but not the system
3. **(Conceptual)** Why should servers run in UTC even when all their users are in one country?
4. **(Practical)** Write the commands to turn time synchronisation on for a Rocky server where chronyd was disabled, step the clock immediately and confirm it is synchronised.
5. **(Scenario)** You inherit a server. `ss -tulpn` shows `python3` listening on `0.0.0.0:8081`. Describe your steps from finding to decision, with commands.
6. **(Scenario)** After you installed updates, `uname -r` shows `5.14.0-503.14.1` but `rpm -q kernel-core` lists `503.21.1` as newest. What do you check before rebooting, and when do you reboot?
7. **(Practical)** List the five sections of a server runbook and give one concrete item for legacy1 under "Known issues".
8. **(Conceptual)** Why does the handover workflow fix time first and reboot last?

Answers with explanations: [`../exercises/L25_answers.md`](../exercises/L25_answers.md)

## 12. Practical assignment

**Hand over ubu1 and rocky1: inventories, runbooks and a P01 starter repository.**

**Context.** Imagine you are moving to another team and a colleague takes over your two lab servers. Prepare the handover, which also becomes the foundation of project P01.

**Requirements.**

1. An `inventory.sh` script (ShellCheck-clean, C02-L24 style) that writes a dated Markdown inventory for the server it runs on, covering every row of section 4.5. Run it on both VMs.
2. A runbook per server (Purpose, Access, Services, Checks, Known issues, Change log) describing the real state of ubu1 and rocky1 after C02: brewbase-orders, the hardening baseline, sysstat, the LVM volumes, the time service.
3. A "maintenance window" paragraph: when updates are applied automatically, when reboots happen, how you check that a reboot is needed and how you verify the server afterwards.
4. A Git repository `p01-linux-admin` (local is fine; Git in depth is C09) containing the inventory script and outputs, both runbooks, your incident notes from C02-LAB05 to LAB25, `onboard.sh`, and a README that maps each P01 element of section 4.8 to the files that evidence it.
5. Ask someone (or yourself a day later, following only the documents) to run every check in one runbook and record what was unclear; fix it.

**Acceptance criteria.**

- `inventory.sh` runs without errors on both VMs and ShellCheck reports nothing.
- Every check in the runbooks is a command with the expected healthy output.
- Known issues have a reason and a review date or condition.
- The repository README maps all eight P01 elements to evidence files, and lists any that are still missing.
- The follow-up test produced at least one improvement, recorded in the change log.

Hints (open only after a real attempt): [`../exercises/L25_hints.md`](../exercises/L25_hints.md) · Reference solution (open last): [`../exercises/L25_solution.md`](../exercises/L25_solution.md)

## 13. Lesson summary

- Clocks drift; **every server synchronises time** (chrony on Rocky, timesyncd or chrony on Ubuntu) and **runs in UTC**. Skew breaks log correlation, then logins and tokens, then TLS and packages.
- `timedatectl`, `chronyc tracking`/`sources` check time; `hostnamectl` shows identity; keep the hostname consistent with `/etc/hosts` and do not rename inherited servers casually.
- Change habits: **copy, diff, validate, apply, verify, note**.
- Updates need **planned reboots**: `/var/run/reboot-required` or `dnf needs-restarting -r`, `needrestart`/`needs-restarting -s` for services, a maintenance window, the GRUB default checked, verification afterwards.
- Taking over a server: **inventory first** (read-only, saved), findings with evidence, fixes in dependency order (time → failed units → listeners → reboot), then a **runbook** with purpose, access, services, checks and known issues.
- Your C02 labs, notes and scripts are the raw material for **project P01**.

## 14. Further learning

Optional. Our lesson is complete without these.

- [Red Hat Enterprise Linux documentation](https://docs.redhat.com/en/documentation/red_hat_enterprise_linux/) (Red Hat): the RHEL 9 guide on configuring time synchronisation with chrony explains `chrony.conf` options such as `makestep` in detail.
- [Ubuntu Server documentation](https://ubuntu.com/server/docs/) (Canonical): the time-synchronisation pages explain timesyncd in 24.04 and the move to chrony in later releases.
- [Linux Upskill Challenge](https://linuxupskillchallenge.org/) (community): operating one server day by day for a month is good practice for the habits in this lesson.
- [KodeKloud Engineer](https://engineer.kodekloud.com/) (KodeKloud): ticket-style tasks on "inherited" systems, similar to the lab's handover scenario.
