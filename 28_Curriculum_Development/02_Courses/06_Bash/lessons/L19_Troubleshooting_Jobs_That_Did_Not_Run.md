---
id: C06-L19
course: C06
module: C06-M6
title: Troubleshooting jobs that did not run
level: intermediate
type: hands-on
estimated_minutes: 105
prerequisites: [C06-L18]
environment: local-vm
cost: "Free"
tools: ["ubu1: Ubuntu Server 24.04 LTS with cron 3.0pl1 and systemd 255", "rocky1: Rocky Linux 9 with cronie 1.5 and systemd 252", "journalctl, systemctl list-timers, loginctl, systemd-analyze", "flock (util-linux), logger, env -i"]
diagrams: []
labs: [C06-LAB19]
browser: {runtime: linux, mode: practice}
deprecations: []
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# Troubleshooting jobs that did not run

## 1. Lesson introduction

It is 08:30 and the Brewbase finance lead writes: "None of last night's reports exist." Five scheduled jobs should have produced five files overnight. Some run from cron, some from systemd timers, one from a user's own timer. Every one of them worked when its author tested it by hand.

Scheduled jobs fail differently from everything else you troubleshoot. Nobody is watching when they fail. The error message, if there was one, went somewhere nobody looks. The environment the job ran in no longer exists. And "it did not run" is a claim, not a diagnosis: the job may never have started, may have started and failed in the first millisecond, or may have run perfectly and written its report somewhere unexpected.

This lesson gives you a routine that turns "it did not run" into a cause backed by evidence, for both cron and timers. You will learn where the evidence lives, the handful of faults behind most broken jobs (environment, `%`, permissions, relative paths, enabling the wrong unit, schedule typos, missing linger), and how to make jobs that cannot overlap and cannot fail silently. In the lab you diagnose five broken jobs from evidence and write incident notes that cite it.

**The problem this lesson solves:** when a scheduled job does not produce its result, you can find out why in minutes, prove it, fix the cause, and make the next failure loud.

## 2. Prerequisites

- You can write cron entries in all three locations and know cron's environment and the `%` rule ([C06-L17](L17_Scheduling_With_Cron.md)).
- You can write, enable and inspect timer and service pairs, including user timers and linger ([C06-L18](L18_Systemd_Timers.md)).
- You know `flock`, traps and strict mode ([C06-L08](L08_Here_Docs_Traps_Locks_And_Safe_Automation_Patterns.md), [C06-L07](L07_Strict_Mode_Exit_Codes_And_Failure_Handling.md)).
- The general service troubleshooting routine from [C02-L13](../../02_Linux_Administration/lessons/L13_Troubleshooting_Failed_Services.md) is useful background.

**Self-check:**
1. Which journal line proves that cron started a job?
2. What do the LAST and PASSED columns of `systemctl list-timers` mean?
3. Where does a lingering user's marker file live?

## 3. Learning objectives

After this lesson you will be able to:

1. **Determine** whether a scheduled job did not start, started and failed, or succeeded but did the wrong thing.
2. **Diagnose** cron failures caused by environment, escaping, permissions and relative paths.
3. **Diagnose** timer failures caused by enabling the wrong unit, schedule mistakes and missing linger.
4. **Prevent** overlapping and silent failures with `flock`, exit codes and alertable log entries.

## 4. Conceptual explanation

### 4.1 Three outcomes, three different searches

Every "the job did not run" report is one of three situations. Decide which **first**, because each needs different evidence:

| Outcome | What happened | Typical causes | Where the evidence is |
|---|---|---|---|
| **A. Did not start** | The scheduler never launched the command | Daemon stopped; file ignored (name, mode, owner); wrong schedule; timer not enabled or not started; service enabled instead of timer; user manager not running (no linger); machine off with no catch-up | cron: absence of a `CMD` line in `journalctl -u cron`; timers: `list-timers` LAST/NEXT, `systemctl status X.timer` |
| **B. Started and failed** | The command ran and exited non-zero, often within a second | `PATH`; `%` cutting the command; relative paths; permissions; missing execute bit; wrong shebang; dependency down; `MemoryMax=` or timeout | cron: `CMD` line present, job output (if captured), exit status (if logged); timers: `systemctl status X.service` (Result, status=), `journalctl -u X.service` |
| **C. Ran "successfully", wrong result** | Exit status 0 but no or wrong output | Wrote to a different directory (relative path, different `HOME`); processed "yesterday" in the wrong time zone; empty input treated as success; error swallowed by a pipeline | The job's own logs; the files it touched (`find / -newer`); the script's logic |

The lab's five broken jobs cover all three. A good incident note names the outcome, then the evidence that proves it.

### 4.2 Where the evidence lives

**cron.** The daemon logs each job it **starts**, not how it ended:

```bash
# Ubuntu 24.04 (Rocky 9: journalctl -u crond, lines tagged CROND)
journalctl -u cron --since "yesterday 22:00" --until "today 08:00" --no-pager | grep -E 'CMD|error|MTA'
```

```text
Nov 12 02:30:01 ubu1 CRON[51210]: (bbreport) CMD (/opt/bb-lab19/bin/orders-report)
Nov 12 02:30:01 ubu1 CRON[51209]: (CRON) info (No MTA installed, discarding output)
Nov 12 02:30:01 ubu1 CRON[51211]: (bbreport) CMD (/opt/bb-lab19/bin/sales-report > /var/lib/bb-reports/sales-$(date +)
```

Three facts in three lines. The orders job **started** (outcome B or C, not A). It **printed something**, because cron tried to mail output, and that output was **discarded**: the error message existed and was thrown away. The sales command line stops at `$(date +`, which is the `%` trap from C06-L17. Other cron messages to know: `(*system*) ... WRONG FILE OWNER` or `INSECURE MODE` for a bad `/etc/cron.d` file; `ORPHAN (no passwd entry)` for a crontab whose user no longer exists; an error about changing to the home directory when the user's home is missing (the exact wording differs between cron and cronie); `(root) RELOAD (crontabs/...)` when a user crontab changed.

**Absence is evidence too.** If there is no `CMD` line for the job in the window, cron did not start it (outcome A): check the daemon (`systemctl is-active cron`), then the file (name without a dot on Ubuntu, `root:root`, mode `644`, trailing newline, user field), then the schedule.

**Timers.** systemd records far more:

```bash
systemctl list-timers --all 'bb-*'
systemctl status bb-menu.timer bb-menu.service --no-pager
journalctl -u bb-menu.service --since yesterday --no-pager
```

- In `list-timers --all`, a timer with NEXT `-` and LAST `-` is **not running**; a timer that is missing entirely is not loaded (no file, or a user timer whose manager is not running).
- `systemctl status X.timer` shows `Loaded: ...; enabled|disabled` and `Active: active (waiting)` for a healthy timer, plus a `Trigger:` line with the next run.
- `systemctl status X.service` shows the last run's result and exit status (`status=127`, `Result: exit-code`, `oom-kill`, `timeout`) and `TriggeredBy:` if a timer is attached.
- `journalctl -u X.service` shows every run, its output and systemd's verdict.

**User timers** have the same tools with `--user`, run as that user, plus one more: `loginctl show-user NAME -p Linger -p State`. A user timer that should have run overnight while its user was logged out needs `Linger=yes`.

### 4.3 A routine that works for both

1. **Define "did not run" precisely.** Which job, which expected output (file, row, message), which time window, which host? Get the exact schedule from the cron file or timer, and check it with `systemd-analyze calendar`. Many "did not run" reports are "it is not due yet" or "it ran on the other server".
2. **Did it start?** cron: `CMD` lines in the window. Timer: LAST in `list-timers`, `journalctl -u X.service` in the window. If not: outcome A; check scheduler, file, enablement, linger, schedule.
3. **How did it end?** Timer: `systemctl status X.service` (Result, exit status). cron: only what the job logged; if it logged nothing, make it log (capture output with `>> /tmp/X.log 2>&1` or `| logger -t X`) and wait for one run, or reproduce it (step 4).
4. **Reproduce in the job's environment.** cron: `env -i` with cron's `PATH`, `SHELL`, `HOME`, as the job's user, from the job's working directory (C06-L17 section 4.5). Timer: `systemctl start X.service` and read the journal; or `systemd-run --uid=USER --wait --pipe -p ...` with the same settings.
5. **Fix the cause, in the job's definition, not just on this server.** Absolute paths or an explicit `PATH`, `\%` or move logic into the script, the job locating its own files, enabling the timer, linger. Update the copy in Git.
6. **Prove it** with the next scheduled run (or a temporary schedule a minute ahead), not just a manual run.
7. **Make the next failure loud** (section 4.6) and write the incident note: symptom, outcome A/B/C, evidence, cause, fix, prevention.

### 4.4 The cron faults, with their fingerprints

| Fault | Fingerprint | Fix |
|---|---|---|
| Command not in cron's `PATH` | `CMD` present; reproduced with `env -i`: `not found`, exit 127 | Absolute path, or `PATH=` in the crontab or script |
| Unescaped `%` | `CMD` line cut at `%`; `/bin/sh: ... Syntax error` | `\%`, or move the logic into the script |
| Relative path to a config or output | Works from the script's directory; under cron reads/writes in `$HOME` | Script locates its own files: `here=$(dirname "$(readlink -f "$0")")` |
| Script not executable | `CMD` present; `Permission denied`, exit 126 | `chmod 755`; or call `bash script` explicitly |
| Wrong or CRLF shebang | `bad interpreter: No such file or directory` (`/bin/bash^M`) | Fix the shebang; LF line endings (C06-L06) |
| Bash syntax in the crontab line | `Syntax error` from `/bin/sh` | Move into a script or `SHELL=/bin/bash` |
| `/etc/cron.d` file ignored | No `CMD` at all; on Ubuntu, file name has a dot; `WRONG FILE OWNER`/`INSECURE MODE` | Rename; `chown root:root`; `chmod 644` |
| Missing newline at end of file | Last job never runs; no `CMD` | Add the newline; `crontab` refuses such user files |
| Missing user field in `/etc/cron.d` | No `CMD`; possibly an error naming an unknown user | Add the user field |
| Day of month and day of week both set | Runs on extra days | Restrict one, test the other in the script |
| User's home missing | `CMD` absent or job fails; journal error about changing to `HOME` | Create it, or run as a user with a home |
| Output discarded | `No MTA installed, discarding output` | Capture output: log file or `logger -t` |

### 4.5 The timer faults, with their fingerprints

| Fault | Fingerprint | Fix |
|---|---|---|
| Service enabled instead of the timer | `is-enabled X.service` = `enabled`; `X.timer` disabled/inactive; the job ran once at boot | `disable X.service`; remove its `[Install]`; `enable --now X.timer` |
| Timer enabled but not started | `is-enabled` = `enabled`, `is-active` = `inactive`; NEXT `-` | `systemctl start X.timer` (or `enable --now`) |
| Unit file changed, no reload | `Warning: The unit file ... changed on disk`; old schedule in `list-timers` | `daemon-reload`, `restart X.timer` |
| `OnCalendar=` typo that still parses | `list-timers` NEXT at a surprising time | Read `systemd-analyze calendar` normalized form |
| `OnCalendar=` that does not parse | `systemctl status X.timer`: `bad-setting`; journal: failed to parse | Fix; `systemd-analyze verify` |
| Monotonic-only timer after a reboot of the manager | NEXT far away, or `n/a` | Add `OnBootSec=`, or use `OnCalendar=` |
| User timer without linger | Runs only while the user is logged in; `Linger=no`; `user@UID.service` inactive overnight | `loginctl enable-linger USER` |
| Timer and service names differ | `Unit to trigger vanished` / not found | Same base name, or `Unit=` |
| Service fails | `list-timers` LAST is fine; `status X.service`: `Result: exit-code` | As for cron faults (absolute path in `ExecStart=`, permissions, sandboxing) |
| Sandboxing blocks a write | `Read-only file system` in the journal | `ReadWritePaths=`, `StateDirectory=` |

One timer fault deserves a closer look because it hides so well. A schedule typo that systemd **accepts**:

```bash
systemd-analyze calendar '*-*-2 02:30'
```

```text
  Original form: *-*-2 02:30
Normalized form: *-*-02 02:30:00
    Next elapse: Wed 2026-12-02 02:30:00 UTC
       From now: 2 weeks 5 days left
```

The author meant `*-*-* 02:30` (daily) and typed `2` for `*`. systemd read it as "02:30 on the 2nd of every month", which is valid, so `systemd-analyze verify` is silent. Only the **normalized form and the next elapse** reveal it. The same is true of cron: `30 2 2 * *` is a valid monthly schedule.

### 4.6 Preventing overlap and silent failure

**Overlap.** A cron job that sometimes outlasts its interval runs twice at once. Wrap it in `flock`, which takes an exclusive lock on a file for the duration of the command:

```text
*/5 * * * * bbreport flock -n /run/lock/bb-sync.lock /opt/brewbase-ops/bin/bb-sync 2>&1 | logger -t bb-sync
```

`-n` (non-blocking) makes the second copy exit immediately (status 1) instead of queuing; `-w 30` would wait up to 30 seconds. The lock disappears when the process exits, even if it crashes, so there are no stale lock files. `/run/lock` is a world-writable tmpfs on Ubuntu and Rocky (sticky bit set), suitable for lock files. Inside a script, use the C06-L08 pattern: `exec 9>/run/lock/bb-sync.lock; flock -n 9 || { echo "already running"; exit 0; }`. Timers do not need this for the same unit (systemd will not start an active unit twice), but two different units touching the same data still do.

**Silent failure.** Three habits make every failure visible:

1. **Exit codes that mean something.** The job exits non-zero on any failure (strict mode, C06-L07), and a pipeline into `logger` must not hide it. In a crontab line, `job | logger -t X` returns `logger`'s status; use `set -o pipefail` inside a wrapper script, or log from the job itself, or use `systemd-cat -t X job`, which returns the job's status.
2. **A log line for success and for failure, with a priority.** For example `logger -t bb-nightly -p user.info "OK summary for 2026-11-11: 2 services"` and `logger -t bb-nightly -p user.err "FAILED: bb-logs exit 1"`. Then `journalctl -t bb-nightly -p err` finds every failure, and the absence of today's `OK` line is itself a signal.
3. **Something that alerts.** For timers, `systemctl --failed` and the unit's `Result` are machine-readable; `OnFailure=bb-alert@%n.service` starts an alert unit when the job fails. For cron, a wrapper that logs at `err` priority, or a "dead man's switch" check that complains when the last success is too old (your monitoring system in C17 can watch `journalctl` or a timestamp file). Both catch outcome A, which no error message ever will.

A minimal wrapper that gives any cron job these properties:

```bash
#!/usr/bin/env bash
# /opt/brewbase-ops/bin/run-job TAG COMMAND... - lock, log start/end with status, never silent
set -uo pipefail
tag=$1; shift
exec 9>"/run/lock/$tag.lock"
if ! flock -n 9; then
  logger -t "$tag" -p user.warning "SKIPPED: previous run still active"
  exit 0
fi
start=$(date +%s)
"$@" 2>&1 | logger -t "$tag"
rc=${PIPESTATUS[0]}
if ((rc == 0)); then
  logger -t "$tag" -p user.info "OK in $(( $(date +%s) - start ))s"
else
  logger -t "$tag" -p user.err "FAILED with exit status $rc"
fi
exit "$rc"
```

`${PIPESTATUS[0]}` is the exit status of the first command in the last pipeline, the job itself, not `logger`. A crontab line becomes `*/5 * * * * bbreport /opt/brewbase-ops/bin/run-job bb-sync /opt/brewbase-ops/bin/bb-sync`.

### Key terms

- **outcome A/B/C:** did not start; started and failed; succeeded but wrong. The first question in every diagnosis.
- **`CMD` line:** cron's journal record that it started a command; proof of start, not of success.
- **NEXT / LAST:** `list-timers` columns for the next and previous trigger of a timer.
- **linger:** keeping a user's service manager running without a login (`loginctl enable-linger`).
- **`flock`:** runs a command while holding a file lock; `-n` gives up immediately if another holder exists.
- **`PIPESTATUS`:** Bash array of exit statuses of the last pipeline's commands.
- **dead man's switch:** an alert that fires when an expected success signal does **not** arrive in time.

## 5. Architecture and working principles

Think of a scheduled job as a chain of five links. A break in any link produces the same symptom ("no report"), and each link leaves its own evidence:

| Link | cron | systemd timer | Evidence if it breaks |
|---|---|---|---|
| 1. Scheduler alive | `cron`/`crond` running | PID 1, and for user timers `user@UID.service` (linger) | `systemctl is-active cron`; `loginctl show-user` |
| 2. Definition loaded | file read and accepted | unit loaded, timer enabled **and** active | cron journal errors; `list-timers --all`; `is-enabled`/`is-active` |
| 3. Schedule matches | five fields in system time | calendar or monotonic, random delay, catch-up | `systemd-analyze calendar`; NEXT/LAST |
| 4. Process starts | `$SHELL -c` line, cron's environment, user's home | `ExecStart=` as `User=`, sandbox, limits | `CMD` line; `Starting X.service` |
| 5. Job succeeds and writes where expected | exit status unknown unless logged | `Result:` and `status=` recorded | the job's own logs and output files |

Work from link 1 to link 5. Each check takes seconds, and skipping ahead ("it must be the script") is how people spend an hour editing a script that cron never ran.

Two properties of the chain explain why these faults hide so well:

- **Nothing fails at configuration time.** cron accepts a file with a dot in its name by ignoring it; systemd accepts `*-*-2` as a valid date; `systemctl enable` on a service succeeds. The fault appears hours later, at the scheduled time, when nobody is watching.
- **The interactive test skips links 1-3 and half of 4.** Running the script by hand proves only that the script works **in your shell**, as **you**, **now**. That is why the routine reproduces the job's environment and then waits for a real scheduled run.

## 6. Real-world engineering examples

Illustrative scenarios.

- **The report that ran in the wrong time zone.** A "yesterday's sales" job ran at 00:30 local time on a UTC server, which was 23:30 the previous evening locally for half the year. Exit status 0, report present, wrong day: outcome C. Evidence: the report's date range versus the job's `date` call. Fix: compute "yesterday" in an explicit zone (`TZ=Europe/London date -d yesterday +%F`) and run the timer with an `OnCalendar=` zone.
- **The cleanup job that never failed.** `find /data/tmp -mtime +7 -delete | logger -t cleanup` had been failing for months with "Permission denied" after a directory changed owner. The pipeline returned `logger`'s status, the lines went to the journal at `info` priority, and no alert ever fired. Fix: the `run-job` wrapper style from section 4.6, so failures are logged at `err` and the exit status is kept.
- **Linger and the departed engineer.** A data-sync user timer belonged to an engineer who had linger enabled. When their account was locked after they left, the user manager stopped and the sync silently ended. Fix: move shared jobs to system timers with a service account (`User=`), never a person's user timer.
- **The two-minute job that became twenty.** A cron job every five minutes started overlapping when the database slowed down, and after an hour twelve copies competed for the same rows. Fix: `flock -n`, a `SKIPPED` warning in the log, and an alert when more than three skips occur in an hour.

## 7. Technical demonstration

Commands on **ubu1 (Ubuntu 24.04)**. For each fault, the demonstration shows the evidence you would collect.

### 7.1 Outcome A: an ignored cron file

```bash
echo '* * * * * root echo hello | logger -t demo-a' | sudo tee /etc/cron.d/demo-a.cron >/dev/null
sleep 70
journalctl -t demo-a --since "2 min ago" --no-pager
journalctl -u cron --since "2 min ago" --no-pager | grep -c demo-a
```

```text
-- No entries --
0
```

No output and no `CMD` line: cron never started it. Check the file: `ls -l /etc/cron.d/` shows `demo-a.cron`, a name with a dot. `sudo mv /etc/cron.d/demo-a.cron /etc/cron.d/demo-a`, wait a minute, and both commands show results. Remove it afterwards.

### 7.2 Outcome B: a job whose output was discarded

```bash
echo '* * * * * nobody bbcount --today' | sudo tee /etc/cron.d/demo-b >/dev/null
sleep 70
journalctl -u cron --since "2 min ago" --no-pager | grep -E 'demo|bbcount|MTA'
```

```text
Nov 12 17:20:01 ubu1 CRON[60110]: (nobody) CMD (bbcount --today)
Nov 12 17:20:01 ubu1 CRON[60109]: (CRON) info (No MTA installed, discarding output)
```

It started (`CMD`) and printed something that was thrown away. Make it talk: change the line to `... bbcount --today 2>&1 | logger -t demo-b`, wait a minute, and read `journalctl -t demo-b`: `/bin/sh: 1: bbcount: not found`. Remove the file afterwards.

### 7.3 Outcome A for timers: the wrong unit enabled

```bash
systemctl is-enabled bb-menu.service bb-menu.timer
systemctl list-timers --all bb-menu.timer
```

```text
enabled
disabled
NEXT LEFT LAST PASSED UNIT          ACTIVATES
-    -    -    -      bb-menu.timer bb-menu.service
```

The service is enabled (it will run once at the next boot, then never), the timer is disabled and inactive (NEXT `-`). Fix: `sudo systemctl disable bb-menu.service`, remove its `[Install]` section, `sudo systemctl daemon-reload`, `sudo systemctl enable --now bb-menu.timer`, and check NEXT.

### 7.4 Outcome A for user timers: no linger

```bash
loginctl show-user bbreport -p Linger -p State 2>&1
ls /var/lib/systemd/linger/
systemctl status user@$(id -u bbreport).service --no-pager | head -n 3
```

```text
Failed to get user: User ID 990 is not logged in or lingering
○ user@990.service - User Manager for UID 990
     Loaded: loaded (/usr/lib/systemd/system/user@.service; static)
     Active: inactive (dead)
```

No linger file, user manager not running, so the user's timers do not exist at all right now. `sudo loginctl enable-linger bbreport` starts the manager, which starts the enabled timers. (The UID will differ on your machine.)

### 7.5 Overlap, seen and prevented

```bash
# Two copies at once without a lock
( sleep 5; echo "run 1 done" ) & ( sleep 5; echo "run 2 done" ) & wait
# With flock -n: the second gives up immediately
flock -n /run/lock/demo.lock sleep 5 & sleep 0.2
flock -n /run/lock/demo.lock echo "second copy ran"; echo "exit=$?"
wait
```

```text
run 1 done
run 2 done
exit=1
```

The second `flock -n` could not take the lock, did not run its command, and exited with status 1.

## 8. Hands-on lab

The full lab is in [`../labs/LAB19_The_Nightly_Job_Did_Not_Run/README.md`](../labs/LAB19_The_Nightly_Job_Did_Not_Run/README.md). Summary:

- **Starting state (broken):** `setup.sh` installs five scheduled jobs for the `bbreport` account, each with a planted fault: a PATH-dependent command, an unescaped `%` in a date format, a relative path to a config file, an enabled service instead of its timer, and a user timer without linger. To fit a lab session, the "nightly" window is compressed: every job is scheduled every minute (the lab's test clock), so "the next scheduled window" is never more than a minute away.
- **Your task:** starting from "none of last night's reports exist", decide outcome A, B or C for each job from evidence, fix each at its cause, and write incident notes citing the evidence.
- **Environment and cost:** ubu1; free; about 60 minutes; needs `sudo`.
- **Validation:** `sudo bash check.sh` waits for the next window and requires all five reports to be fresh, the planted faults to be fixed at the cause (not worked around by running the scripts by hand), and `incident-notes.md` to contain five incidents, each with evidence.
- **Cleanup:** `sudo bash cleanup.sh`.

**Browser practice:** this lesson's page offers a cron and timer "evidence quiz": you get `journalctl`, `list-timers` and `loginctl` output from a broken job and choose the outcome and cause, then confirm in the browser VM.

## 9. Common mistakes and troubleshooting

Mistakes made **while troubleshooting** scheduled jobs:

| Mistake | Why it misleads | Do instead |
|---|---|---|
| Running the script by hand and declaring it fixed | Your shell is not cron's or systemd's environment | Reproduce with `env -i` or `systemctl start`, then wait for a real scheduled run |
| Editing the script before checking it was started | Outcome A has nothing to do with the script | Look for `CMD` / LAST first |
| Restarting cron to "make it read the file" | cron rereads changed files every minute; the file is being **ignored**, not unread | Check name, owner, mode, newline, user field |
| Enabling the service to "make sure it runs" | It then runs at boot instead of on schedule | Enable the timer |
| Looking only at `journalctl -u cron` for the job's error | cron logs the start; the job's output is mailed or discarded | Capture output with `logger -t` or a log file |
| Testing a user timer while logged in | Your session keeps the user manager alive | Log out, or check `Linger=yes` explicitly |
| Fixing it on this server only | The next deployment brings the fault back | Fix the file in Git / configuration management |
| Deleting a lock file to "unstick" a job | `flock` locks are released on exit; a stuck job is still running | Find it with `pgrep -af`, decide whether to kill it |

**Security notes:** never "fix" a permission failure by running the job as root or by `chmod 777`; give the job's account the one permission it needs. A script run by root from cron or a timer must not be writable by other users. Do not paste secrets into incident notes or command lines; the journal and process lists keep them.

## 10. Best practices

- **Start every investigation by naming the outcome (A, B or C)** and collecting the evidence for it before changing anything.
- **Make jobs observable by design:** a tag, a success line and a failure line with priorities, the real exit status kept (`PIPESTATUS`, `pipefail`, `systemd-cat`).
- **Alert on absence:** monitor "last success older than N hours", not only error lines; outcome A never writes an error.
- **Lock any job that can outlast its interval** (`flock -n`), and log when a run is skipped.
- **Prefer timers for important jobs** (history, status and `OnFailure=` for free) and **system timers with a service account** over personal user timers for shared work.
- **Keep job definitions in Git** and fix the definition, then redeploy; never only the server.
- **Write an incident note for every missed job:** symptom, outcome, evidence, cause, fix, prevention. The next person will meet the same fault.

## 11. Knowledge check

1. **(Scenario)** `journalctl -u cron` shows a `CMD` line for the backup job at 02:30, but no backup file exists and nothing else was logged. Which outcome(s) does this rule out, and what are your next two steps?
2. **(Output interpretation)** `systemctl list-timers --all bb-report.timer` shows NEXT `-`, LAST `-`. `systemctl is-enabled bb-report.timer` prints `enabled`. What is wrong and what is the fix?
3. **(Multiple choice)** A job in `/etc/cron.d/bb-export` contains `date +%Y%m%d`. What happens? a) cron rejects the file b) the command is cut at the first `%`, the rest becomes stdin c) `date` prints a literal `%Y%m%d` d) it works
4. **(Scenario)** A user timer produced its report every weekday at 14:00 but not on Saturday. The user does not work weekends. Explain and fix, and say how you would prove the fix on a weekday.
5. **(Conceptual)** Why is `systemd-analyze verify` not enough to catch `OnCalendar=*-*-2 02:30`, and what is?
6. **(Practical)** Write a crontab line that runs `/opt/brewbase-ops/bin/bb-sync` every 5 minutes as `bbreport`, never two at once, with output in the journal under `bb-sync`.
7. **(Conceptual)** In `job | logger -t X`, whose exit status does the shell see? Give two ways to keep the job's status.
8. **(Scenario)** A cron job reads `config/sync.conf` and works when you run `cd /opt/sync && ./sync.sh`. Under cron it logs `config/sync.conf: No such file or directory`. Explain and give a fix that works no matter where the script is called from.
9. **(Conceptual)** Explain "alert on absence" and give an example of a failure that only it can catch.

Answers with explanations: [`../exercises/L19_answers.md`](../exercises/L19_answers.md)

## 12. Practical assignment

**Make Brewbase's jobs impossible to fail silently.** Using the jobs you fixed in the lab (or the C06-LAB18 timers):

1. Write `/opt/brewbase-ops/bin/run-job` (based on section 4.6) that takes a tag and a command, holds a lock named after the tag, logs `OK in Ns` at `info` or `FAILED with exit status N` at `err`, logs `SKIPPED` at `warning` when the lock is held, and exits with the job's status.
2. Use it for two cron jobs: one that succeeds and one that you make fail on purpose (a non-existent file).
3. For one timer job, add `OnFailure=bb-alert@%n.service` and write the template `bb-alert@.service` that logs `ALERT: %i failed` with `logger -p user.crit -t bb-alert`.
4. Write `/opt/brewbase-ops/bin/bb-staleness` that exits 1 and logs at `err` if the last `OK` line for a given tag is older than a given number of minutes (use `journalctl -t TAG -g '^OK' -n 1 -o short-unix`). Schedule it every 10 minutes for the health check with a 15-minute limit.

**Acceptance criteria:**

- `journalctl -p err -t bb-failing-demo` shows the failure; `journalctl -t bb-ok-demo -g OK` shows successes; a second concurrent run logs `SKIPPED`.
- Breaking the timer job produces an `ALERT` line at priority `crit`.
- Stopping the health check for 20 minutes makes `bb-staleness` log at `err` and exit 1.
- `shellcheck` reports nothing for both scripts.

Hints (open only after a real attempt): [`../exercises/L19_hints.md`](../exercises/L19_hints.md) · Reference solution (open last): [`../exercises/L19_solution.md`](../exercises/L19_solution.md)

## 13. Lesson summary

- "It did not run" has three meanings: **A** did not start, **B** started and failed, **C** succeeded but did the wrong thing. Name the outcome first.
- **Evidence:** cron logs `CMD` lines (start only) and discarded-output notices in `journalctl -u cron` (`crond` on Rocky); timers record NEXT/LAST in `list-timers`, results and exit status in `systemctl status X.service`, output in `journalctl -u`; user timers need `Linger=yes`.
- **Routine:** define the failure, did it start, how did it end, reproduce in the job's environment, fix the cause in the definition, prove with a real scheduled run, make the next failure loud, write the note.
- **cron faults:** `PATH`, unescaped `%`, relative paths and `$HOME` as cwd, execute bit and shebang, ignored files (name, owner, mode, newline, user field), discarded output.
- **Timer faults:** service enabled instead of timer, timer enabled but not started, missing `daemon-reload`, schedule typos that still parse (read the normalized form), no linger for user timers.
- **Prevention:** `flock -n` against overlap, real exit codes (`PIPESTATUS`, `systemd-cat`), success and failure lines with priorities, `OnFailure=`, and alerts on absence.

## 14. Further learning

Optional. This lesson is complete without these.

- [systemd documentation (systemd.io and man pages)](https://systemd.io/) (systemd project): `systemd.timer`, `systemd.unit` (for `OnFailure=`) and `loginctl` are the references for the timer-side evidence used here.
- [Greg's Wiki BashGuide (with Bash FAQ & Pitfalls)](https://mywiki.wooledge.org/BashGuide) (Greg Wooledge & the #bash community): the Bash FAQ entries on locking and on cron environments are the classic background reading.
- [The Art of Command Line](https://github.com/jlevy/the-art-of-command-line) (Joshua Levy, community): the "System debugging" section collects habits that apply to every investigation in this lesson.
