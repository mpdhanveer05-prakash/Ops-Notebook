---
id: C05-L21
course: C05
module: C05-M6
title: Running automation unattended and safely
level: intermediate
type: hands-on
estimated_minutes: 150
prerequisites: [C05-L20]
environment: local-vm
cost: "Free"
tools: ["Ubuntu 24.04 LTS VM with systemd 255 (root access)", "Python 3.12 or newer (examples recorded with CPython 3.13.17)", "systemctl, journalctl, systemd-run, systemd-analyze (bundled with systemd)", "cron (for the comparison)"]
diagrams: []
labs: [C05-LAB21]
browser: null
deprecations: []
status: draft
last_reviewed: 2026-11-13
validated_on: null
---

# Running automation unattended and safely

## 1. Lesson introduction

Every automation script has two lives. In the first you run it: you are logged in, your shell has your `PATH`, your virtual environment is active, your current directory is the project, your secrets are in your environment, and you are watching the output. If something looks wrong you press Ctrl+C. In the second life a scheduler runs it at 02:00 while you sleep, and **none of those things is true**.

The classic incident goes like this. You write `brewctl` reports, run them by hand, and they are perfect. You add a line to a scheduler. For a week nobody notices that the reports have stopped, because a scheduled job that fails produces no visible symptom: the report that should have arrived simply does not, and the one person who would notice is asleep. When it is finally investigated, the cause is something dull: the scheduler started a different Python, in a different directory, without the variable that holds the API token, as a user who cannot read the file where the token is kept.

A second class of incident is worse. The job *does* run, but twice: the 02:00 run was slow, the next one started before it finished, and two copies cancelled the same orders and wrote the same file. Or it ran once, crashed halfway, and the retry did the first half again and sent customers two refund emails.

This lesson teaches the habits that make unattended automation boring:

- **Idempotent** operations (running them again changes nothing that is already right), **dry-run** switches and **locks**, so a job is safe to re-run and cannot overlap itself.
- Running a Python tool from **systemd** (service and timer units) or cron with an explicit interpreter, working directory and environment.
- Handling **secrets** with file permissions or systemd credentials instead of code.
- Making failures **loud**: exit codes, the journal, timeouts and limits.
- Writing the **runbook** entry that the on-call engineer reads at 02:00.

**The problem this lesson solves:** automation that works under your hands but fails, silently or dangerously, when a scheduler runs it with a different interpreter, directory, environment and user, or runs it twice.

## 2. Prerequisites

- Exceptions, logging and exit codes: C05-L08 and C05-L09 (`sys.exit`, `subprocess.run(timeout=...)`).
- Paths and files: C05-L06. `brewctl`: C05-L15. Virtual environments and where Python finds packages: C05-L17 (diagram C05-D06 shows how the interpreter chooses `sys.path`).
- Concurrency ideas from C05-L19: threads and processes, and why shared state needs care.
- Linux: `systemctl status`, `journalctl`, file owners and modes (`chmod 600`) from C02. Timers are covered in depth in C06 (Bash scripting); here you need only enough to schedule a Python tool.

**Self-check:**
1. What does `chmod 600 file` allow, and for whom?
2. What does an exit code of `0` mean, and what does any other value mean to a caller?
3. If you run `python tool.py` from a different directory than the one the script lives in, what does the path `data/access.log` refer to?

## 3. Learning objectives

After this lesson you will be able to:

1. **Make** automation idempotent, re-runnable and safe, using dry-run modes and file locking.
2. **Run** a Python tool from a systemd timer or cron with the right interpreter, environment and working directory.
3. **Handle** secrets for unattended jobs with files of the right permissions or a secrets mechanism instead of code.
4. **Diagnose** a job that works interactively but fails when scheduled.

## 4. Conceptual explanation

### 4.1 Idempotency and convergence

An operation is **idempotent** when doing it once and doing it many times leave the system in the same state. `mkdir -p /srv/reports` is idempotent; `echo "max_connections=200" >> app.conf` is not, because every run adds another copy of the line. Automation should be written as a description of the **desired state** ("this line is present, this directory exists, this order is cancelled") with the code doing only the missing part. Such a job **converges**: no matter where it starts, running it moves the system toward the desired state, and once there it does nothing.

Why this matters unattended: you will re-run jobs. A scheduler retries a failed run, a human re-runs it after fixing something, a laptop wakes from sleep and a `Persistent=true` timer fires the missed run. If re-running is harmless, none of these is an incident. Here is the difference in Python (verified output, CPython 3.13):

```python
def append_line_bad(path, line):
    with open(path, "a", encoding="utf-8") as fh:
        fh.write(line + "\n")

def ensure_line(path, line):
    path = Path(path)
    existing = path.read_text(encoding="utf-8").splitlines() if path.exists() else []
    if line in existing:
        return False                    # already right: do nothing
    with path.open("a", encoding="utf-8") as fh:
        fh.write(line + "\n")
    return True                         # changed something
```

Running each three times on the same line:

```text
ensure_line changed: True
ensure_line changed: False
ensure_line changed: False
3 copies in bad.conf; 1 in good.conf
```

Returning "did I change anything?" is a useful habit: the job can report "0 changes" on a normal night, and a non-zero count is news. Other idempotent building blocks:

| Non-idempotent | Idempotent version |
|---|---|
| `os.mkdir(d)` (raises `FileExistsError` the second time) | `Path(d).mkdir(parents=True, exist_ok=True)` |
| append a line | check, then add (above), or rewrite the whole file atomically |
| "send email" per run | record what was sent (a state file or the order ID) and skip if present (C05-L14: idempotent processing of redelivered events) |
| "cancel order 1003" blindly | read its status; do nothing if it is already `CANCELLED` (an API's `409` is the API telling you this) |
| write a report file in place | write a temporary file in the same directory, then `os.replace()` it over the target: readers see the old file or the new one, never half of one |

The last row is the **atomic write** pattern, and the lab's helper `atomic_write` does it: `tempfile.mkstemp(dir=...)`, write, `flush()`, `os.fsync()`, then `os.replace()`. `os.replace` is atomic on POSIX file systems when both paths are on the same file system, which is why the temporary file lives in the target directory.

### 4.2 Check-then-act races

Checking a condition and then acting on it is two steps, and the world can change between them. This is a **race condition** (specifically *time-of-check to time-of-use*, TOCTOU):

```python
if not marker.exists():        # check
    marker.write_text("pid")   # act: another process may have written it in between
```

If two copies of a job run at the same moment, both can pass the check before either acts, and both proceed. The fix is to make check-and-act **one atomic operation** that the operating system arbitrates:

```python
try:
    with open(marker, "x") as fh:     # "x" = create, and fail if it already exists: one indivisible step
        fh.write("pid\n")
except FileExistsError:
    print("someone else is first")
```

```text
attempt 1: created the marker, I am first
attempt 2: marker exists, someone else is first
```

Exclusive creation answers "who is first?" correctly, but a marker file has a weakness for unattended jobs: if the first process is killed, the marker stays forever and every later run refuses to start (a **stale lock**). The better tool is a lock the kernel releases automatically, covered next.

### 4.3 Single-instance jobs with file locks

On Linux and macOS, `fcntl.flock(fd, operation)` places an **advisory lock** on an open file. "Advisory" means it only works if every process that cares asks for the lock; the kernel does not stop anyone else from reading or writing the file. The two flags you need:

- `fcntl.LOCK_EX`: exclusive lock (one holder).
- `fcntl.LOCK_NB`: non-blocking. Without it the call waits until the lock is free; with it, a held lock raises `BlockingIOError` immediately.

```python
import fcntl, os, sys

def acquire_lock(path):
    fd = os.open(path, os.O_RDWR | os.O_CREAT, 0o600)
    try:
        fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except BlockingIOError:
        os.close(fd)
        return None
    return fd            # keep this open for the life of the job

lock_fd = acquire_lock("/run/brewops/nightly.lock")
if lock_fd is None:
    print("another run holds the lock; exiting", file=sys.stderr)
    sys.exit(75)
```

The crucial property: **the kernel drops the lock when the process exits, however it exits**: normal return, exception, `kill -9`, power cut after reboot. There is no stale lock to clean up, which is why a lock beats a marker or PID file. Three details people get wrong:

1. **Keep the file descriptor open.** If you let the variable go out of scope and Python closes the file, the lock is gone. Keep `lock_fd` in a variable that lives until the end of `main()`.
2. **Lock a file in a directory both runs can write**, such as `/run/<name>/` (created by systemd's `RuntimeDirectory=`) or `/var/lock`. A lock under `/tmp` can be spoofed or deleted by other users on a shared machine.
3. **Exit with a distinct code.** `75` is `EX_TEMPFAIL` from `sysexits.h`: "temporary failure, try again". The lab uses it so "skipped because another run was active" is distinguishable from "failed".

`fcntl` exists only on Unix-like systems. On Windows the standard library has `msvcrt.locking`; cross-platform code uses a library such as `filelock`. Operations tooling runs on Linux, so this lesson uses `fcntl`.

Locks and systemd cooperate: a `Type=oneshot` service unit is never started twice at the same time by its own timer, because starting a unit that is still running does not create a second copy. But the same script can still be started by hand, by cron, or by a second unit, so the lock inside the script is the guard that works regardless of who starts it.

### 4.4 Dry-run: look before you leap

A **dry-run** mode makes the job report what it *would* do and change nothing. It is the cheapest safety feature there is, and the on-call engineer's first question about any job is "can I run it with `--dry-run`?". Rules for a trustworthy dry-run:

- It runs the **same code path** as the real run up to the moment of the change. A separate "preview" code path drifts and lies.
- Every side effect (writing files, calling an API with `POST`/`DELETE`, sending alerts, `subprocess` calls that change things) goes through **one place** that checks the flag.
- Reading is allowed, because a dry-run that cannot read is not informative.
- The output says plainly that it was a dry-run and lists the intended actions.

```python
def apply(action, dry_run):
    if dry_run:
        print(f"dry run: would {action.describe()}")
        return
    action.run()
```

Make the *safe* behaviour the default where a mistake is expensive: a destructive tool can require `--apply` and dry-run otherwise. Brewbase's `brewctl orders cancel` could print what it would cancel unless given `--yes`.

### 4.5 Why the scheduler is not your terminal

When you run a tool by hand, five things are quietly supplied by your login session. A scheduler supplies different ones:

| | Your terminal | cron | systemd service |
|---|---|---|---|
| **Interpreter** | whatever `python3` resolves to on *your* `PATH`; a venv if activated | `python3` resolves on cron's tiny `PATH` (typically `/usr/bin:/bin`), never your venv | whatever `ExecStart=` names; a bare `python3` is looked up in systemd's default `PATH` |
| **Working directory** | where you `cd`'d | the user's home directory | `/` unless `WorkingDirectory=` is set |
| **Environment** | everything from your profile, `export`s and `.env` files | `HOME`, `LOGNAME`, `SHELL` and a short `PATH`: nothing else | almost nothing: a default `PATH`, plus what `Environment=` and `EnvironmentFile=` add |
| **User** | you | the crontab's owner | root, unless `User=` is set (use `User=`) |
| **Output** | your screen | mailed to the owner if the machine has a mail system, otherwise lost | the **journal** (`journalctl -u name`) |

None of this is a bug; it is a clean room. The right response is not to fight the clean room but to **state everything the job needs explicitly**: the full path to the interpreter, the working directory (or, better, paths computed inside the script from `Path(__file__).resolve()`), each environment variable, and the user. A job that declares its needs works the same everywhere.

Two further systemd details that surprise people. `ExecStart=` is **not run through a shell**: there are no pipes, no `~`, no `*` globbing, no `&&`, and `$NAME` is substituted by systemd itself, not by a shell. If you need shell features, write them in the Python script or call `/bin/sh -c '...'` explicitly. And a `%` in a unit file starts a specifier (`%n`, `%h`), so a literal percent sign must be written `%%`. (The same trap exists in crontab, where an unescaped `%` in the command line is turned into a newline.)

### 4.6 Python from systemd: service and timer units

systemd splits scheduling in two units. The **service** unit describes *what* runs; the **timer** unit describes *when*. A timer named `brewops-report.timer` starts the service `brewops-report.service` by matching name. This is the working unit pair that the lab builds. Service:

```ini
# /etc/systemd/system/brewops-report.service
[Unit]
Description=Brewbase nightly report

[Service]
Type=oneshot
User=brewops
WorkingDirectory=/opt/brewops
EnvironmentFile=/etc/brewops/report.env
ExecStart=/opt/brewops/venv/bin/python /opt/brewops/bin/nightly_report.py
StateDirectory=brewops
RuntimeDirectory=brewops
TimeoutStartSec=120
MemoryMax=256M
Nice=10
```

The lines that matter:

- `Type=oneshot`: the service is "running" until the process exits, and its exit code decides whether the unit ended `success` or `failed`. It is the right type for jobs that do work and finish.
- `User=brewops`: run as a dedicated unprivileged account, not root. A bug in a report generator should not be able to modify system files.
- `ExecStart=/opt/brewops/venv/bin/python /opt/brewops/bin/nightly_report.py`: **absolute paths, and the venv's own interpreter.** Calling `venv/bin/python` directly is equivalent to activating the environment: Python finds `pyvenv.cfg` beside it and sets `sys.path` to that venv's `site-packages` (see diagram C05-D06 in C05-L17). You never need `source activate` in a unit file, and you must not rely on it.
- `WorkingDirectory=/opt/brewops` and `EnvironmentFile=...`: directory and variables, declared.
- `StateDirectory=brewops` creates `/var/lib/brewops` owned by the service user; `RuntimeDirectory=brewops` creates `/run/brewops` (a good home for the lock file), removed when the service stops. Both save you writing `mkdir` and `chown` in a setup script.
- `TimeoutStartSec=`, `MemoryMax=`, `Nice=`: limits, described in section 4.9.

The timer:

```ini
# /etc/systemd/system/brewops-report.timer
[Unit]
Description=Run the Brewbase nightly report at 02:00

[Timer]
OnCalendar=*-*-* 02:00:00
Persistent=true
RandomizedDelaySec=5min

[Install]
WantedBy=timers.target
```

`OnCalendar=*-*-* 02:00:00` means every day at 02:00 in the machine's time zone (add `UTC` to the expression to pin it, e.g. `*-*-* 02:00:00 UTC`). Check how systemd reads any expression with `systemd-analyze calendar`. `Persistent=true` records when the timer last fired; if the machine was off at 02:00, the missed run happens at the next boot (which is one more reason the job must be idempotent). `RandomizedDelaySec=5min` spreads a fleet's jobs over five minutes so that a hundred servers do not hit the same API in the same second.

Enable and inspect the **timer**, not the service (the service has no `[Install]` section because nothing should start it at boot):

```bash
sudo systemctl daemon-reload                      # after creating or editing any unit file
sudo systemctl enable --now brewops-report.timer
systemctl list-timers brewops-report.timer --no-pager
sudo systemctl start brewops-report.service       # run it now, exactly as the timer would
systemctl status brewops-report.service --no-pager
```

```text
NEXT                        LEFT      LAST PASSED UNIT                 ACTIVATES
Sat 2026-11-14 02:03:41 UTC 14h left  -    -      brewops-report.timer brewops-report.service
```

`systemctl start` on a `oneshot` service waits for the run to finish and returns the job's result, which is why `systemctl start x && echo fine` is a faithful test of the scheduled run. (The output above shows the shape of the answer. The times differ on every machine, and this table could not be run on the authoring machine, which has no systemd: see the verification note in section 7.)

**cron** remains common, so know what you give up. A crontab line such as `0 2 * * * /opt/brewops/venv/bin/python /opt/brewops/bin/nightly_report.py >> /var/log/brewops.log 2>&1` also works with the same absolute-path discipline. But cron has no journal integration, no `Persistent=` catch-up of missed runs (anacron is a separate tool), no resource limits, no dependency ordering and no status you can query; a failed job is visible only if you captured its output and someone reads it. Choose systemd timers on systemd machines unless a platform forces cron; C06 compares them in depth.

### 4.7 Logging to the journal and exit codes that alert

A systemd service's standard output and standard error go to the **journal** automatically. You do not open a log file; you print or log to stderr and read it with:

```bash
journalctl -u brewops-report.service -n 50 --no-pager      # last 50 lines
journalctl -u brewops-report.service --since "02:00" -p err # errors since 02:00
```

Two Python details make journal output reliable:

1. **Buffering.** Python buffers standard output when it is not a terminal, so lines may appear late or be lost if the process is killed. Set `Environment=PYTHONUNBUFFERED=1` in the unit, or log to stderr with the `logging` module (stderr is line-buffered, so each log line is written as it is produced).
2. **Priorities.** The journal can filter by priority (`-p err`). A line that starts with `<3>` is stored at priority 3 (error), `<4>` warning, `<6>` info, `<7>` debug. A tiny `logging.Formatter` adds the prefix (verified output):

```python
SYSLOG = {logging.DEBUG: 7, logging.INFO: 6, logging.WARNING: 4, logging.ERROR: 3, logging.CRITICAL: 2}

class JournalFormatter(logging.Formatter):
    def format(self, record):
        return "<%d>%s" % (SYSLOG[record.levelno], super().format(record))
```

```text
<6>brewops-report: report written
<3>brewops-report: cannot read /etc/brewops/token
```

(When you run the script in a terminal the prefixes are visible noise; only add the formatter when running under systemd, for example when `os.environ.get("INVOCATION_ID")` is set. systemd sets `INVOCATION_ID` for every service it starts.)

**Exit codes are the alarm.** The scheduler cannot read your logs; it reads one integer. `0` is success, anything else marks the unit `failed`, which monitoring can see (`systemctl --failed`, `systemctl is-failed unit`, `OnFailure=` to start an alert unit). So the rule from C05-L09 and C05-L15 applies with higher stakes: a job that catches an exception, prints it and exits 0 is the "script that always says OK" of C05-LAB08, now with nobody watching. Choose a small documented set of codes (the lab uses 0 ok, 1 findings, 2 configuration, 75 skipped because another run is active). If "skipped because another run is active" is normal rather than alarming, tell systemd with `SuccessExitStatus=75`.

### 4.8 Secrets for unattended jobs

An unattended job needs credentials (an API token, a webhook URL) and there is nobody to type them. The rules, in order of importance:

1. **Never in the code, the repository, the command line or the logs.** Command-line arguments are visible to every user in `ps`; a log line is copied to places you do not control. Log that a token *was loaded* (or its length), never its value.
2. **Load from the environment or a file, supplied by the deployment.** The code reads `os.environ["BREWOPS_TOKEN"]` or a file path; how the value gets there is the deployment's concern.
3. **Restrict the file.** A secrets file should be owned by the account that needs it and mode `0600` (or `0640` with a group), never world-readable. Your code can refuse a loose file, as the lab's script does:

```python
mode = path.stat().st_mode & 0o777
if mode & 0o077:                       # any permission bit for group or others
    raise PermissionError(f"{path} is mode {mode:o}; group and others must have no access (chmod 600)")
```

Which file readers matter depends on who reads. `EnvironmentFile=/etc/brewops/report.env` is read by **systemd itself (as root)** before it drops to `User=`, so that file can be `root:root 0600` and still work; the variables then exist in the job's environment. A file your *script* opens runs as the service user, so it must be readable by that user (`chown brewops: file; chmod 600 file`). Mixing the two up is the lab's fourth fault.

The environment is convenient but not private: any process of the same user and root can read `/proc/<pid>/environ`, child processes inherit it, and crash reporters may dump it. A tighter option is a systemd **credential**: `LoadCredential=token:/etc/brewops/token` makes systemd copy the file into a private, in-memory directory for that service and set `$CREDENTIALS_DIRECTORY`; the script reads `Path(os.environ["CREDENTIALS_DIRECTORY"]) / "token"`. (Credentials arrived in systemd 250; Ubuntu 24.04 has 255.) On a developer workstation the **keyring** library can store a secret in the desktop's keychain (`keyring.get_password("brewops", "api")`), but servers usually have no keyring service, so it suits interactive tools rather than timers.

Real secrets managers (HashiCorp Vault, cloud secret stores, Kubernetes secrets) rotate credentials, audit access and issue short-lived tokens. Those are the subject of C21; until then, files with correct ownership and mode are the minimum acceptable practice. The lab's token is an obvious fake for that reason.

### 4.9 Timeouts and resource limits

A job that hangs is worse than one that fails, because a hung run holds the lock and blocks tomorrow's run too. Put a limit at every layer:

| Layer | Setting |
|---|---|
| Network call | `requests.get(url, timeout=5)` (a number or a `(connect, read)` pair; the default is *no timeout*) |
| Child process | `subprocess.run(cmd, timeout=30)`, then handle `subprocess.TimeoutExpired` |
| Whole job | `TimeoutStartSec=120` in the unit (systemd kills a `oneshot` that runs longer); `RuntimeMaxSec=` for services |
| Memory and CPU | `MemoryMax=256M`, `CPUQuota=50%`, `Nice=10` so the report cannot starve the application on the same host |

Choose limits from measurement: run the job a few times, note the longest, and set the limit at a small multiple. A timeout that fires is a failure that alerts, which is exactly what you want from a hang.

### 4.10 Runbooks: what the on-call engineer needs at 02:00

A **runbook** is the short document that turns "the report job failed" into a series of steps for someone who did not write it and is half asleep. Each automated job gets an entry, kept beside the code (in `README.md`), with:

- **What it does** and what depends on it, in two sentences.
- **How to see what happened:** the exact `journalctl` command.
- **What each exit code means,** and which codes are not emergencies.
- **How to run it by hand exactly as the scheduler does** (`systemd-run`, below), and **how to dry-run** it.
- **What is safe to try first,** and what is not (for example "never delete the lock file; it is released automatically").
- **Who to tell** and what to attach.

If the only knowledge about a job is in its author's head, the job is a liability.

## 5. Architecture and working principles

Follow one scheduled run from the clock to the journal. Knowing the order tells you where each of the faults in this lesson comes from.

1. **The timer elapses.** systemd's manager (PID 1) notices that `brewops-report.timer` is due (after `RandomizedDelaySec`) and enqueues a *start job* for `brewops-report.service`. If that service is already running, no second copy is started.
2. **systemd prepares the process.** Before your Python exists, systemd creates a control group (the unit's `MemoryMax=` and `CPUQuota=` attach here), creates `StateDirectory=` and `RuntimeDirectory=`, **reads `EnvironmentFile=` as root**, switches to `User=`, changes to `WorkingDirectory=`, and builds the environment (default `PATH` plus `Environment=` and the file's variables). Faults in *this* step produce messages such as `status=217/USER` (no such user), `status=200/CHDIR` (bad working directory) or `status=203/EXEC` (the `ExecStart` program cannot be executed). Python never ran.
3. **Python starts.** The interpreter named in `ExecStart=` runs your script. If it is the system Python, your venv's packages are invisible: `ModuleNotFoundError` (fault: wrong interpreter). Relative paths resolve against `WorkingDirectory=` (fault: `FileNotFoundError` for `data/access.log`). `os.environ[...]` sees only what step 2 built (fault: `KeyError`). Files your code opens are checked against `User=` (fault: `PermissionError`).
4. **Your code takes the lock, works, exits.** The lock is on a file descriptor in your process; the kernel releases it on exit.
5. **systemd records the result.** The exit status becomes the unit's `Result=` (`success`, `exit-code`, `timeout`, `signal`, ...). Everything written to stdout and stderr was captured by the journal with the unit name, so `journalctl -u` finds it. `OnFailure=` units, if configured, start now.

The diagnostic principle that follows is: **reproduce the scheduler's context, not your own.** Instead of guessing, ask systemd to run the same command in the same clean room:

```bash
sudo systemd-run --wait --pipe --collect -p User=brewops -p WorkingDirectory=/opt/brewops \
  -p EnvironmentFile=/etc/brewops/report.env \
  /opt/brewops/venv/bin/python /opt/brewops/bin/nightly_report.py --dry-run
```

`systemd-run` starts a transient service with the properties you pass (`-p`), `--wait` waits for it and prints the result, `--pipe` connects its output to your terminal, and `--collect` removes the transient unit afterwards even if it failed. It is the closest thing to "run it as the scheduler would" without editing units, and it works for experiments such as "does it succeed with `-p User=nobody`?".

A second, lighter probe is a **context banner**: the first line your job logs states where it is running.

```python
import getpass, os, sys
print(f"start: python={sys.executable} cwd={os.getcwd()} user={getpass.getuser()} "
      f"tty={sys.stdin.isatty()} invocation={os.environ.get('INVOCATION_ID', '-')[:8]}", file=sys.stderr)
```

When a job misbehaves on a server, that one line in the journal answers "which Python, which directory, which user" immediately.

## 6. Real-world engineering examples

These are illustrative scenarios, not reports about any named organisation.

**The report that stopped on a Tuesday.** A team's weekly capacity report ran from cron for a year. After an OS upgrade, `python3` in cron's `PATH` pointed to a Python without `requests`. The cron output went to a mailbox nobody read. Nothing failed loudly; a manager asked for the report two weeks later. Cause: relying on a bare `python3` and an unread mailbox. Fix: absolute interpreter path, systemd unit, `OnFailure=` alert, and a "last successful run" metric that someone watches.

**The double refund.** A job cancelled stuck orders and emailed customers. It took 55 minutes on a bad night; the timer was every hour with no lock, so two instances processed the same orders. Cause: no single-instance guard and a cancel that did not check status first. Fix: `flock` for the run, an idempotent cancel (re-read the status; treat API `409` as success), and a record of orders already notified.

**The password in the process list.** An engineer passed an API token as `--token abc123` in the timer's `ExecStart=`. Any local user could read it with `ps`, and it appeared in `systemctl status` output pasted into a ticket. Fix: rotate the token, move it to `LoadCredential=`, and add a code-review rule: secrets come from the environment or a credential file, never from arguments.

**The safe Friday change.** A platform team adds `--dry-run` to a clean-up job and schedules it in dry-run for a week. The journal shows each night exactly which 40 files it *would* have deleted. They notice it would also delete a directory the finance team uses, fix the rule, and only then remove the flag. The dry-run cost one line of code and prevented an incident.

## 7. Technical demonstration

**Which of the two guards does the work?** A small script shows the lock behaviour from section 4.3. It acquires the lock, "works" for four seconds (`--hold 4`), and a second copy started during that time must be refused. These are the messages of the lab's reference script, run with two overlapping processes on the authoring machine (Windows, with a local stand-in for `fcntl` built on `msvcrt.locking`, because Windows has no `fcntl`); the paths are shown as they appear on Linux, the machine printed Windows temp paths:

```bash
python nightly_report.py --hold 4 &       # first run: takes the lock, works 4 s
sleep 1.5; python nightly_report.py       # second run, while the first is working
echo "second exit: $?"
```

```text
nightly_report: another run holds /tmp/brewops/lock; exiting without doing anything
second exit: 75
report written: 200 requests, 1.0% 5xx
```

The dry-run and configuration errors from the same script (also run on the authoring machine):

```bash
python nightly_report.py --dry-run
unset BREWOPS_API_URL; python nightly_report.py; echo "exit $?"
```

```text
dry run: would write 126 bytes to /var/lib/brewops/report.json
{
  "requests": 200,
  "errors_5xx": 2,
  "error_rate_pct": 1.0,
  "malformed": 1,
  "api": "http://x",
  "token_length": 9
}
nightly_report: BREWOPS_API_URL is not set (add it to the unit's EnvironmentFile=)
exit 2
```

What matters here: the second run said *why* it did nothing and used a distinct exit code, and the error message for a missing variable names the fix.

**Verification note.** The systemd and journal behaviour in this lesson (the status codes, the `systemctl` and `journalctl` outputs, the timer listing and the `systemd-run` call) could **not** be executed on the authoring machine, which runs Windows without systemd. They are written from the documented behaviour of systemd 255 and checked against the lab's design; the lab's `check.sh` is meant to be run on an Ubuntu 24.04 VM, and the lesson's `validated_on` stays `null` until a person does so. The Python examples (idempotency, exclusive create, lock behaviour via the stand-in, dry-run, the journal formatter) were run.

**Reading a failed run.** This is the shape of what you will see in the lab, for the first fault (wrong interpreter):

```bash
sudo systemctl start brewops-report.service
journalctl -u brewops-report.service -n 6 --no-pager
```

```text
brewops-report.service: Main process exited, code=exited, status=1/FAILURE
brewops-report.service: Failed with result 'exit-code'.
Failed to start brewops-report.service - Brewbase nightly report.
...
Traceback (most recent call last):
  File "/opt/brewops/bin/nightly_report.py", line 13, in <module>
    import brewjob_lib  # installed only in /opt/brewops/venv
ModuleNotFoundError: No module named 'brewjob_lib'
```

The unit file says `/usr/bin/python3`; the library lives in `/opt/brewops/venv`. One line of the traceback identifies the fault, which is why you read the **first** error in the journal, not the last summary line.

## 8. Hands-on lab

The full lab is in [`../labs/LAB21_Fine_In_My_Terminal_Broken_At_0200/README.md`](../labs/LAB21_Fine_In_My_Terminal_Broken_At_0200/README.md). Summary:

- **Starting state:** `setup.sh` (as root, on an Ubuntu 24.04 VM) installs a nightly report job under `/opt/brewops`, a `brewops` service user, a fake token in `/etc/brewops/token` and a service and timer that **fail** although the script works by hand. `check.sh` fails at this point.
- **Your task:** find four faults with `systemctl status`, `journalctl` and `systemd-run` (wrong interpreter, relative path, missing environment, unreadable secret), fix them in the unit and the file permissions, then add a `--dry-run` switch and a single-instance lock to the script, enable the timer, and write a five-line runbook entry.
- **Validation:** `sudo bash check.sh` expects `systemctl start` to exit 0, a next timer run to be listed, the token to be mode 600/640 and readable by the service user, `--dry-run` to write nothing, and two overlapping runs to produce exactly one report (the second exits 75).
- **Cleanup:** `sudo bash cleanup.sh`.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `ModuleNotFoundError` only when scheduled | `ExecStart` uses the system Python, not the venv's | use `/path/to/venv/bin/python` explicitly |
| `FileNotFoundError` for a relative path | service starts in `/`; cron in the home directory | `WorkingDirectory=`, or compute paths from `Path(__file__).resolve()` |
| `KeyError: 'BREWOPS_API_URL'` | environment not declared in the unit | `Environment=` or `EnvironmentFile=` (check the file path and the `KEY=value` format, with no `export`) |
| `PermissionError` on a secrets file | file is `root:root 0600` but the job runs as another user | `chown` to the service user, keep mode 600; or `LoadCredential=` |
| `status=217/USER` | `User=` names an account that does not exist | create it (`useradd --system`) |
| `status=203/EXEC` | the `ExecStart` program does not exist or is not executable | absolute path, `chmod +x`, correct interpreter path |
| Redirections, pipes or `~` in `ExecStart` are passed to the program as arguments | `ExecStart` is not run through a shell | remove them (the journal captures output), use `StandardOutput=append:/path`, or call `/bin/sh -c` |
| Unit change has no effect | forgot `systemctl daemon-reload`, or a drop-in file overrides it | reload; `systemctl cat unit` shows every file in effect |
| Timer never runs | timer not enabled or started, or `OnCalendar` is not what you think | `systemctl enable --now x.timer`; `systemd-analyze calendar '...'` |
| Job output arrives late or never | stdout buffered because it is not a terminal | `PYTHONUNBUFFERED=1` or log to stderr |
| Two runs corrupt one report | no lock; in-place writes | `flock` single-instance guard and atomic write |
| Job hangs forever | no timeout on a network call or child process | `timeout=` everywhere; `TimeoutStartSec=` |
| Lock never releases | a marker or PID file instead of `flock`, or a child process inherited the lock descriptor | use `flock`; close the descriptor in children (`close_fds=True` is the `subprocess` default) |

**Debugging order:** (1) `systemctl status` for the exit status and the first lines; (2) `journalctl -u ... -n 50` for the traceback; (3) reproduce with `systemd-run` and the same `-p` properties; (4) change one thing at a time and `daemon-reload`. **Security notes:** never "fix" a permission fault with `chmod 777` or by running the job as root; a service account with the minimum access is the point. Never paste `systemctl show` output containing `Environment=` values into tickets without checking it for secrets.

## 10. Best practices

- **Declare everything the job needs:** interpreter path, working directory, environment, user. Never rely on "it works in my shell".
- **Design for re-runs:** describe desired state, return "changes made", write atomically, record what was already sent.
- **One instance at a time:** a kernel-released `flock`, with a distinct exit code when skipped. Not a marker file.
- **Ship a `--dry-run`,** make the destructive default the safe one, and use the same code path.
- **Run as a dedicated unprivileged user;** give it only the directories it needs (`StateDirectory=`, `RuntimeDirectory=`).
- **Secrets from the deployment, never the code:** files at mode 0600 owned by the right account, or `LoadCredential=`; never in arguments, logs or git. Escalate to a secrets manager (C21) when rotation and audit matter.
- **Fail loudly with a small set of exit codes,** documented in the README; map "expected" codes with `SuccessExitStatus=`.
- **Log a context banner and one line per decision to stderr or the journal;** set `PYTHONUNBUFFERED=1`.
- **Time-box everything:** `timeout=` on every call, `TimeoutStartSec=` on the unit, memory and CPU limits.
- **Test the scheduled path** (`systemctl start`, `systemd-run`) before you trust the timer, and look at `systemctl list-timers` afterwards.
- **Write the runbook entry when you write the job,** while you still remember how it fails.

## 11. Knowledge check

1. **(Multiple choice)** A timer fires the same job a second time while the first run is still working. Which mechanism inside the Python script reliably stops the second from doing the work, even if the first is later killed with `kill -9`? a) a marker file the script deletes at the end b) a PID file c) `fcntl.flock(fd, LOCK_EX | LOCK_NB)` on a file kept open d) `time.sleep(60)` at the start
2. **(Conceptual)** Explain idempotency using `os.mkdir(path)` and `Path(path).mkdir(parents=True, exist_ok=True)`, and say why a `Persistent=true` timer makes idempotency more important.
3. **(Output interpretation)** The journal shows `FileNotFoundError: [Errno 2] No such file or directory: 'data/access.log'` for a service that works when you run it from the project folder. What is the cause and what are two different fixes?
4. **(Scenario)** A unit has `ExecStart=/opt/brewops/venv/bin/python /opt/brewops/bin/report.py > /var/log/report.txt`. The run fails with `report.py: error: unrecognized arguments: > /var/log/report.txt` and no file appears. Explain why and give two fixes. What does `status=203/EXEC` mean, by contrast?
5. **(Practical)** Write the check-then-act race in two lines of Python, then rewrite it as a single atomic step. What exception tells you someone else was first?
6. **(Scenario)** A token file is `-rw------- root root` and the service has `User=brewops`. The script opens it and gets `PermissionError`. Give the two fixes (one keeping the script, one changing how the secret is delivered) and say which of `EnvironmentFile=` or the script's own `open()` runs as root.
7. **(Decision)** A job must send a Slack-style message for every stuck order, nightly, and is sometimes re-run by hand. Which two techniques keep customers from getting duplicates? Which exit code and `SuccessExitStatus=` setting would you use for "skipped, another run active"?
8. **(Practical)** Write the `systemd-run` command that runs `/opt/brewops/venv/bin/python /opt/brewops/bin/nightly_report.py --dry-run` as user `brewops` in `/opt/brewops` with variables from `/etc/brewops/report.env`, waiting for it and showing its output.

Answers with explanations: [`../exercises/L21_answers.md`](../exercises/L21_answers.md)

## 12. Practical assignment

**Make `brewctl logs report` schedulable.** Package it as a nightly job `brewctl-nightly` for a host `brewbase-ops` (an Ubuntu 24.04 VM or the lab VM): a wrapper script that runs the log report for `/var/log/nginx/access.log` (use a copy of the lab's `access.log` if you have no NGINX), writes `report.json` atomically, and exits 0, 1 (error rate at or above the critical threshold) or 2 (configuration).

**Acceptance criteria:**

- A service unit and a timer unit that run it at 03:30 as an unprivileged user, using the venv interpreter by absolute path, with `WorkingDirectory=`, an `EnvironmentFile=` holding `BREWCTL_API`, and `StateDirectory=`.
- `systemctl start` on the service exits 0 and `systemctl list-timers` shows the next run.
- `--dry-run` prints the report and writes nothing; verified by a test or a documented command.
- Two overlapping runs: the second exits 75 without writing, using `flock`.
- The token (a fake) is in a file with mode 0600 owned by the service user; the script refuses a file that is group- or world-readable.
- `TimeoutStartSec=` and `MemoryMax=` are set, with a one-line reason for each value.
- A `RUNBOOK.md` section (at most 15 lines) answering: how to see the last run, how to run it exactly as the scheduler does, what each exit code means, and what is safe to try first.

Hints (open only after a real attempt): [`../exercises/L21_hints.md`](../exercises/L21_hints.md) · Reference solution (open last): [`../exercises/L21_solution.md`](../exercises/L21_solution.md)

## 13. Lesson summary

- A scheduled run differs from your terminal in **interpreter, directory, environment, user and output**. State all of them explicitly; use `systemd-run` to reproduce the scheduler's context.
- **Idempotent** automation describes desired state, does only the missing part, and is safe to re-run; write files with the atomic temp-file-and-`os.replace` pattern.
- **Check-then-act** is a race; make it one atomic operation. Use **`fcntl.flock`** with `LOCK_NB` for single-instance jobs: the kernel releases it on any exit, and a distinct exit code (75) marks "skipped".
- Provide a **`--dry-run`** that uses the real code path and changes nothing.
- A systemd **service + timer** gives you users, working directory, environment, state and runtime directories, limits and the journal; `Persistent=` and `RandomizedDelaySec=` shape the schedule. cron works with the same discipline but gives you none of the observability.
- **Secrets** come from files with correct owner and mode, or systemd credentials, never code, arguments or logs; `EnvironmentFile=` is read by systemd as root, a file your script opens is read as the service user.
- **Exit codes and the journal** are how a failure alerts; **timeouts and limits** keep a hang from blocking tomorrow.
- A **runbook** entry turns a 02:00 failure into five steps for someone who did not write the job.

## 14. Further learning

Optional. This lesson is complete without these.

- [The Python Tutorial (official)](https://docs.python.org/3/tutorial/) (Python Software Foundation): the "Errors and Exceptions" and "Virtual Environments and Packages" chapters back the interpreter and exit-code habits used here.
- [Automate the Boring Stuff with Python](https://automatetheboringstuff.com/) (Al Sweigart): the chapter on scheduling and launching programs shows the beginner view of what this lesson hardens.
- [The Missing Semester of Your CS Education](https://missing.csail.mit.edu/) (MIT CSAIL): the "Command-line Environment" lecture covers environment variables, processes and signals that explain why a scheduler's clean room differs from your shell.
