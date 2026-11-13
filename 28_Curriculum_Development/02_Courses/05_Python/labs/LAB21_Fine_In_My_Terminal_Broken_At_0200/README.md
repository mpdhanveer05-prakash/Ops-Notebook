# C05-LAB21 Fine in my terminal, broken at 02:00

> Lesson: [C05-L21 Running automation unattended and safely](../../lessons/L21_Running_Automation_Unattended_And_Safely.md) · Tier: `local-vm` · Cost: free · About 90 minutes · Status: draft

## Objective

A nightly report job for Brewbase runs from a systemd timer and fails every night, although `python nightly_report.py` works in a terminal. Find and fix every fault with `systemctl status`, `journalctl` and `systemd-run`, then make the job safe to run unattended: a single-instance lock and a `--dry-run` switch. Success: `systemctl start brewops-report.service` exits 0, the timer's next run is listed, the secret is readable only by the service user, and two overlapping runs do not both execute.

## Environment and cost

An Ubuntu 24.04 machine with **systemd and root access**: a VM, a bare-metal install or a cloud-init VM (not a plain container, and not WSL2 unless systemd is enabled in `/etc/wsl.conf`). Free. No internet is needed: the job uses only the standard library, and `setup.sh` builds its virtual environment with `python3 -m venv` (`sudo apt install python3-venv` if `ensurepip` is missing). The token in this lab is an obvious fake; never reuse this pattern with a real secret in a world-readable place.

## Prerequisites

C05-L21 read; C05-L08 (exceptions and logging) and C05-L17 (virtual environments); the systemd basics from C02 (`systemctl`, `journalctl`).

## Tools and versions

| Tool | Version | Notes |
|---|---|---|
| Ubuntu | 24.04 LTS | systemd 255 |
| Python | 3.12 (the Ubuntu 24.04 system interpreter) or newer | standard library only |
| systemd | 255 or newer | `systemd-run`, timers, `EnvironmentFile=` |

## What you will build (sketch)

```text
/opt/brewops/
  bin/nightly_report.py     the job (you add the lock and --dry-run)
  data/access.log           input, 200 lines
  venv/                     the interpreter that has brewjob_lib installed
/etc/brewops/{token,report.env}     secret (0600) and plain settings
/etc/systemd/system/brewops-report.{service,timer}
/var/lib/brewops/report.json        output (StateDirectory)
```

## Steps

### Step 1: set up and watch it fail

```bash
cd ~/c05-labs/LAB21_Fine_In_My_Terminal_Broken_At_0200
sudo bash setup.sh
sudo systemctl start brewops-report.service
systemctl status brewops-report.service --no-pager
```

```text
Result: exit-code
Process: ... ExecStart=/usr/bin/python3 /opt/brewops/bin/nightly_report.py (code=exited, status=1/FAILURE)
```

Now run it "by hand" the way you always do, as yourself from the job directory, using the venv:

```bash
cd /opt/brewops && sudo -u brewops env BREWOPS_API_URL=http://127.0.0.1:3000 venv/bin/python bin/nightly_report.py
```

It still fails (the secret), but differently from the service. That mismatch is the lesson: the scheduler differs from your terminal in **interpreter, working directory, environment, user and permissions**.

### Step 2: read the journal, one fault at a time

```bash
journalctl -u brewops-report.service -n 20 --no-pager
```

Fault 1, expected message: `ModuleNotFoundError: No module named 'brewjob_lib'`. Prove which interpreter the unit uses with `systemctl cat brewops-report.service`, then compare `/usr/bin/python3 -c "import brewjob_lib"` with `/opt/brewops/venv/bin/python -c "import brewjob_lib"`. Fix: `ExecStart=/opt/brewops/venv/bin/python /opt/brewops/bin/nightly_report.py`.

Edit the unit with `sudo systemctl edit --full brewops-report.service` (or edit `/etc/systemd/system/brewops-report.service` and run `sudo systemctl daemon-reload`). Start again and read the next error.

Fault 2, expected: `FileNotFoundError: [Errno 2] No such file or directory: 'data/access.log'`. The job opens a relative path and a service starts in `/`. Fix in the unit: `WorkingDirectory=/opt/brewops`. (The better long-term fix is in the script: resolve paths from `__file__`; the reference solution does both.)

Fault 3, expected: `KeyError: 'BREWOPS_API_URL'`. `/etc/brewops/report.env` exists but the unit never loads it. Fix: `EnvironmentFile=/etc/brewops/report.env`. Check what the service sees with `systemd-run --wait --pipe -p User=brewops -p EnvironmentFile=/etc/brewops/report.env /usr/bin/env`.

Fault 4, expected: `PermissionError: [Errno 13] Permission denied: '/etc/brewops/token'`. The file is `root:root 0600` and the job runs as `brewops`. Fix without loosening the mode to world-readable: `sudo chown brewops:brewops /etc/brewops/token` (keep `0600`). Confirm with `ls -l /etc/brewops/token` and `sudo -u brewops cat /etc/brewops/token >/dev/null`.

After each fix, `sudo systemctl start brewops-report.service` and re-read the journal. When it succeeds:

```bash
cat /var/lib/brewops/report.json
```

```text
{
  "requests": 200,
  "errors_5xx": 2,
  "error_rate_pct": 1.0,
  "malformed": 1,
  "api": "http://127.0.0.1:3000",
  "token_length": 37
}
```

### Step 3: make the job safe

Edit `/opt/brewops/bin/nightly_report.py` (the starter ignores `--dry-run` and has no lock):

1. `--dry-run`: print what would be written and write nothing.
2. A **single-instance lock** with `fcntl.flock(fd, LOCK_EX | LOCK_NB)` on `BREWOPS_LOCK` (default `/run/brewops/nightly.lock`); if the lock is held, print a message to stderr and exit **75**.
3. Replace the relative `data/access.log` with a path built from `Path(__file__).resolve()`.
4. Optional: refuse a token file whose mode allows group or other access.

Test overlap yourself, as the service user, with a private lock and output directory:

```bash
export T=$(mktemp -d); sudo chown brewops "$T"
run() { (cd /opt/brewops && sudo -u brewops env BREWOPS_API_URL=http://127.0.0.1:3000 BREWOPS_REPORT_DIR="$T" BREWOPS_LOCK="$T/lock" venv/bin/python bin/nightly_report.py "$@"); }
run --hold 5 &
sleep 1; run; echo "second run exit: $?"
wait
```

```text
nightly_report: another run holds /tmp/tmp.XXXXXXXXXX/lock; exiting without doing anything
second run exit: 75
report written: 200 requests, 1.0% 5xx
```

### Step 4: enable the timer

```bash
sudo systemctl enable --now brewops-report.timer
systemctl list-timers brewops-report.timer --no-pager
sudo systemd-analyze calendar '*-*-* 02:00:00'
```

```text
NEXT                        LEFT      LAST PASSED UNIT                 ACTIVATES
Sat 2026-11-14 02:03:41 UTC 14h left  -    -      brewops-report.timer brewops-report.service
```

The next run is 02:00 plus a random delay of up to five minutes (`RandomizedDelaySec=5min`), so your time differs.

### Step 5: add the limits and write the runbook entry

Add `TimeoutStartSec=120`, `MemoryMax=256M` and `Nice=10` to `[Service]`, run `sudo systemctl daemon-reload`, and start the service once more. Then write five lines in `~/brewops-runbook.md`: how to see the last run's output (`journalctl -u brewops-report.service -n 50`), how to run the job by hand the way the service does (`systemd-run`), what each exit code means (0, 1, 2, 75), who to tell, and what is safe to try first (`--dry-run`).

## Validation

```bash
sudo bash ~/c05-labs/LAB21_Fine_In_My_Terminal_Broken_At_0200/check.sh
```

```text
PASS systemctl start brewops-report.service exited 0
PASS service Result=success
PASS report.json exists and is valid JSON
PASS ExecStart uses the venv interpreter
PASS WorkingDirectory is set
PASS EnvironmentFile is set
PASS token file mode is 600
PASS user brewops can read the token file
PASS timer is enabled
PASS timer has a next run: ...
PASS --dry-run exits 0 and writes no report
PASS second overlapping run was refused with exit 75
PASS exactly one of two overlapping runs executed
```

Straight after `setup.sh`, `check.sh` fails (this is a broken-start lab). The overlap test needs your script to implement the lock; the check runs it directly as `brewops` with a private lock path.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `Unit ... not found` after editing | forgot `daemon-reload`, or edited a copy outside `/etc/systemd/system` | `sudo systemctl daemon-reload` |
| Unit still shows the old `ExecStart` | `systemctl cat` shows drop-ins too; an override file wins | `systemctl cat`, then edit the file it names |
| `status=217/USER` | the `brewops` user does not exist | rerun `setup.sh` |
| `status=200/CHDIR` | `WorkingDirectory=` path missing | create it or correct the path |
| `status=203/EXEC` | `ExecStart` path wrong or not executable | `ls -l` the interpreter and script |
| Second run does not exit 75 | lock path differs between runs, or the file descriptor was closed early | use one `BREWOPS_LOCK`, keep `fd` open until exit |
| `check.sh` says timer has no next run | timer enabled but not started | `sudo systemctl start brewops-report.timer` |
| `python3 -m venv` fails | `python3-venv` missing | `sudo apt install python3-venv` |

## Cleanup

```bash
sudo bash ~/c05-labs/LAB21_Fine_In_My_Terminal_Broken_At_0200/cleanup.sh
sudo bash ~/c05-labs/LAB21_Fine_In_My_Terminal_Broken_At_0200/check.sh --cleaned
```

## Stretch goals

- Convert the secret to a systemd credential: `LoadCredential=token:/etc/brewops/token` and read `$CREDENTIALS_DIRECTORY/token` in the script.
- Add `OnFailure=brewops-alert@%n.service` that writes a line to the journal at priority `err`, and trigger it with a failing run.
- Run the same script from a user crontab with `flock -n` and compare what cron does **not** give you (journal, `Persistent=`, resource limits).
