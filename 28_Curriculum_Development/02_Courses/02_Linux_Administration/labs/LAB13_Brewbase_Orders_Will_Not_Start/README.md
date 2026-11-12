# C02-LAB13 brewbase-orders will not start

> Lesson: [C02-L13 Troubleshooting failed services](../../lessons/L13_Troubleshooting_Failed_Services.md) · Tier: `local-vm` · Cost: free · About 20-30 minutes per round, six rounds · Status: draft

## Objective

A break script applies one of six faults to `brewbase-orders.service` at a time. Starting only from the ticket "the health check fails", use the diagnosis routine from C02-L13 (status, journal, configuration, manual reproduction, dependencies, fix, verify) to bring the service back, **without restoring a snapshot**, and write an incident note that names the cause and the evidence. Repeat until you have met all six faults.

## Environment and cost

`ubu1` (Ubuntu Server 24.04 LTS) from C02-LAB02; every round can be repeated on `rocky1` (Rocky Linux 9), where the commands are the same. Free. The lab needs `sudo`. Take a snapshot named `before-lab13` (C01-L06) as a safety net, but do not restore it to "fix" a round: restoring is not fixing.

The scripts install their own copy of the course's orders-api stub as `brewbase-orders.service`, built the way C02-LAB11 describes (user `brewbase`, `EnvironmentFile=/etc/brewbase/orders.env`, `Restart=on-failure`, `MemoryMax=256M`, a drop-in for the port). If you already have your own installation from C02-LAB11, `setup.sh` backs it up once to `/var/lib/c02-orders-lab/backup` and `cleanup.sh` puts it back.

## Prerequisites

- C02-L13 read, especially sections 4 (the routine and the failure results) and 7 (the demonstration).
- C02-L11 (systemd units, drop-ins) and C02-L12 (journalctl filters).
- The course `labs` folder on ubu1 (C02-LAB02), here at `~/c02-labs`.

## Tools and versions

| Tool | Written against | Notes |
|---|---|---|
| Ubuntu Server | 24.04 LTS | systemd 255, Python 3.12, iproute2 6.1 (`ss`), curl 8.5 |
| Rocky Linux | 9 | systemd 252, Python 3.9; same commands |
| `files/orders_api.py` | course stub `c02-stub-1` | Standard library only; fails fast with `brewbase-orders: FATAL ...` lines |

## What you will build (sketch)

```text
curl 127.0.0.1:3000/healthz
        │
        ▼
brewbase-orders.service ── User=brewbase ── /usr/bin/python3 /opt/brewbase/orders_api.py
   │  EnvironmentFile=/etc/brewbase/orders.env      (bind address, log dir, log level)
   │  drop-in 10-port.conf: Environment=ORDERS_PORT=3000
   │  writes /var/log/brewbase/orders.log           (must be writable by brewbase)
   └─ Restart=on-failure, RestartSec=2, StartLimitBurst=5 in 60 s
```

## Steps

All commands run on **ubu1** (Ubuntu 24.04) unless marked Rocky. Outputs are examples; PIDs and times differ.

### Step 1: start a round

```bash
# Ubuntu 24.04
cd ~/c02-labs/LAB13_Brewbase_Orders_Will_Not_Start
bash setup.sh
```

```text
== Installing a fresh brewbase-orders (any earlier fault is reset)
{"status": "ok", "service": "brewbase-orders", "version": "c02-stub-1", "pid": 2210, "cached_renders": 1}
install.sh: brewbase-orders is installed and healthy on 127.0.0.1:3000
== Waiting 15 seconds for systemd to settle (restarts, rate limits) ...

=== Ticket BB-2201 (Priority 2) ====...
```

Why: every round starts from a known-good installation, then exactly one thing is broken. Open your incident notebook and write the time and the ticket text.

### Step 2: reproduce the symptom

```bash
curl -i http://127.0.0.1:3000/healthz
```

```text
curl: (7) Failed to connect to 127.0.0.1 port 3000 after 0 ms: Couldn't connect to server
```

### Step 3: follow the routine, evidence first

Work through the routine from C02-L13 section 4.1 and write each finding with its time. The commands you need are all in the lesson:

1. `systemctl status brewbase-orders --no-pager` (Loaded line, Active line, `Result`, `status=`).
2. `journalctl -u brewbase-orders -b --no-pager -n 30` and, for systemd's own explanation, `journalctl -xeu brewbase-orders`.
3. Configuration: `systemctl cat brewbase-orders`, `systemd-analyze verify /etc/systemd/system/brewbase-orders.service`, `sudo cat /etc/brewbase/orders.env`, `ls -ld /var/log/brewbase`.
4. Reproduce by hand as the service user (lesson section 7.4), for example:
   `sudo systemd-run --pty --uid=brewbase -p EnvironmentFile=/etc/brewbase/orders.env -E ORDERS_PORT=3000 /usr/bin/python3 /opt/brewbase/orders_api.py`
5. Dependencies: `sudo ss -ltnp 'sport = :3000'`, `systemctl list-dependencies brewbase-orders`.

### Step 4: fix the cause, then clear the failed state and start once

Make one change that addresses the cause. If the unit or its drop-ins changed, run `sudo systemctl daemon-reload`. If the status says `start-limit-hit`, run `sudo systemctl reset-failed brewbase-orders`. Then `sudo systemctl restart brewbase-orders` and re-test with curl.

Fixes that hide the problem do not count: no `chmod 777`, no `User=root`, no `Restart=always`, no deleting the drop-in directory wholesale. `check.sh` looks for these.

### Step 5: verify and write the note

```bash
bash check.sh
```

Then write the incident note (template in C02-L13 section 4.6), and only then look at what the script did:

```bash
bash setup.sh --reveal
```

```text
Fault(s) applied in this round: logdir
```

### Step 6: the next round

Run `bash setup.sh` again (a random fault each time) or choose one: `LAB13_FAULT=dropin bash setup.sh`. The six names are `exec envfile port logdir dropin startlimit`. For a hard final round, `LAB13_FAULT=all bash setup.sh` applies all six at once; fix them in the order the evidence reveals them.

## Validation

`bash check.sh` needs no `sudo` and changes nothing except placing one test order. Expected when fixed:

```text
PASS unit loads without errors
PASS service is active (running)
PASS service is enabled at boot
PASS service runs as the brewbase account
PASS Restart=on-failure kept (no Restart=always loop hiding faults)
PASS EnvironmentFile /etc/brewbase/orders.env exists
PASS /etc/brewbase/orders.env has no comments after values
PASS /var/log/brewbase belongs to brewbase
PASS /var/log/brewbase is not world-writable (750)
PASS no stray debug server is running
PASS GET /healthz -> 200 ok
PASS the answer comes from the service's Main PID (2291)
PASS POST /orders -> 201 (the service can write its log)
All checks passed. Finish your incident note, then: bash setup.sh --reveal
```

A round is complete when `check.sh` passes **and** your note names the cause, the evidence (command and key output line), the fix and one prevention idea. The lab is complete after all six faults.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `Start request repeated too quickly` when you start the service | The unit hit its start limit (5 starts in 60 s); manual starts count too | Fix the cause first, then `sudo systemctl reset-failed brewbase-orders` |
| Your edit to the unit "does nothing" | systemd still uses the old version | `sudo systemctl daemon-reload` (status shows a warning when this is needed) |
| `journalctl` shows nothing for the unit | You are not in the `adm`/`systemd-journal` group | Use `sudo journalctl ...` |
| Manual run works but the service fails | You reproduced with your own shell's parsing or your own user | Reproduce with `systemd-run --uid=brewbase -p EnvironmentFile=...` (lesson 7.4) |
| `setup.sh: python3 is missing` on Rocky minimal | Python is not in every minimal install | `sudo dnf install -y python3` |
| Stuck for more than 20 minutes | It happens | Re-read the evidence table in lesson section 4.3, then `bash setup.sh --reveal` and find the evidence you missed |

## Cleanup

```bash
bash cleanup.sh
bash check.sh --cleaned
```

```text
install.sh: brewbase-orders lab installation removed
PASS the lab's unit file is gone (or your own earlier installation was restored)
PASS orders-debug.service is not running
PASS lab state directory is gone
```

Keep your six incident notes; they are part of your P01 portfolio and practice for C02-SV2.

## Stretch goals

- Repeat two rounds on rocky1 and note any difference in messages (systemd 252 vs 255).
- Write a one-page runbook "brewbase-orders health check fails" that a colleague could follow at 03:00.
- Add `ExecStartPre=/usr/bin/test -w /var/log/brewbase` to a drop-in and see how the failure message changes. Is that better or worse than the application's own check?
