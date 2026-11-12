# C02-LAB21 Harden ubu1 and rocky1 to a baseline

> Lesson: [C02-L21 Linux security and hardening basics](../../lessons/L21_Linux_Security_And_Hardening_Basics.md) · Tier: `local-vm` · Cost: free · About 90 minutes · Status: draft (scripts not yet run on the course VMs)

## Objective

Apply a 15-item security baseline to both lab servers: firewall allowing only SSH and the Brewbase port from the host-only network, fail2ban, automatic security updates, the unused service removed, MAC enforcing, sudo logging and a password policy. Run Lynis before and after, verify every item with `check.sh`, and explain the three highest-impact changes.

## Environment and cost

ubu1 (Ubuntu Server 24.04 LTS) and rocky1 (Rocky Linux 9), each with key-only SSH from C02-LAB19 and the host-only network from C02-L18. Free. Internet access through NAT is needed to install packages.

**Take a snapshot of both VMs** (`before-lab21`). Open the **console** of each VM once before you start, and keep a **second SSH session** open whenever you change the firewall or SSH.

If your host-only network is not 192.168.56.0/24, set `export LAB21_NET=<your network>` before running any lab script, and use your network in every command below.

## Prerequisites

- C02-L21 read, especially sections 4.4 (firewalls) and 7.
- You reach both VMs by their **host-only addresses** (not through a NAT port-forwarding rule; the firewall will only admit the host-only network).
- brewbase-orders from C02-LAB11 runs on port 3000 on at least one VM (the rule is applied on both either way).

## Tools and versions

| Tool | Ubuntu 24.04 (ubu1) | Rocky Linux 9 (rocky1) |
|---|---|---|
| Firewall | ufw 0.36.2 | firewalld (preinstalled, running) |
| Automatic updates | unattended-upgrades (preinstalled) | dnf-automatic (install) |
| Restart check | needrestart (preinstalled) | `dnf needs-restarting` (dnf-plugins-core) |
| Brute-force protection | fail2ban 1.0.2 (with the Python 3.12 fix) + python3-systemd | fail2ban from EPEL |
| MAC | AppArmor | SELinux |
| Password policy | libpam-pwquality (install) | libpwquality (preinstalled) |
| Audit | Lynis 3.x from the Ubuntu archive | Lynis 3.x from EPEL |

## What you will build (sketch)

```text
              host-only 192.168.56.0/24                 everything else (NAT side)
                       │ 22, 3000 allowed                     │ nothing new allowed
   ┌───────────────────▼──────────────────────────────────────▼─────────────┐
   │ ufw (ubu1) / firewalld zone internal by source; public closed (rocky1) │
   │ listeners: sshd :22, brewbase-orders :3000   (lab21-legacy-ftp removed)│
   │ sshd: keys only, no root   fail2ban [sshd]   AppArmor / SELinux enforce │
   │ sudo -> /var/log/sudo.log  pam_pwquality minlen 12                      │
   │ unattended-upgrades / dnf-automatic  needrestart / needs-restarting     │
   └─────────────────────────────────────────────────────────────────────────┘
   ~/lab21/lynis-before.dat  ->  ~/lab21/lynis-after.dat  +  ~/lab21/notes.md
```

## The baseline

| # | Item | Ubuntu (ubu1) | Rocky (rocky1) |
|---|---|---|---|
| 1 | Fully patched now | `apt update && apt upgrade` | `dnf upgrade --security` (or `dnf upgrade`) |
| 2 | Automatic security updates | `20auto-upgrades` with both values `"1"` | `dnf-automatic.timer`, `upgrade_type = security`, `apply_updates = yes` |
| 3 | Restart checker | `needrestart` | `dnf needs-restarting` |
| 4 | Unused service removed | `lab21-legacy-ftp` disabled and its unit file removed | same |
| 5 | Default deny incoming | `ufw default deny incoming` | host-only network in zone `internal`; `ssh`, `cockpit` removed from `public` |
| 6 | SSH only from the host-only network | `ufw allow from NET to any port 22 proto tcp` | zone `internal` allows only service `ssh` |
| 7 | Port 3000 only from the host-only network | `ufw allow from NET to any port 3000 proto tcp` | `--zone=internal --add-port=3000/tcp` |
| 8 | Firewall active and persistent | `ufw enable` | firewalld running and enabled |
| 9 | SSH: no root, no passwords | drop-in `/etc/ssh/sshd_config.d/10-baseline.conf`; `sshd -T` shows `no` for `permitrootlogin`, `passwordauthentication`, `kbdinteractiveauthentication` | same |
| 10 | fail2ban sshd jail | `/etc/fail2ban/jail.d/50-baseline-sshd.local` | same |
| 11 | MAC enforcing | AppArmor enabled | `getenforce` = `Enforcing` and `SELINUX=enforcing` |
| 12 | sudo log | `/etc/sudoers.d/50-baseline-logging`: `Defaults logfile="/var/log/sudo.log"` | same |
| 13 | Password policy | `libpam-pwquality`; `minlen = 12` in `/etc/security/pwquality.conf.d/50-baseline.conf` | same drop-in |
| 14 | Listeners reviewed | only 22 and 3000 outside loopback | same |
| 15 | Lynis before and after | `~/lab21/lynis-before.dat`, `~/lab21/lynis-after.dat`, `~/lab21/notes.md` | same |

The check script uses exactly these file names, so use them.

## Steps

Do every step on **ubu1 first**, then repeat on **rocky1** with the Rocky column. Commands are in C02-L21 section 7.

### Step 1: setup and "before" audit

```bash
# ubu1, then rocky1
cd ~/c02-labs/LAB21_Harden_Ubu1_And_Rocky1_To_A_Baseline
bash setup.sh
```

```text
== 1/3 Lynis
== 2/3 a forgotten legacy service (lab21-legacy-ftp on port 2121)
LISTEN 0      5            0.0.0.0:2121      0.0.0.0:*    users:(("python3",pid=1388,fd=3))
== 3/3 the 'before' audit (takes a minute or two)
Lynis before: hardening index 61
```

Why: you record the starting point before changing anything, so the improvement is measured, not assumed. On rocky1 the script enables EPEL to install Lynis.

### Step 2: patch and automatic updates (items 1-3)

Apply updates, enable automatic security updates and confirm the restart checker (lesson 7.6). If the kernel was updated, plan a reboot before you finish (C02-L25 explains how to decide).

### Step 3: remove the unused service (items 4, 14)

Run `sudo ss -tulpn`, find the unit behind port 2121 with `systemctl status <PID>`, disable it, remove its unit file and run `sudo systemctl daemon-reload`. Note any other listener you cannot explain, and decide about it.

### Step 4: firewall (items 5-8)

ubu1: lesson 7.2, in the safe order. rocky1: lesson 7.3. After each, test from the **other VM**: SSH and port 3000 work, port 2121 does not.

### Step 5: SSH and fail2ban (items 9-10)

Create `/etc/ssh/sshd_config.d/10-baseline.conf` with `PermitRootLogin no`, `PasswordAuthentication no` and `KbdInteractiveAuthentication no`; `sudo sshd -t`; reload (`ssh` on Ubuntu, `sshd` on Rocky); test a new login. Then fail2ban (lesson 7.4).

### Step 6: MAC, sudo logging and passwords (items 11-13)

Lesson 7.5 and section 4.8. Use `visudo -c` after writing the sudoers drop-in.

### Step 7: "after" audit and notes (item 15)

```bash
# ubu1, then rocky1
sudo lynis audit system --quick --no-colors > ~/lab21/lynis-after.txt
sudo cat /var/log/lynis-report.dat > ~/lab21/lynis-after.dat
grep hardening_index ~/lab21/lynis-before.dat ~/lab21/lynis-after.dat
```

Write `~/lab21/notes.md`: the three Lynis changes with the highest impact, each with the test, your change and the threat it reduces.

## Validation

```bash
bash check.sh
```

```text
PASS 1 patched: no pending security updates
PASS 2 automatic security updates: unattended-upgrades enabled
PASS 3 restart checker: needrestart installed
PASS 4 unused service: lab21-legacy-ftp removed
PASS 5 firewall: incoming default is deny
PASS 6 firewall: SSH allowed from 192.168.56.0/24
PASS 7 firewall: port 3000 allowed from 192.168.56.0/24
PASS 8 firewall active: ufw is active
PASS 9 sshd: root login and password methods off (sshd -T)
PASS 10 fail2ban: active with an sshd jail
PASS 11 MAC: AppArmor enabled
PASS 12 sudo: logged to /var/log/sudo.log, sudoers valid
PASS 13 passwords: pam_pwquality with minlen 12
PASS 14 listeners: only SSH and 3000 outside loopback
PASS 15 Lynis: hardening index 61 -> 70
Baseline verified. Explain the three highest-impact Lynis changes in /home/asha/lab21/notes.md.
```

On rocky1 the firewall and MAC lines name firewalld and SELinux. `bash solution.sh` is the reference solution (it applies everything in one go; read it, do not just run it). In automated runs (CI) ufw is never enabled and the patch and listener items are reported as `SKIP`.

## Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| SSH hangs after `ufw enable` | You connect through NAT forwarding, or the allow rule is missing | Console: `sudo ufw status numbered`; add the right rule or `sudo ufw disable`, then redo step 4 |
| Item 6 fails on rocky1 with services `ssh dhcpv6-client` | A default service of zone `internal` was not removed | `--permanent --zone=internal --remove-service=dhcpv6-client`, reload |
| Item 10 fails: fail2ban not active | Old fail2ban build on Ubuntu, or a typo in the jail file | `sudo apt install --only-upgrade fail2ban`; `sudo fail2ban-client -t` |
| Item 12 fails: sudo log empty | Drop-in has wrong quotes or name contains a dot (`sudoers.d` ignores files with a `.` in the name) | Use the exact file name from the table; `sudo visudo -cf FILE` |
| Item 14 lists an extra port | A real service you did not plan for (for example `cockpit.socket` on 9090) | Decide: disable it, or document it as an exception and explain why |
| Item 15 says "missing" | `lynis-after.dat` not saved | Run step 7 again |

## Cleanup

`bash cleanup.sh` removes only the lab's artefacts (the legacy stand-in and `~/lab21`); then `bash check.sh --cleaned`. **The baseline stays**: later labs, C02-SV1 and project P01 assume hardened servers. Keep your notes before cleaning up.

## Stretch goals

1. Use `sudo ufw limit from 192.168.56.0/24 to any port 22 proto tcp` and explain how it differs from fail2ban.
2. Write a firewalld rich rule that allows port 3000 only from ubu1's address, then prove that the host (192.168.56.1) can no longer reach it.
3. Run `sudo lynis audit system` on both VMs once a month for the rest of the course and keep the index history in your P01 repository.
