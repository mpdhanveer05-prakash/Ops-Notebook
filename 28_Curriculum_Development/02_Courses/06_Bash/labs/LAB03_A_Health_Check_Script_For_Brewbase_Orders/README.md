# C06-LAB03 A health-check script for brewbase-orders

> Lesson: [C06-L03 Conditions, exit codes and your first robust script](../../lessons/L03_Conditions_Exit_Codes_And_Your_First_Robust_Script.md) · Tier: `local-vm` · Cost: free · About 60 minutes · Status: draft (the reference script was run in Git Bash against the stub with `systemctl` and `ss` mocked; setup.sh, check.sh and cleanup.sh have not yet run on a systemd host or in CI)

## Objective

Write `check-orders.sh`, which checks the orders service in three steps (systemd unit active, port listening, `GET /healthz` answers HTTP 200 within 2 seconds) and reports **healthy, degraded or down** with exit status 0, 1 or 2 and a one-line message. Success: the harness stops, slows and breaks a stub service and your script reports each state correctly; ShellCheck reports nothing.

## Environment and cost

ubu1 (Ubuntu Server 24.04 LTS) with systemd. Free. `setup.sh` installs a separate stub unit, `c06-lab03-orders`, on `127.0.0.1:13080`, so your C02 `brewbase-orders` service (port 3000) is never stopped or changed. Needs `sudo`.

## Prerequisites

- C06-L03, sections 4.5-4.8 and 7.5-7.7.
- C02-L11 (systemd units). C02-LAB11 is not required for this lab.

## Tools and versions

| Tool | Version written against | Notes |
|---|---|---|
| GNU Bash | 5.2 | |
| curl | 8.5 (Ubuntu 24.04) | `--fail --silent --show-error --max-time` |
| systemd / `systemctl` | 255 | `is-active` |
| `ss` (iproute2) | 6.1 | `ss -ltnH "sport = :PORT"` |
| Python 3 | 3.12 | runs the stub |
| ShellCheck | 0.9.0 (Ubuntu archive) | |

## The specification

`check-orders.sh` (no arguments):

1. Reads `ORDERS_UNIT` (default `brewbase-orders`), `ORDERS_PORT` (default `3000`), `ORDERS_HOST` (default `127.0.0.1`) and `ORDERS_TIMEOUT` (default `2`) from the environment.
2. If the unit is not active: prints `DOWN: ...` and exits **2**. If nothing listens on the port: `DOWN: ...`, exit **2**.
3. Requests `http://HOST:PORT/healthz` with a total time limit of `ORDERS_TIMEOUT` seconds. HTTP 200 in time: `OK: ...`, exit **0**. Timeout, an HTTP error status or any other curl failure: `DEGRADED: ...` with the reason, exit **1**.
4. Prints exactly **one line** to standard output in every case.
5. `-h`/`--help` prints usage and exits 0; any other argument prints usage to standard error and exits 3; a missing tool (`systemctl`, `ss`, `curl`) prints `UNKNOWN: ...` and exits 3.
6. Uses the layout of lesson section 4.7 and passes ShellCheck.

## What you will build (sketch)

```text
 check.sh (harness)                    stub: c06-lab03-orders.service  127.0.0.1:13080
   echo ok|slow|error > /var/lib/c06-lab03/mode   ───────▶  re-read on every request
   systemctl stop/start c06-lab03-orders
   ORDERS_UNIT=c06-lab03-orders ORDERS_PORT=13080 ~/c06-lab03/check-orders.sh
        ├─ systemctl is-active --quiet ─────── not active  ─▶ "DOWN: ..."      exit 2
        ├─ ss -ltnH "sport = :13080" ──────── empty       ─▶ "DOWN: ..."      exit 2
        └─ curl --fail -sS --max-time 2 /healthz
              ├─ 0  ─▶ "OK: ..."                                               exit 0
              ├─ 28 ─▶ "DEGRADED: ... did not answer within 2s"                exit 1
              └─ 22 / other ─▶ "DEGRADED: ... returned HTTP 500"               exit 1
```

## Steps

1. **Prepare:** `bash setup.sh`. It installs ShellCheck, curl and iproute2 if missing, the stub in `/usr/local/lib/c06-lab03/`, the unit `c06-lab03-orders`, and a starter `~/c06-lab03/check-orders.sh`. Expected last lines:

   ```text
   ● c06-lab03-orders.service - C06-LAB03 orders health-check stub
        Loaded: loaded (/etc/systemd/system/c06-lab03-orders.service; static)
        Active: active (running) since ...
   ```

2. **Explore the stub by hand:**

   ```bash
   curl -fsS http://127.0.0.1:13080/healthz; echo "rc=$?"
   echo error | sudo tee /var/lib/c06-lab03/mode
   curl -fsS http://127.0.0.1:13080/healthz; echo "rc=$?"
   echo slow | sudo tee /var/lib/c06-lab03/mode
   curl -fsS --max-time 2 http://127.0.0.1:13080/healthz; echo "rc=$?"
   echo ok | sudo tee /var/lib/c06-lab03/mode
   ```

   Expect `ok` and `rc=0`, then `curl: (22) ... error: 500` and `rc=22`, then `curl: (28) Operation timed out ...` and `rc=28`.

3. **Write the header and constants** (section 4.7): usage, configuration, the exit-status table.
4. **Add the three checks** in `main`, cheapest first, each ending in `echo` and `exit` with a named code.
5. **Test each state** with `ORDERS_UNIT=c06-lab03-orders ORDERS_PORT=13080 ~/c06-lab03/check-orders.sh; echo $?`, switching the mode file and using `sudo systemctl stop c06-lab03-orders` / `start`.
6. **Lint:** `shellcheck ~/c06-lab03/check-orders.sh` until it prints nothing.
7. **Check:** `bash check.sh`. Optionally point the script at your real service: `~/c06-lab03/check-orders.sh` with the defaults checks `brewbase-orders` on port 3000.

## Validation

`check.sh` (uses `sudo` to control the stub) checks:

```text
PASS healthy: exit status 0
PASS healthy: one line starting 'OK'
PASS healthy: finished in 0s
PASS slow: exit status 1
PASS slow: one line starting 'DEGRADED'
PASS slow: finished in 2s
PASS HTTP 500: exit status 1
...
PASS stopped: exit status 2
PASS stopped: one line starting 'DOWN'
PASS unknown option: exit 3 with a message on stderr
PASS shebang is Bash
PASS shellcheck: no findings
All checks passed.
```

Each case must finish within 6 seconds (so the script must use a timeout). Test another script with `LAB03_SCRIPT=/path bash check.sh`.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `slow` case reports `OK` after 3 s | No `--max-time` | `curl --max-time "$TIMEOUT"` |
| `HTTP 500` case reports `OK` | No `--fail` | `curl --fail` |
| Two lines of output | curl's error message reached stdout, or extra `echo`s | `2>/dev/null` on curl inside `$( )`; one `echo` per path |
| `stopped` case says `DEGRADED` | Unit check missing or after the HTTP check | Check `systemctl is-active` first |
| `ss: command not found` | iproute2 missing (minimal images) | `sudo apt-get install iproute2` |
| Stub does not start | Port 13080 in use or Python missing | `systemctl status c06-lab03-orders`, `journalctl -u c06-lab03-orders` |

## Cleanup

```bash
bash cleanup.sh          # stops and removes the stub unit and ~/c06-lab03
bash check.sh --cleaned
```

## Stretch goals

- Add `--verbose` that prints each check's result to stderr.
- Report the response time from `--write-out '%{time_total}'` in the OK line, and make "slower than 1 s" a degraded state.
- Wrap it in a systemd timer (C06-L18 covers timers) and log the result with `logger` (C06-L08).
