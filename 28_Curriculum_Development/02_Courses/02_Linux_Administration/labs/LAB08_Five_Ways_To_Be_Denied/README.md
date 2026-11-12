# C02-LAB08 Five ways to be denied

> Lesson: [C02-L08 Diagnosing "Permission denied"](../../lessons/L08_Diagnosing_Permission_Denied.md) · Tier: `local-vm` · Cost: free · About 75 minutes · Status: draft · **Troubleshooting lab (broken start)**

## Objective

A setup script builds five small Brewbase access scenarios and breaks each one in a different way. You receive only the five complaints the users posted. Using the routine from lesson section 4.2, find the exact component that refuses each access, fix it with the narrowest change, verify as the affected identity, and write five incident notes. Do not restore a snapshot to "fix" anything: restoring is not diagnosing.

## Environment and cost

- **ubu1** (Ubuntu Server 24.04 LTS): faults 1, 2, 3 and 5.
- **rocky1** (Rocky Linux 9, SELinux enforcing): all five faults, including the SELinux one (4). If you have time for only one VM, use rocky1.
- Free. Needs `sudo`. About 75 minutes for both VMs. Take a snapshot first (`before-lab08`) so you can repeat the lab later; do not use it during the lab.

## Prerequisites

- C02-L08 read, especially sections 4.2 (the routine), 4.3 (identity), 4.6 (attributes) and 4.8 (SELinux).
- The course `labs` folder on both VMs (for example `~/c02-labs`), as in C02-LAB07.

## Tools and versions

| Tool | Version written against | Notes |
|---|---|---|
| Ubuntu Server / Rocky Linux | 24.04 LTS / 9 | systemd 255 / 252 |
| util-linux | from the distribution | `namei`, `runuser`, `findmnt` |
| e2fsprogs | from the distribution | `lsattr`, `chattr` (work on ext4 and XFS) |
| SELinux tools (rocky1) | from Rocky 9 | `getenforce`, `ls -Z`, `restorecon`, `ausearch` (package `audit`, installed by default) |
| nginx (rocky1) | Rocky 9 AppStream | Installed by `setup.sh` on rocky1 only |

## What you will work on (sketch)

```text
Complaint 1  asha     ──► /srv/brewbase-menu/today/menu.csv          (path traversal)
Complaint 2  ravi     ──► c02-lab08-ravi-report.service ─► /srv/brewbase-sales/daily.csv   (identity)
Complaint 3  alert    ──► brewbase-reporter.service (User=brewbase) ─► /var/log/brewbase-reporter/  (ownership)
Complaint 4  web      ──► nginx ─► /usr/share/nginx/html/brewbase/   (rocky1: SELinux)
Complaint 5  deploy   ──► /usr/local/sbin/c02-lab08-deploy ─► /etc/brewbase-lab08/orders.env   (attributes)
```

The policy you must keep: the menu is readable by every user on the server; the sales report is readable only by root and the `reports` group; `brewbase-reporter` runs as `brewbase`; SELinux stays enforcing; nothing may become world-writable.

## Steps

### Step 1: set up and break (each VM)

```bash
cd ~/c02-labs/LAB08_Five_Ways_To_Be_Denied
sudo bash setup.sh
```

```text
== accounts
== fault 1: the menu (a parent directory without x)
== fault 2: Ravi's report job (group membership not active in a running process)
== fault 3: brewbase-reporter (service log directory owned by root)
== fault 5: orders.env (immutable attribute)
== fault 4 skipped: SELinux is not enforcing here (it applies to rocky1)

=== Five messages in the ops channel ====================================
1. asha:  "cat /srv/brewbase-menu/today/menu.csv says Permission denied, ...
...
```

On rocky1 the fault 4 line reads `== fault 4: the Brewbase web page on rocky1 (wrong SELinux label)` and setup installs nginx first. Setup creates `asha`, `ravi`, `brewbase` and the group `reports` only if they do not exist.

**Why:** you start from symptoms, as on call. The comments in `setup.sh` reveal the faults; read it only after you have finished.

### Step 2: confirm the check fails

```bash
sudo bash check.sh
```

You should see several `FAIL` lines and `... check(s) failed.` That proves the faults exist.

### Step 3: open your notes

Create `~/notes/lab08.md` with five headings, one per complaint, and under each: Symptom, Evidence, Cause, Fix, Verification, Prevention. Record evidence **before** changing anything.

### Step 4: work each complaint with the routine

For each complaint, go through the seven questions in order (lesson 4.2). The commands below are the ones you will need somewhere; deciding which applies is the exercise.

```bash
id NAME ; getent group GROUP
systemctl show UNIT -p User -p Group -p MainPID ; grep Groups /proc/PID/status
sudo runuser -u NAME -- namei -l /full/path
stat -c '%A %U:%G %n' PATH ; getfacl -p PATH
findmnt -T PATH ; sudo lsattr PATH
sudo journalctl -u UNIT -n 20 --no-pager ; systemctl status UNIT --no-pager
getenforce ; ls -Z PATH ; sudo ausearch -m AVC -ts recent      # rocky1
sudo tail -n 5 /var/log/nginx/error.log                          # rocky1
```

**Test as the identity** after every fix:

```bash
sudo runuser -u asha -- head -n 1 /srv/brewbase-menu/today/menu.csv
sudo journalctl -u c02-lab08-ravi-report -n 2 --no-pager      # the job logs OK or DENIED every 10 s
sudo tail -n 2 /var/log/brewbase-reporter/reporter.log
sudo c02-lab08-deploy
curl -s -o /dev/null -w '%{http_code}\n' http://127.0.0.1/brewbase/   # rocky1
```

Notes on two scenarios:

- **Complaint 2.** The unit `c02-lab08-ravi-report.service` runs as `ravi` and stands in for a job Ravi left running in his login session (a `tmux` window, say). In real life the fix is "log out completely, log in, start the job again". In this lab, restarting the unit is the equivalent. Prove the cause before you restart: compare `getent group reports` with the `Groups:` line of the job's process.
- **Complaint 5.** Before removing an immutable attribute in real life, find out who set it and why (ask, check the change log). Write that question into your note.

### Step 5: verify everything

```bash
sudo bash check.sh
```

```text
PASS 1 asha can read /srv/brewbase-menu/today/menu.csv
PASS 2 ravi's running report job (PID 2398) has group reports
PASS 2 daily.csv is still private to its owner and group (mode 640)
PASS 3 brewbase-reporter still runs as brewbase
PASS 3 brewbase-reporter is active
PASS 3 /var/log/brewbase-reporter/reporter.log is owned by brewbase and was written in the last 30 s
SKIP 4 (SELinux fault applies only on rocky1)
PASS 5 /etc/brewbase-lab08/orders.env is no longer immutable
PASS 5 /etc/brewbase-lab08/orders.env has ORDERS_PORT=3000 (deploy ran)
PASS no lab path is world-writable
All checks passed. Write your five incident notes.
```

On rocky1, the three `4` lines are `PASS` instead of `SKIP`: SELinux still enforcing, the page returns 200, and `index.html` has type `httpd_sys_content_t`.

### Step 6: finish the incident notes

Each note must quote the one line of evidence that proves the cause (the `namei` line, the `Groups:` line, the `ls -ld` line plus the journal error, the AVC, the `lsattr` line).

## Validation

`sudo bash check.sh` tests each access the way the user experiences it (as `asha`, through Ravi's running process, through the service, through nginx, through the deploy script) and fails any fix that widens access: a world-readable sales report, the service switched to root, SELinux switched off, or any world-writable path. `solution.sh` is the reference fix; it prints the evidence it uses before each change.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `check.sh` says "the lab is not set up" | `setup.sh` not run on this VM | Run it |
| Complaint 2 still fails after `newgrp reports` in your shell | `newgrp` changed **your** shell, not Ravi's running job | Restart the job (the lab's equivalent of Ravi logging in again) |
| Complaint 3: `start-limit-hit` or the unit refuses to start | It failed many times while broken | `sudo systemctl reset-failed brewbase-reporter` after fixing, then restart |
| Complaint 3 passes only with `User=root` | That hides the cause | Restore `User=brewbase`; fix the directory owner |
| Complaint 4 still 403 after `restorecon` | A label rule missing for a non-standard path, or a directory mode problem too | `ls -Z` again; `namei -l`; read the newest AVC |
| `chattr: Operation not permitted while setting flags` | Not root | Use `sudo` |
| You changed `/srv/brewbase-menu` to `755` and the check passes | Fine if listing is acceptable; `o+x` (`701`) is the narrower fix | Explain your choice in the note |

## Cleanup

```bash
sudo bash cleanup.sh
sudo bash check.sh --cleaned
```

Cleanup stops and removes both units, the lab files and directories, nginx on rocky1 if setup installed it, and the accounts and group that setup created.

## Stretch goals

1. Make complaint 3 impossible to recur: change `brewbase-reporter.service` to use `LogsDirectory=brewbase-reporter` (C02-L11) and prove systemd creates the directory with the right owner after you delete it.
2. On rocky1, move the web root to `/srv/brewbase-web`, point nginx at it, and make it work with `semanage fcontext` and `restorecon` while SELinux stays enforcing.
3. On ubu1, find which AppArmor profiles are in enforce mode (`sudo aa-status`) and read one profile in `/etc/apparmor.d/`. Which paths may it write?
4. Write a one-command audit that would have spotted complaint 5 in advance: `sudo lsattr -R /etc 2>/dev/null | grep -- '----i'`.
