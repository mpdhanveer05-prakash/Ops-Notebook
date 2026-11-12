# C02-LAB11 Run a Brewbase stub as a systemd service

> Lesson: [C02-L11 systemd - writing and managing services](../../lessons/L11_Systemd_Writing_And_Managing_Services.md) · Tier: `local-vm` · Cost: free · About 50 minutes · Status: draft

## Objective

Install the provided orders-api stub as `brewbase-orders.service` on ubu1: running as the `brewbase` account, configured through an `EnvironmentFile`, restarting on failure, limited to 256 MB of memory, with sandboxing options, enabled at boot. Then change its port to the documented 3000 with a drop-in. Success: the service survives a reboot, comes back after `kill -9`, and `curl http://127.0.0.1:3000/healthz` returns 200.

## Environment and cost

ubu1 (Ubuntu Server 24.04 LTS, systemd 255). Free. Needs `sudo`. About 50 minutes. The same unit works on rocky1 (systemd 252). Keep the result: C02-LAB12 reads this service's logs and C02-LAB13 troubleshoots it.

## Prerequisites

- C02-L11 read, especially 4.3-4.10.
- C02-L06 (service accounts) and C02-L07 (ownership).
- The course `labs` folder on ubu1 (for example `~/c02-labs`).

## Tools and versions

| Tool | Version written against | Notes |
|---|---|---|
| Ubuntu Server | 24.04 LTS | |
| systemd | 255 | `systemctl`, `systemd-analyze`, `systemd-cgtop`, `journalctl` |
| Python | 3.12 (`/usr/bin/python3`) | Runs the stub; standard library only |
| orders-api stub | `files/orders_api.py`, version `c02-stub-1` | Settings from environment variables: `ORDERS_BIND`, `ORDERS_PORT`, `ORDERS_LOG_DIR`, `ORDERS_LOG_LEVEL`; endpoints `/healthz`, `/orders` |
| curl | 8.5 | Tests |

## What you will build (sketch)

```text
/opt/brewbase/orders_api.py                     root:root 644   (installed by setup.sh)
/etc/brewbase/orders.env                        root:brewbase 640   ORDERS_BIND, ORDERS_LOG_LEVEL, ORDERS_LOG_DIR
/var/log/brewbase/                              brewbase:brewbase 750   orders.log
/etc/systemd/system/brewbase-orders.service     User=brewbase, Restart=on-failure, MemoryMax=256M, sandboxing,
                                                Environment=ORDERS_PORT=8000, WantedBy=multi-user.target
/etc/systemd/system/brewbase-orders.service.d/10-port.conf    Environment=ORDERS_PORT=3000

systemd (PID 1) ──starts──► python3 orders_api.py (user brewbase) ──listens──► 127.0.0.1:3000 /healthz
```

## Steps

### Step 1: set up

```bash
cd ~/c02-labs/LAB11_Run_A_Brewbase_Stub_As_A_Systemd_Service
sudo bash setup.sh
```

```text
setup: ready.
  service account: uid=998(brewbase) gid=998(brewbase) groups=998(brewbase)
  program:         /opt/brewbase/orders_api.py (owned by root, readable by all)
...
```

Your UID may differ. If C02-LAB06 already created `brewbase`, it is reused.

### Step 2: run it by hand first, and see what is missing

```bash
mkdir -p ~/l11-try
ORDERS_LOG_DIR=~/l11-try nohup python3 /opt/brewbase/orders_api.py > ~/l11-try/out.txt 2>&1 &
sleep 1; curl -s http://127.0.0.1:3000/healthz; echo
ps -o pid,user,cmd -p $!
kill $!; rm -r ~/l11-try
```

```text
{"status": "ok", "service": "brewbase-orders", "version": "c02-stub-1", "pid": 3802, "cached_renders": 2}
    PID USER     CMD
   3802 admin    python3 /opt/brewbase/orders_api.py
```

**Why:** it works, but it runs as **you**, logs into your home directory, will not start at boot, will not restart if it crashes, and has no memory limit. Write down these five gaps; the unit closes each one. (Without `ORDERS_LOG_DIR` it would try `/var/log/brewbase`, which does not exist yet: try it and read the `FATAL` line.)

### Step 3: the environment file

Create `/etc/brewbase/orders.env` (directory `root:brewbase 750`, file `root:brewbase 640`) with:

```text
ORDERS_BIND=127.0.0.1
ORDERS_LOG_LEVEL=info
ORDERS_LOG_DIR=/var/log/brewbase
```

Do **not** put `ORDERS_PORT` in this file (step 7 explains why). `install -d -o root -g brewbase -m 0750 /etc/brewbase` creates the directory with the right owner in one command.

### Step 4: the log directory

```bash
sudo install -d -o brewbase -g brewbase -m 0750 /var/log/brewbase
```

**Why:** the stub refuses to start if it cannot write its log (it prints `brewbase-orders: FATAL cannot write to /var/log/brewbase/orders.log`). The service account owns only this directory. (Alternative you can try later: `LogsDirectory=brewbase` in the unit.)

### Step 5: write the unit

Write `/etc/systemd/system/brewbase-orders.service` from the specification, using lesson section 4.5 as your guide:

| Requirement | Your line(s) |
|---|---|
| Description `Brewbase orders API (C02 course stub)` | `[Unit]` |
| Start limit: 5 starts in 60 s | `[Unit]` |
| Runs `/usr/bin/python3 /opt/brewbase/orders_api.py` as `brewbase:brewbase` in `/opt/brewbase` | `[Service]` |
| Reads `/etc/brewbase/orders.env`; default port `ORDERS_PORT=8000` set in the unit | `[Service]` |
| Restarts on failure after 2 s | `[Service]` |
| `MemoryMax=256M`, `CPUQuota=50%`, `TasksMax=64` | `[Service]` |
| `NoNewPrivileges=yes` plus at least one of `PrivateTmp=yes`, `ProtectSystem=full`, `ProtectHome=yes` | `[Service]` |
| Started at boot on a server | `[Install]` |

Then:

```bash
sudo systemd-analyze verify /etc/systemd/system/brewbase-orders.service
sudo systemctl daemon-reload
sudo systemctl enable --now brewbase-orders
systemctl status brewbase-orders --no-pager
curl -s http://127.0.0.1:8000/healthz; echo
```

```text
● brewbase-orders.service - Brewbase orders API (C02 course stub)
     Loaded: loaded (/etc/systemd/system/brewbase-orders.service; enabled; preset: enabled)
     Active: active (running) since Thu 2026-11-12 15:10:02 UTC; 2s ago
   Main PID: 4120 (python3)
      Tasks: 3 (limit: 64)
     Memory: ... (max: 256.0M available: ...)
        CPU: ...
     CGroup: /system.slice/brewbase-orders.service
             └─4120 /usr/bin/python3 /opt/brewbase/orders_api.py
... brewbase-orders: ... INFO brewbase-orders c02-stub-1 listening on http://127.0.0.1:8000 ...
{"status": "ok", ...}
```

**Why:** `verify` catches typos before systemd sees the file; `enable --now` creates the boot link and starts it in one step. Note `limit: 64` and `max: 256.0M` in the status: your limits are in force. The exact layout of the memory line varies.

### Step 6: look at what you built

```bash
systemctl show brewbase-orders -p User -p MemoryMax -p CPUQuotaPerSecUSec -p Restart -p NRestarts
ps -o user,pid,cmd -C python3
sudo systemd-cgtop -n 1 | head -n 6
systemd-analyze security brewbase-orders --no-pager | tail -n 1
sudo tail -n 2 /var/log/brewbase/orders.log
```

Record the security score. Then try commenting out the four sandboxing lines, `daemon-reload`, and score again, to see what they are worth. Put them back.

### Step 7: change the port with a drop-in

Ops decided the API must listen on the documented port 3000. Do **not** edit the unit: create `/etc/systemd/system/brewbase-orders.service.d/10-port.conf` containing

```ini
[Service]
Environment=ORDERS_PORT=3000
```

then `sudo systemctl daemon-reload && sudo systemctl restart brewbase-orders`, and check with `systemctl cat brewbase-orders`, `ss -ltn | grep 3000` and `curl -s http://127.0.0.1:3000/healthz`. (`sudo systemctl edit brewbase-orders` does the same through an editor, naming the file `override.conf`.)

**Why the port is not in orders.env:** variables from an `EnvironmentFile=` override `Environment=` lines, including those in drop-ins. If `ORDERS_PORT=8000` were in the file, your drop-in would silently have no effect. Try it if you like, then remove it again.

### Step 8: crash it

```bash
systemctl show -p MainPID -p NRestarts brewbase-orders
sudo kill -9 "$(systemctl show -p MainPID --value brewbase-orders)"
sleep 3
systemctl show -p MainPID -p NRestarts brewbase-orders
sudo journalctl -u brewbase-orders -n 5 --no-pager
```

**Expected:** a new MainPID, `NRestarts` one higher, and journal lines such as `Main process exited, code=killed, status=9/KILL`, `Failed with result 'signal'`, `Scheduled restart job`. Then `sudo systemctl stop brewbase-orders`: it stays stopped (a stop is not a failure). Start it again.

### Step 9: survive a reboot (manual)

```bash
sudo reboot
```

Log in again and run `systemctl is-active brewbase-orders` and `curl -s http://127.0.0.1:3000/healthz`. Both must succeed without you starting anything.

### Step 10: check

```bash
sudo bash check.sh
```

```text
PASS unit file /etc/systemd/system/brewbase-orders.service exists
PASS User=brewbase
PASS EnvironmentFile=/etc/brewbase/orders.env
PASS /etc/brewbase/orders.env exists
PASS Restart=on-failure
PASS MemoryMax=256M
PASS NoNewPrivileges=yes
PASS at least one more sandboxing option (3 of PrivateTmp/ProtectSystem/ProtectHome)
PASS enabled at boot
PASS wanted by multi-user.target
PASS a drop-in in /etc/systemd/system/brewbase-orders.service.d sets ORDERS_PORT=3000
PASS the main unit was not edited for the port
PASS service is active
PASS main process 4371 runs as brewbase
PASS GET http://127.0.0.1:3000/healthz -> 200
PASS after kill -9 of PID 4371, systemd restarted it as PID 4398 (NRestarts 1 -> 2)
All checks passed. Now prove the reboot test yourself (README step 9).
```

## Validation

`check.sh` reads properties with `systemctl show` (what systemd actually uses, drop-ins included), not your file's text, so equivalent spellings pass. It kills the main process with SIGKILL and waits up to 15 seconds for a new, healthy main process. It cannot reboot your VM: step 9 is your evidence for "survives a reboot". `solution.sh` is the reference solution.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `status=217/USER` | `brewbase` account missing | Run `setup.sh`, or `useradd -r -s /usr/sbin/nologin brewbase` |
| `FATAL cannot write to /var/log/brewbase/orders.log` | Log directory missing or owned by root | Step 4 |
| Result `resources`, `Failed to load environment files` | `/etc/brewbase/orders.env` missing or misspelled | Step 3; `systemctl cat` shows the path systemd expects |
| `FATAL ORDERS_LOG_LEVEL must be one of ...` | A typo or a trailing comment on a value line | One `VAR=value` per line; comments on their own lines |
| Still on port 8000 after the drop-in | No `daemon-reload`/restart, or `ORDERS_PORT` also in `orders.env` | Step 7 |
| `Unknown key name 'StartLimitBurst' in section 'Service'` | Wrong section | Move both `StartLimit*` lines to `[Unit]` |
| Service not started after reboot | Not enabled, or no `[Install]` section | `systemctl is-enabled`; add `WantedBy=multi-user.target`; `enable` |
| `start-limit-hit` while experimenting | Too many restarts in 60 s | Fix the cause, then `sudo systemctl reset-failed brewbase-orders` |

## Cleanup

Keep the service if you continue with C02-LAB12 and C02-LAB13. Otherwise:

```bash
sudo bash cleanup.sh
sudo bash check.sh --cleaned
```

## Stretch goals

1. Replace the manual log directory with `LogsDirectory=brewbase`, delete `/var/log/brewbase`, restart, and see systemd create it with the right owner.
2. Tighten to `ProtectSystem=strict` and make it work (hint: `LogsDirectory=` or `ReadWritePaths=`). Compare the security scores.
3. Set `ORDERS_CACHE_MODE=unbounded` in the environment file (the stub then leaks 4 MiB every half second), restart, and watch `systemd-cgtop` until the OOM killer acts. What does `systemctl status` show as the Result? Set it back to `bounded`.
4. Run the same unit on rocky1. What, if anything, did you have to change?
