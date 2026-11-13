# C05-LAB09: Service health wrapper

## Objective

Build `svc_health.py`, a command that tells an on-call engineer in one line per unit whether systemd services are healthy: active state, restart count, failed runs in the last hour (read from `journalctl` JSON output) and the TCP ports the unit's main process listens on. Every command it runs has a timeout, and its exit code tells monitoring what it found.

**Success:** stopping a test unit changes the report and the exit code, and a hanging command is killed after the timeout.

## Environment and cost

- Ubuntu 24.04 with systemd: a VM (for example `ubu1` from C02), a native install, or WSL2 with systemd enabled (`[boot] systemd=true` in `/etc/wsl.conf`). Containers usually have no systemd and do not work.
- `sudo` rights (setup installs two demo units). Free. About 60 minutes.
- Uses port 8091 on 127.0.0.1. Work directory `~/c05-lab09`.

## Prerequisites

C05-L09 (this lesson), C05-L08 (exceptions), C02-L11 (systemd units) and C02-L12 (journald).

## Tools and versions

Python 3.12 (Ubuntu 24.04's `python3`; standard library only), systemd 255, iproute2 (`ss`).

## What you will build

```text
$ python3 svc_health.py c05-demo-web c05-demo-flaky
OK   c05-demo-web               active/running     restarts=0 failed_1h=0 ports=8091
FAIL c05-demo-flaky             activating/auto-restart restarts=7 failed_1h=8 ports=-
$ echo $?
1
```

Exit codes: **0** all units healthy, **1** at least one unhealthy, **2** usage error, **3** a command failed or timed out. Your restart and failure counts will differ - they grow while the flaky unit keeps failing.

## Steps

### 1. Set up

```bash
cd ~/path/to/labs/LAB09_Service_Health_Wrapper
bash setup.sh
```

```text
Python 3.12.3
active
Ready: edit /home/learner/c05-lab09/svc_health.py
```

`setup.sh` installs `c05-demo-web.service` (a small web server on 127.0.0.1:8091, running as your user) and `c05-demo-flaky.service` (runs `/bin/false`, so it fails and systemd restarts it every 3 seconds), then copies a starter `svc_health.py` with the argument parsing already written.

### 2. Look at the data by hand first

```bash
systemctl show c05-demo-web --property=ActiveState,SubState,MainPID,NRestarts
journalctl --unit c05-demo-flaky --since -1h --output=json --no-pager | head -n 1
ss --tcp --listening --numeric --processes --no-header
```

`systemctl show` prints `key=value` lines. `journalctl --output=json` prints one JSON object per line; look for the `MESSAGE` field containing `Failed with result 'exit-code'`. `ss` prints one listening socket per line; the fourth column is the local address and the last column contains `pid=NNNN` for processes you own. If `journalctl` shows nothing, add yourself to the `adm` group (`sudo usermod -aG adm "$USER"`, then log in again).

### 3. Write the command helper

Add a function `run(args, timeout)` that calls `subprocess.run(args, capture_output=True, text=True, timeout=timeout, check=True)` and returns stdout. Catch `FileNotFoundError`, `CalledProcessError` and `TimeoutExpired` and raise one exception class of your own (for example `ToolError`) with a message that names the command - "ss: no answer after 2s, killed". **Why:** every caller now handles one exception type, and the timeout applies to every command.

### 4. Collect the three facts

- `unit_state(unit)`: parse `systemctl show` into a dict; convert `MainPID` and `NRestarts` to `int`.
- `failed_runs(unit)`: run `journalctl --unit UNIT --since -1h --output=json --no-pager --quiet`, `json.loads` each non-empty line, count messages containing `Failed with result`. `MESSAGE` can be a list of bytes for binary messages; skip anything that is not a `str`.
- `listening_ports(pid)`: return `[]` when the PID is 0 (unit not running); otherwise split each `ss` line, keep lines containing `pid=<pid>,` and take the port after the last `:` of the fourth field (`[::]:22` works too).

### 5. Report and exit

Build one dict per unit (`unit`, `active_state`, `sub_state`, `n_restarts`, `failed_last_hour`, `ports`, `healthy`, `errors`). A unit is healthy when `active_state == "active"` and no command failed. With `--json`, print the list with `json.dumps(..., indent=2)`; otherwise one line per unit and errors on stderr. Return 3 if any command failed, else 1 if any unit is unhealthy, else 0.

```bash
python3 ~/c05-lab09/svc_health.py c05-demo-web; echo "exit=$?"
sudo systemctl stop c05-demo-web
python3 ~/c05-lab09/svc_health.py c05-demo-web; echo "exit=$?"
sudo systemctl start c05-demo-web
```

```text
OK   c05-demo-web               active/running     restarts=0 failed_1h=0 ports=8091
exit=0
FAIL c05-demo-web               inactive/dead      restarts=0 failed_1h=0 ports=-
exit=1
```

### 6. Prove the timeout

Make a fake `ss` that never answers and put it first on `PATH` for one run:

```bash
mkdir -p /tmp/fakebin && printf '#!/bin/sh\nexec sleep 30\n' > /tmp/fakebin/ss && chmod +x /tmp/fakebin/ss
time PATH=/tmp/fakebin:$PATH python3 ~/c05-lab09/svc_health.py --timeout 2 c05-demo-web; echo "exit=$?"
```

```text
FAIL c05-demo-web               active/running     restarts=0 failed_1h=0 ports=-
     error: ss: no answer after 2.0s, killed

real    0m2.1s
exit=3
```

## Validation

```bash
bash check.sh
```

`check.sh` checks: exit 0 and valid `--json` output for the running unit with `active_state` `active` and port 8091; exit 1 for the flaky unit; exit 1 and `inactive` after stopping `c05-demo-web` (it restarts the unit afterwards); that a hanging `ss` is stopped in under 10 seconds with exit 3 and the timeout mentioned; and that the script does not use `shell=True`.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `failed_1h=0` although the flaky unit fails | Journal not readable by your user | Join the `adm` group or run with `sudo` |
| `ports=-` for the running web unit | `ss` shows `pid=` only for your own processes; unit runs as another user | Re-run `setup.sh` (it sets `User=` to you) or run with `sudo` |
| `ValueError: not enough values to unpack` | A `systemctl show` line without `=` | Only split lines that contain `=` |
| Run takes 30 s in step 6 | No `timeout=` passed to `subprocess.run` | Pass the `--timeout` value to every call |
| `System has not been booted with systemd` | WSL2 without systemd, or a container | Enable systemd in WSL2 or use a VM |

## Cleanup

```bash
bash cleanup.sh
bash check.sh --cleaned
```

Stops and removes both demo units and deletes `~/c05-lab09`.

## Stretch goals

- Add a disk check with `shutil.disk_usage` for a list of mount points and a `--max-disk 90` threshold.
- Add `--since 15min` and pass it to `journalctl` safely (it is a single argument in the list).
- Run the three commands for many units in parallel with `concurrent.futures.ThreadPoolExecutor` and compare the run time for 20 units.
