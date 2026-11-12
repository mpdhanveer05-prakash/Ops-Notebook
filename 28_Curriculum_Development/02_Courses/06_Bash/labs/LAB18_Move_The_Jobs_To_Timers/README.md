# C06-LAB18 Move the jobs to timers

> Lesson: [C06-L18 systemd timers](../../lessons/L18_Systemd_Timers.md) · Tier: `local-vm` · Cost: free · About 60 minutes · Status: draft

## Objective

Convert the two cron jobs from C06-LAB17 to systemd timers: the health check every five minutes, and the nightly summary at 02:30 with catch-up after downtime, a randomised delay and a memory limit. Add a weekly **user** timer for the `brewops` account that runs without an active login. Success: `list-timers` shows the expected next runs, a simulated power-off over the nightly window triggers a catch-up run, and the old crontab entries are gone.

## Environment and cost

ubu1 (Ubuntu Server 24.04 LTS, systemd 255). Free. Needs `sudo`. About 60 minutes. Works unchanged on rocky1 (systemd 252) once the toolkit is installed; `setup.sh` itself is written for Ubuntu.

## Prerequisites

- C06-L18 read; C02-L11 (service units, `daemon-reload`, `systemctl show`).
- C06-LAB17 completed, or let `setup.sh` recreate its end state: reference scripts in `/opt/brewbase-ops`, a `brewbase-orders` service on port 3000, and `/etc/cron.d/brewbase-ops` with the two jobs.

## Tools and versions

| Tool | Version written against | Notes |
|---|---|---|
| systemd | 255 (Ubuntu 24.04) | `systemctl`, `systemd-analyze`, `loginctl`, `journalctl` |
| check-orders, bb-logs, bb-nightly-summary | reference copies 1.2.0 / 1.3.0 | in `/opt/brewbase-ops/bin` |
| brewops | ordinary account created by `setup.sh` | member of group `brewbase` so it can read the logs |

## What you will build (sketch)

```text
/etc/systemd/system/
  bb-health.service    Type=oneshot, User=brewbase, ExecStart=/opt/brewbase-ops/bin/check-orders, SyslogIdentifier=bb-health
  bb-health.timer      OnBootSec=1min, OnUnitActiveSec=5min                      (enabled)
  bb-nightly.service   Type=oneshot, User=brewbase, ExecStart=.../bb-nightly-summary, MemoryMax=128M, Nice=10
  bb-nightly.timer     OnCalendar=*-*-* 02:30:00, Persistent=true, RandomizedDelaySec=15min   (enabled)
/home/brewops/.config/systemd/user/
  bb-weekly.service    bb-logs --level ERROR --format csv  -> ~/reports/weekly-errors.csv
  bb-weekly.timer      OnCalendar=Mon *-*-* 07:00:00, Persistent=true             (enabled, user manager)
/var/lib/systemd/linger/brewops                                                   (loginctl enable-linger)
/etc/cron.d/brewbase-ops                                                          (deleted)
```

## Steps

### Step 1: set up and look at the starting point

```bash
cd ~/c06-labs/LAB18_Move_The_Jobs_To_Timers
sudo bash setup.sh
cat /etc/cron.d/brewbase-ops
systemctl list-timers --all | head -n 12
```

The second command shows the two cron jobs you are replacing; the third shows the timers Ubuntu already uses (`apt-daily`, `logrotate`, `fstrim` ...).

### Step 2: translate and verify the schedules first

```bash
systemd-analyze calendar --iterations=2 '*-*-* 02:30:00' 'Mon *-*-* 07:00:00'
systemd-analyze timespan 5min 15min
```

**Why:** you check what systemd will understand before any unit depends on it.

### Step 3: the health check pair

Write `/etc/systemd/system/bb-health.service` (`Type=oneshot`, `User=brewbase`, absolute `ExecStart=`, `SyslogIdentifier=bb-health`, a short `TimeoutStartSec=`, **no `[Install]`**) and `/etc/systemd/system/bb-health.timer` with `OnBootSec=1min`, `OnUnitActiveSec=5min` and `[Install] WantedBy=timers.target`.

### Step 4: the nightly pair

Write `bb-nightly.service` (as above, plus `MemoryMax=128M`, `Nice=10`, `TimeoutStartSec=20min`, and sandboxing such as `ProtectSystem=strict`) and `bb-nightly.timer` with `OnCalendar=*-*-* 02:30:00`, `Persistent=true`, `RandomizedDelaySec=15min`. Then:

```bash
sudo systemd-analyze verify /etc/systemd/system/bb-{health,nightly}.{service,timer}
sudo systemctl daemon-reload
sudo systemctl enable --now bb-health.timer bb-nightly.timer
systemctl list-timers 'bb-*'
```

```text
NEXT                        LEFT       LAST PASSED UNIT             ACTIVATES
Thu 2026-11-12 16:31:02 UTC 4min 59s   Thu 2026-11-12 16:26:02 UTC 1s ago  bb-health.timer  bb-health.service
Fri 2026-11-13 02:39:44 UTC 10h left   -    -      bb-nightly.timer bb-nightly.service
```

`bb-health` ran immediately (its `OnBootSec=` was long past) and is due again in five minutes. `bb-nightly` is due tomorrow at 02:30 plus a random delay.

### Step 5: run the nightly job once by hand and read the evidence

```bash
sudo systemctl start bb-nightly.service
systemctl status bb-nightly.service --no-pager | head -n 6
journalctl -u bb-nightly.service -n 6 --no-pager
journalctl -u bb-health.service -n 3 --no-pager
```

Look for `status=0/SUCCESS`, the summary lines tagged `bb-nightly`, and `OK: brewbase-orders active ...` tagged `bb-health`.

### Step 6: remove the cron jobs

```bash
sudo rm /etc/cron.d/brewbase-ops
```

**Why:** the same job in cron and a timer runs twice. Do it in the same change as enabling the timers.

### Step 7: simulate a power-off over the nightly window

```bash
sudo systemctl stop bb-nightly.timer
sudo touch -d '2 days ago' /var/lib/systemd/timers/stamp-bb-nightly.timer
sudo systemctl start bb-nightly.timer
systemctl list-timers bb-nightly.timer
```

NEXT is now within the next 15 minutes instead of tomorrow: the timer saw that 02:30 passed since its last (back-dated) run and scheduled one catch-up. Wait for it (`journalctl -u bb-nightly -f`, Ctrl+C when `Finished` appears). If you have time, do it for real: shut ubu1 down, boot it after the next 02:30 (or change the schedule to a time a few minutes ahead, power off over it, and boot), and look at `journalctl -u bb-nightly -b`.

### Step 8: the weekly user timer for brewops

```bash
sudo loginctl enable-linger brewops
uid=$(id -u brewops)
sudo -u brewops mkdir -p /home/brewops/.config/systemd/user /home/brewops/reports
```

As `brewops`, write `~/.config/systemd/user/bb-weekly.service` (`Type=oneshot`, `ExecStart=/opt/brewbase-ops/bin/bb-logs --level ERROR --format csv`, `StandardOutput=truncate:%h/reports/weekly-errors.csv`) and `bb-weekly.timer` (`OnCalendar=Mon *-*-* 07:00:00`, `Persistent=true`, `WantedBy=timers.target`). For example `sudo -u brewops nano /home/brewops/.config/systemd/user/bb-weekly.timer`. Then:

```bash
sudo -u brewops XDG_RUNTIME_DIR=/run/user/$uid systemctl --user daemon-reload
sudo -u brewops XDG_RUNTIME_DIR=/run/user/$uid systemctl --user enable --now bb-weekly.timer
sudo -u brewops XDG_RUNTIME_DIR=/run/user/$uid systemctl --user start bb-weekly.service
sudo -u brewops XDG_RUNTIME_DIR=/run/user/$uid systemctl --user list-timers
sudo cat /home/brewops/reports/weekly-errors.csv
```

Nobody is logged in as brewops; the user manager runs because of linger.

## Validation

```bash
sudo bash check.sh
```

It checks both pairs (timer enabled and active, service `static`, `oneshot`, `User=brewbase`), the schedules as systemd computed them (`TimersMonotonic`, `TimersCalendar`), `Persistent`, `RandomizedDelayUSec` and `MemoryMax`, the next nightly run, a `bb-health` run in the journal, the stamp file and a catch-up run (finished in the last two hours or pending within the random delay), linger and the brewops user timer, and that no cron entry still runs the jobs. Every line must be `PASS`.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `bb-nightly.service is 'enabled'` | You enabled the service or gave it `[Install]` | `sudo systemctl disable bb-nightly.service`; remove `[Install]`; `daemon-reload` |
| Timer missing from `list-timers` | Enabled but not started, or not enabled | `sudo systemctl enable --now NAME.timer` |
| `Failed to connect to bus: No medium found` with `--user` | `XDG_RUNTIME_DIR` not set, or no linger yet | Set it as shown; `loginctl enable-linger brewops` first |
| `bb-weekly.service` fails with `Permission denied` | brewops cannot read `/var/log/brewbase` | `id brewops` must show group brewbase; restart the user manager after `usermod` (`sudo systemctl restart user@$uid`) |
| `bb-nightly` fails `Read-only file system` | Sandboxing and a script that writes | The reference script only reads; if yours writes, add `ReadWritePaths=` or `StateDirectory=` |
| NEXT still tomorrow after step 7 | `Persistent=true` missing, or no `daemon-reload` after adding it | Fix, reload, repeat step 7 |
| Stamp file missing | Timer never fired and step 7 not done | `touch -d` in step 7 creates it |

## Cleanup

```bash
sudo bash cleanup.sh
sudo bash check.sh --cleaned
```

This removes the units, the user timer, linger, and what `setup.sh` created (the brewops account included if `setup.sh` created it).

## Stretch goals

- Change `bb-health.timer` to `OnUnitInactiveSec=5min` and explain the difference in `list-timers` after a slow run (make `check-orders` slow with `ORDERS_TIMEOUT=10` and a stopped stub).
- Add `OnFailure=` to `bb-health.service` pointing to a `bb-alert@%n.service` template that logs `ALERT` with `logger -p user.crit`.
- Run `systemd-analyze security bb-nightly.service` and raise its score with two more sandboxing options.
