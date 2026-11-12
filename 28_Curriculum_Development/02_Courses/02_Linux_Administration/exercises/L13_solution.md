# C02-L13 Practical assignment: reference solution

Open only after you have your own answer. Outputs are in the formats of systemd 255 on Ubuntu 24.04; your times and PIDs differ.

## 1. Example incident note (fault `port`)

```text
Incident BB-2201 round 3                                  2026-11-12   ubu1   author: <you>
Symptom:    09:02 curl 127.0.0.1:3000/healthz -> connection refused.
Evidence:   09:03 systemctl status: failed (Result: start-limit-hit); last run status=1/FAILURE.
            09:04 journalctl -u brewbase-orders -b: "FATAL cannot listen on 127.0.0.1:3000: Address already in use".
            09:05 sudo ss -ltnp 'sport = :3000' -> python3 pid=3120; systemctl status 3120 -> orders-debug.service
                  (/usr/bin/python3 -m http.server 3000, running as nobody since 08:40).
Cause:      a debug web server left running on the service's port; each start of brewbase-orders failed to bind,
            the unit looped and hit its start limit.
Fix:        09:07 sudo systemctl stop orders-debug; reset-failed brewbase-orders; start; 09:08 /healthz 200,
            check.sh all PASS.
Prevention: no ad-hoc servers on service ports (team rule); weekly comparison of listening sockets with the
            expected list; alert when brewbase-orders enters failed.
```

## 2. Failure catalogue

| Fault | Result | Exit status | First line naming the cause | Confirming command | Fix |
|---|---|---|---|---|---|
| `exec` | exit-code | 203/EXEC | `Failed to locate executable /usr/local/bin/python3` | `ls -l /usr/local/bin/python3`; `command -v python3` | Correct `ExecStart=`; `daemon-reload` |
| `envfile` | resources | none (never spawned) | `Failed to load environment files: No such file or directory` | `ls -l /etc/brewbase/` | Rename `orders.env.old` back |
| `port` | exit-code, then start-limit-hit | 1/FAILURE | `FATAL cannot listen on 127.0.0.1:3000: Address already in use` | `sudo ss -ltnp 'sport = :3000'`; `systemctl status PID` | Stop `orders-debug.service`; `reset-failed` |
| `logdir` | exit-code, then start-limit-hit | 1/FAILURE | `FATAL cannot write to /var/log/brewbase/orders.log: Permission denied` | `ls -ld /var/log/brewbase`; `sudo -u brewbase test -w ...` | `chown brewbase:brewbase`, `chmod 750`; `reset-failed` |
| `dropin` | (unit not loaded) | none | `Service has more than one ExecStart= setting ... Refusing.` | `systemd-analyze verify`; `systemctl cat` | Remove or fix `20-debug.conf`; `daemon-reload` |
| `startlimit` | start-limit-hit (each run exit-code) | 1/FAILURE | `FATAL ORDERS_LOG_LEVEL must be one of ..., got 'info   # was debug ...'` | `systemd-run --pty --uid=brewbase -p EnvironmentFile=...` | Comment on its own line; `reset-failed` |

`solution.sh` in the lab folder performs this routine as a script; read it after your rounds.

## 3. Runbook outline (Ubuntu 24.04; Rocky identical unless noted)

```text
brewbase-orders: health check fails
0 Symptom   curl -i http://127.0.0.1:3000/healthz              healthy: HTTP 200 {"status": "ok"}
1 Status    systemctl status brewbase-orders --no-pager        healthy: Loaded: loaded; Active: active (running)
            not loaded -> systemd-analyze verify /etc/systemd/system/brewbase-orders.service; systemctl cat
2 Journal   journalctl -u brewbase-orders -b -n 30 --no-pager  read upwards to the first FATAL / Failed at step
            unfamiliar systemd message -> journalctl -xeu brewbase-orders
3 Config    systemctl cat brewbase-orders; sudo cat /etc/brewbase/orders.env; ls -ld /var/log/brewbase
4 Reproduce sudo systemd-run --pty --uid=brewbase -p EnvironmentFile=/etc/brewbase/orders.env \
              -E ORDERS_PORT=3000 /usr/bin/python3 /opt/brewbase/orders_api.py
5 Depends   sudo ss -ltnp 'sport = :3000'; systemctl list-dependencies brewbase-orders
            (Rocky, permission denied with correct owner: ls -Zd /var/log/brewbase)
6 Fix       one change; sudo systemctl daemon-reload if a unit/drop-in changed;
            sudo systemctl reset-failed brewbase-orders; sudo systemctl start brewbase-orders
7 Verify    curl /healthz -> 200; systemctl is-active -> active; newest journal line is a clean start
            Write the incident note (symptom, evidence, cause, fix, prevention).
```

## 4. Prevention change (example)

```bash
# Ubuntu 24.04 / Rocky 9: let systemd own the log directory
sudo systemctl edit brewbase-orders      # add the two lines below, save
#   [Service]
#   LogsDirectory=brewbase
sudo systemctl daemon-reload
sudo chown root:root /var/log/brewbase   # simulate the restore fault
sudo systemctl restart brewbase-orders   # systemd fixes the owner before starting
ls -ld /var/log/brewbase                 # drwxr-xr-x ... brewbase brewbase ... (LogsDirectoryMode= defaults to 0755)
curl -s http://127.0.0.1:3000/healthz
```

With `LogsDirectory=`, systemd creates `/var/log/brewbase` if missing and makes it owned by `User=`/`Group=` before every start, so the `logdir` fault cannot happen again. Its default mode is 0755; add `LogsDirectoryMode=0750` to keep the directory private.

## Marking notes

- Full marks need the evidence lines quoted from real output and causes that match `--reveal`.
- Deduct for any fix that hides the problem (`User=root`, `chmod 777`, `Restart=always`, `EnvironmentFile=-`).
- Accept other reasonable prevention items if they would detect or prevent the cause.
