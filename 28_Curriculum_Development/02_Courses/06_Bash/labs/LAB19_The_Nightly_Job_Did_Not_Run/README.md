# C06-LAB19 The nightly job did not run

> Lesson: [C06-L19 Troubleshooting jobs that did not run](../../lessons/L19_Troubleshooting_Jobs_That_Did_Not_Run.md) · Tier: `local-vm` · Cost: free · About 60 minutes · Status: draft · **Broken start**

## Objective

`setup.sh` installs five scheduled report jobs for the `bbreport` account, each with a planted fault. Starting from the finance lead's message "none of last night's reports exist", diagnose each job from evidence (outcome A, B or C), fix it **at its cause**, and write incident notes that cite the evidence. Success: the next scheduled window produces all five reports and your notes cite the evidence for each.

## Environment and cost

ubu1 (Ubuntu Server 24.04, cron 3.0pl1, systemd 255). Free. Needs `sudo`. About 60 minutes.

**The test clock.** Real nightly jobs would make you wait a day per attempt. In this lab every "nightly" job is scheduled **every minute**, so the next window is never more than a minute away. Everything else (users, files, units, faults) is as it would be in production.

## Prerequisites

C06-L17, C06-L18 and C06-L19 sections 4.1-4.5.

## Tools and versions

| Tool | Version | Use |
|---|---|---|
| cron | 3.0pl1 | jobs 1-3, `/etc/cron.d/bb-lab19` |
| systemd | 255 | job 4 (`bb-menu.timer`), job 5 (bbreport's user timer `bb-stats.timer`) |
| journalctl, loginctl, systemd-analyze | systemd 255 | evidence |

## What you will build (sketch)

```text
expected in /var/lib/bb-reports/ after each window, owned by bbreport:
  orders.txt  sales-YYYY-MM-DD.txt  stock.txt   <- cron (/etc/cron.d/bb-lab19)
  menu.txt                                       <- bb-menu.timer -> bb-menu.service
  stats.txt                                      <- ~bbreport/.config/systemd/user/bb-stats.timer
plus incident-notes.md in this lab folder: one "## " section per job with Outcome, Evidence, Cause, Fix
```

## Steps

### Step 1: set up the broken state

```bash
cd ~/c06-labs/LAB19_The_Nightly_Job_Did_Not_Run
sudo bash setup.sh
sleep 70; ls -l /var/lib/bb-reports/
```

The directory stays empty. Do not read `setup.sh` or `solution.sh` until you are done; they name the faults.

### Step 2: inventory the jobs

```bash
cat /etc/cron.d/bb-lab19
systemctl list-timers --all 'bb-*'
sudo ls -R /home/bbreport/.config/systemd/user/
```

Write the five jobs at the top of `incident-notes.md`, each with its expected output.

### Step 3: did each job start? (link 1-4)

```bash
journalctl -u cron --since "5 min ago" --no-pager | grep -E 'CMD|MTA|bb-lab19'
systemctl is-enabled bb-menu.service bb-menu.timer
systemctl status bb-menu.timer --no-pager
loginctl show-user bbreport -p Linger; ls /var/lib/systemd/linger/
```

Sort the jobs into outcome A (no start) and B/C (started).

### Step 4: how did the started ones end?

Their output is discarded. Make it visible **without** changing their logic: add `2>&1 | logger -t bb-orders` (and similar) to the lines, wait a minute, read `journalctl -t bb-orders`. Or reproduce one run in cron's environment:

```bash
cd /home/bbreport && sudo -u bbreport env -i HOME=/home/bbreport PATH=/usr/bin:/bin /bin/sh -c '/opt/bb-lab19/bin/orders-report'
```

Read each `CMD` line carefully: is the whole command there?

### Step 5: fix each cause

Fix in the job definitions and scripts, not by running the scripts by hand (`check.sh` rejects reports not owned by `bbreport` and removes old ones before it waits). Keep all five jobs; do not delete the cron file.

### Step 6: prove it with the next window

```bash
sleep 70; ls -l /var/lib/bb-reports/
systemctl list-timers --all 'bb-*'
```

### Step 7: finish the notes

For each job: `## N. <report> missing`, then `Outcome:`, `Evidence:` (the exact log line or command output), `Cause:`, `Fix:`.

## Validation

```bash
sudo bash check.sh
```

It moves existing reports aside, waits up to 130 seconds for the next window, and requires all five reports to be fresh and owned by `bbreport`; it checks that no unescaped `%` remains, that `bb-menu.service` is not enabled while its timer is enabled and active, that `bbreport` lingers, that `stock-report` works from any directory, and that `incident-notes.md` has five `## ` sections with evidence. Right after `setup.sh` it fails, as a broken-start lab should.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| No `CMD` lines at all | cron not running | `sudo systemctl enable --now cron` |
| Fixed a job, still no report after a minute | `daemon-reload` missing (timers), or you fixed a copy, not the installed file | Edit `/etc/...` and `/opt/bb-lab19/...`; reload |
| `systemctl --user` as bbreport: `Failed to connect to bus` | User manager not running, or `XDG_RUNTIME_DIR` missing | That is part of a fault; see C06-L18 section 4.8 |
| Report owned by root | You ran the script with sudo | Delete it and let the scheduler write it |

## Cleanup

```bash
sudo bash cleanup.sh
sudo bash check.sh --cleaned
```

Your `incident-notes.md` stays.

## Stretch goals

- Install the three cron jobs on rocky1 (`crond`, cronie): which faults behave the same, and where are the `CROND` lines?
- Wrap the cron jobs in the `run-job` wrapper from C06-L19 section 4.6 so a future failure logs at `err`.
- Add a `bb-staleness` timer that complains when `stats.txt` is older than 3 minutes.
