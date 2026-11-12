# C06-LAB17 Schedule the health check

> Lesson: [C06-L17 Scheduling with cron](../../lessons/L17_Scheduling_With_Cron.md) · Tier: `local-vm` · Cost: free · About 45 minutes · Status: draft

## Objective

Schedule `check-orders` every five minutes and a nightly log summary built on `bb-logs` with cron, running as the `brewbase` account and logging to the journal with the tags `bb-health` and `bb-nightly`. Prove both ran using `journalctl`. Success: `check.sh` finds the entries, their schedules and at least three tagged journal records.

## Environment and cost

ubu1 (Ubuntu Server 24.04 LTS, cron 3.0pl1, systemd 255). Free. Needs `sudo`. About 45 minutes, including one real five-minute wait. On rocky1 the same file works with `crond` instead of `cron` (cronie); `setup.sh` is written for Ubuntu (it uses `apt-get` only if a package is missing).

## Prerequisites

- C06-L17 read, especially 4.4 to 4.7.
- C06-LAB03 (`check-orders`) and C06-LAB05 (`bb-logs`). The lab installs **reference copies** in `/opt/brewbase-ops`, so it works even if yours differ; you may replace them with your own afterwards.
- C02-LAB11's `brewbase-orders.service` is used if it exists. If not, `setup.sh` starts a small stand-in (`/opt/brewbase-ops/stub/orders_stub.py`) as a transient unit with the same name.

## Tools and versions

| Tool | Version written against | Notes |
|---|---|---|
| Ubuntu Server | 24.04 LTS | |
| cron | 3.0pl1 (Debian) | `cron.service`; `crond`/cronie 1.5 on Rocky 9 |
| logger | util-linux 2.39 | Writes to the journal with `-t TAG` |
| journalctl | systemd 255 | `-t TAG`, `-u cron` |
| check-orders | 1.2.0 (reference copy) | Exit 0 healthy, 1 degraded, 2 down |
| bb-logs, bb-nightly-summary | 1.3.0 (reference copy) | `bb-nightly-summary` counts yesterday's lines per service and level using `bb-logs --format csv` |

## What you will build (sketch)

```text
/etc/cron.d/brewbase-ops   root:root 644
  SHELL, PATH, MAILTO=""
  */5 * * * *  brewbase  check-orders        -> logger -t bb-health   -> journal
  30  2 * * *  brewbase  bb-nightly-summary  -> logger -t bb-nightly  -> journal

cron (every minute) --matches--> /bin/bash -c "..." as brewbase --stdout/stderr--> logger --> journald
```

## Steps

### Step 1: set up

```bash
cd ~/c06-labs/LAB17_Schedule_The_Health_Check
sudo bash setup.sh
```

```text
setup: ready.
  cron service:   cron (active)
  toolkit:        /opt/brewbase-ops/bin: bb-logs bb-nightly-summary check-orders
  sample log:     /var/log/brewbase/lab17-sample.log (dates 2026-11-11 and 2026-11-12)
  orders health:  OK: brewbase-orders active, http://127.0.0.1:3000/healthz healthy
```

Your dates are yesterday and today.

### Step 2: run the jobs by hand, then the way cron will

```bash
sudo -u brewbase /opt/brewbase-ops/bin/check-orders; echo "exit=$?"
sudo -u brewbase /opt/brewbase-ops/bin/bb-nightly-summary
cd / && sudo -u brewbase env -i HOME=/nonexistent PATH=/usr/bin:/bin /bin/sh -c 'check-orders'
```

```text
OK: brewbase-orders active, http://127.0.0.1:3000/healthz healthy
exit=0
2026-11-11 menu-api ERROR=1 WARN=0 INFO=1 DEBUG=0
2026-11-11 orders-api ERROR=1 WARN=1 INFO=1 DEBUG=0
/bin/sh: 1: check-orders: not found
```

**Why:** the third command reproduces cron's environment. It fails, which tells you the cron file needs a `PATH` line or absolute paths. (`bb-nightly-summary` may also print a `bb-logs: skipped N malformed line(s)` warning if other files in `/var/log/brewbase` use a different format; that is expected.)

### Step 3: write the cron file

Create `/etc/cron.d/brewbase-ops` with `sudoedit /etc/cron.d/brewbase-ops` (or `sudo nano`). It needs:

- `SHELL=/bin/bash`, a `PATH=` line that includes `/opt/brewbase-ops/bin`, and `MAILTO=""`;
- a line that runs `check-orders` every five minutes as `brewbase`, sending stdout and stderr to `logger -t bb-health`;
- a line that runs `bb-nightly-summary` at 02:30 every day as `brewbase`, sending output to `logger -t bb-nightly`.

Remember the user field, and do not put a `%` in any job line.

### Step 4: owner, mode and name

```bash
sudo chown root:root /etc/cron.d/brewbase-ops
sudo chmod 644 /etc/cron.d/brewbase-ops
ls -l /etc/cron.d/
```

**Why:** cron ignores files that are group- or world-writable, and Ubuntu's cron ignores names with a dot. No restart is needed.

### Step 5: prove the command lines work in cron's environment

Copy each command (everything after the user field) into this test, which uses the same user, shell, `PATH` and working directory as cron:

```bash
cd / && sudo -u brewbase env -i HOME=/nonexistent SHELL=/bin/bash \
  PATH=/opt/brewbase-ops/bin:/usr/bin:/bin /bin/bash -c 'check-orders 2>&1 | logger -t bb-health'
cd / && sudo -u brewbase env -i HOME=/nonexistent SHELL=/bin/bash \
  PATH=/opt/brewbase-ops/bin:/usr/bin:/bin /bin/bash -c 'bb-nightly-summary 2>&1 | logger -t bb-nightly'
journalctl -t bb-health -t bb-nightly --since "10 min ago" --no-pager
```

```text
Nov 12 14:21:07 ubu1 bb-health[31877]: OK: brewbase-orders active, http://127.0.0.1:3000/healthz healthy
Nov 12 14:21:09 ubu1 bb-nightly[31902]: 2026-11-11 menu-api ERROR=1 WARN=0 INFO=1 DEBUG=0
Nov 12 14:21:09 ubu1 bb-nightly[31902]: 2026-11-11 orders-api ERROR=1 WARN=1 INFO=1 DEBUG=0
```

### Step 6: wait for cron itself

Wait until the next five-minute boundary has passed (at most five minutes), then:

```bash
journalctl -u cron --since "10 min ago" --no-pager | grep CMD
journalctl -t bb-health --since "10 min ago" --no-pager
```

```text
Nov 12 14:25:01 ubu1 CRON[32010]: (brewbase) CMD (check-orders 2>&1 | logger -t bb-health)
Nov 12 14:25:01 ubu1 bb-health[32013]: OK: brewbase-orders active, http://127.0.0.1:3000/healthz healthy
```

**Why:** the `CMD` line proves cron started the job; the `bb-health` line proves it produced a result. For the nightly job, you would have to wait until 02:30; instead, check its schedule with `systemd-analyze calendar '*-*-* 02:30'`, or temporarily copy the line with `* * * * *` into a second file, wait a minute and delete that file.

### Step 7: break it on purpose (optional, 5 minutes)

Rename the file to `brewbase-ops.cron`, wait for the next five-minute run, and confirm that nothing appears. Rename it back.

## Validation

```bash
sudo bash check.sh
```

```text
PASS cron.service is active
PASS /etc/cron.d/brewbase-ops exists (a name without a dot, so Debian cron reads it)
PASS owned by root:root with mode 644
PASS file ends with a newline
PASS health job runs every five minutes (*/5 * * * *)
PASS health job runs as brewbase
PASS health job logs with the tag bb-health
PASS nightly job runs once a day at 02:30
PASS nightly job runs as brewbase
PASS nightly job logs with the tag bb-nightly
PASS no unescaped % in job lines
PASS 3 bb-health record(s) with a check-orders result
PASS 2 bb-nightly record(s)
PASS at least three tagged journal records (5)
```

`check.sh` reads the file, the cron service state and the last 24 hours of the journal. It does not wait for cron. The reference `solution.sh` produces the records by running each job command in cron's environment (step 5); `sudo bash solution.sh --wait` also waits up to six minutes for cron's own run.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| No `CMD` lines at all | File ignored: name with a dot, wrong owner or mode, no newline at the end | Step 4; `tail -c1 file \| od -c` shows `\n` |
| `CMD` line but no `bb-health` line | Command fails before `logger` gets output, or output not piped | Run the step 5 test; check `2>&1 \|` order |
| `check-orders: not found` in the journal | `PATH` line missing or wrong | `PATH=/opt/brewbase-ops/bin:/usr/bin:/bin` |
| `bb-health` says `DOWN: brewbase-orders is not active` | The service stopped | `sudo systemctl start brewbase-orders` (or rerun `setup.sh`) |
| `bb-nightly` prints nothing | No lines for yesterday (setup run before midnight, now a day later) | Rerun `setup.sh` to refresh the sample log |
| `bb-logs: cannot read` | `brewbase` cannot read a log file | `ls -l /var/log/brewbase`; group `brewbase` needs read |

## Cleanup

Keep the setup if you continue with C06-LAB18. Otherwise:

```bash
sudo bash cleanup.sh
sudo bash check.sh --cleaned
```

The journal records stay until journald's normal retention removes them.

## Stretch goals

- Replace `| logger -t bb-health` with `systemd-cat -t bb-health check-orders` and confirm with `journalctl -t bb-health -o verbose` that the `PRIORITY` and `_UID` fields differ.
- Make `check-orders` log `DOWN` and `DEGRADED` results at priority `err`/`warning` (`logger -p user.err`), then find them with `journalctl -t bb-health -p warning`.
- Install the same file on rocky1 and find the `CROND` lines with `journalctl -u crond`.
