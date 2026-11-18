---
id: C07-L16
course: C07
module: C07-M5
title: Scheduling and running unattended
level: intermediate
type: hands-on
estimated_minutes: 120
prerequisites: [C07-L15]
environment: local-vm
cost: "Free. The Windows half runs on any Windows machine; the Linux half needs an Ubuntu 24.04 VM."
tools: ["Windows PowerShell 5.1 (examples recorded with 5.1.26100.9711 on Windows 11, as a non-administrator)", "PowerShell 7 current LTS for the Linux half and for Start-ThreadJob (not installed on the authoring machine, so those parts are unverified)", "Task Scheduler (ScheduledTasks module)", "Ubuntu Server 24.04 with systemd"]
diagrams: []
labs: [C07-LAB16]
deprecations: []
status: draft
last_reviewed: 2026-11-16
validated_on: null
---

# Scheduling and running unattended

## 1. Lesson introduction

The BrewOps health report you built over the last lessons works beautifully when you run it. You type the command, watch the output, notice when a number looks odd, and press Ctrl+C if something hangs. The business does not need a report when you remember to run it; it needs one every morning at 02:00, whether you are asleep, on holiday or have left the company.

The moment you hand a script to a scheduler, everything you quietly relied on disappears. There is no console to print to and nobody to read an error. There is no profile, no mapped drive and often a different user, a different working directory and a different set of permissions. If the script hangs, nobody presses Ctrl+C. If the scheduler starts it again before the last run finished, two copies fight over the same files. If it fails, the only evidence is whatever the script wrote down on the way.

**Unattended automation** is code that runs without a person watching, started by something else: a scheduler, a service manager, a pipeline. This lesson teaches the four disciplines that make it trustworthy: **starting it correctly** (a scheduled task on Windows, a systemd timer on Linux, with the right account and the right `pwsh` command line), **telling the scheduler the truth** (meaningful exit codes), **leaving evidence** (transcripts and structured JSON logs that are rotated), and **not colliding with yourself** (locks against overlapping runs). It ends with **background jobs and thread jobs**, the in-session way to run several things at once and collect the results.

**The problem this lesson solves:** a script that works in your terminal can fail silently, hang forever, run twice at once or run as the wrong account when a machine starts it at night; this lesson shows how to make every one of those failures visible, bounded and recoverable.

## 2. Prerequisites

- Remoting over WinRM and SSH from [C07-L14](L14_Remoting_Over_WinRM_And_Just_Enough_Administration.md) and [C07-L15](L15_Remoting_Over_SSH_Across_Windows_And_Linux.md): you should be comfortable with sessions, `Invoke-Command` and `-AsJob`.
- `try/catch`, `$ErrorActionPreference` and `-ErrorAction Stop`, and JSON with `ConvertTo-Json` and `ConvertFrom-Json` from the earlier language and data lessons.
- The BrewOps health report idea from earlier lessons. The lab ships a self-contained reference copy, so nothing earlier is required to start.
- Basic Linux service knowledge from C06 (what a unit file is, `systemctl`, `journalctl`). Here we only show how to run `pwsh` from systemd and cron; the timers themselves are owned by C06 (C06-L17 and C06-L18).

**Self-check:**
1. What is the difference between a terminating and a non-terminating error, and which one does `-ErrorAction Stop` produce?
2. What does `$LASTEXITCODE` hold after you run a native program, and what does `$?` hold?
3. Why does `ConvertTo-Json` stop expanding nested objects unless you pass `-Depth`?

## 3. Learning objectives

After this lesson you will be able to:

1. **Register** scheduled tasks that run PowerShell scripts under a chosen account with correct triggers, principals and settings, and explain why a group managed service account (gMSA) is the preferred run-as identity in a domain.
2. **Run** the same script on Linux from a systemd timer or cron and read its output and exit status in the journal.
3. **Make** an unattended script safe with transcripts, structured JSON logs, log rotation, a lock against overlapping runs and meaningful exit codes.
4. **Run** background work with `Start-Job` and `Start-ThreadJob` and collect the results with `Wait-Job` and `Receive-Job`.

## 4. Conceptual explanation

### 4.1 What changes when nobody is watching

Compare an interactive run with a scheduled one:

| Property | You at a terminal | A scheduler at 02:00 |
|---|---|---|
| Who runs it | You, with your token | The task's principal: a service account, `SYSTEM`, or you if you are logged on |
| Console | Yes: output, prompts, colours | None. Anything that waits for input waits forever |
| Profile and aliases | Loaded (`$PROFILE`) | Not loaded if you pass `-NoProfile`, and you should |
| Working directory | Where you `cd`-ed | Often `C:\Windows\System32` or `/`. Never use relative paths |
| Environment | Your variables, your `PATH` | A minimal one. Mapped drives may be absent |
| Network credentials | Your Kerberos tickets | Only what the account has. A local account has no domain rights |
| Failure feedback | Red text | Nothing, unless you make it |
| Duration | You notice when it is slow | Unbounded, unless you bound it |

Every technique in this lesson answers one row of that table. When you debug, remember it: most cases of "it works when I run it" are a difference in one of those rows.

### 4.2 Starting PowerShell non-interactively

A scheduler does not run a `.ps1` file; it runs a program, and the program is `pwsh` (PowerShell 7) or `powershell.exe` (Windows PowerShell 5.1). The command line for unattended use is:

```text
pwsh -NoProfile -NonInteractive -File C:\BrewOps\bin\BrewOpsHealth.ps1 -WorkDir D:\brewops
```

- **`-NoProfile`** skips your profile script, so a profile that prints text, changes the directory or defines aliases cannot change the behaviour of the job. Profiles belong to interactive sessions.
- **`-NonInteractive`** makes any prompt fail immediately instead of waiting forever, for example `Read-Host`, a missing mandatory parameter, or a `-Confirm` prompt on a destructive cmdlet. A job that fails in a second with a clear message is better than one that hangs for ever.
- **`-File`** runs a script file and passes the remaining arguments to it as parameters. The process exit code is the one the script returns with `exit`, which is what we want.
- **`-ExecutionPolicy`**: do not pass `Bypass` out of habit. The execution policy is a safety feature, not a security boundary (C07-L19), but disabling it on a scheduled task teaches the next engineer to disable it everywhere. Let the machine's policy apply (`RemoteSigned` is the default on Windows Server), and sign the script if your policy is `AllSigned`. On Linux and macOS the execution policy does not exist.

**`-File` or `-Command`?** `-File` runs the script and the exit code of the process is the script's `exit` value. `-Command` runs a string as if you had typed it, and the exit code reflects only whether the last statement succeeded (0 or 1). I ran the same scripts both ways on Windows PowerShell 5.1 (section 7.1): `exit 7` came back as 7 with `-File` but as 1 with `-Command "& script.ps1"`. For schedulers, use `-File` so that your carefully chosen exit codes reach the scheduler.

**Exit codes.** An **exit code** is the small integer a process hands back when it ends. By convention 0 means success and every other value means some kind of failure; which values mean what is up to you and your scheduler. A good unattended script documents a handful:

| Code | Meaning in BrewOps | Scheduler should |
|---|---|---|
| 0 | Everything healthy | Mark the run successful |
| 1 | Finished, with warnings | Record it; maybe notify |
| 2 | Finished, something critical | Alert |
| 3 | Not run: another instance holds the lock | Record; alert only if it repeats |
| 4 | Unexpected error in the script itself | Alert, and read the log |

Two PowerShell traps. First, **a script that merely reaches its end returns 0**, even if a non-terminating error was written along the way: my `nonterm.ps1`, which tried `Get-Item C:\nope`, returned 0 (section 7.1). Set `$ErrorActionPreference = 'Stop'` at the top and catch errors yourself so failure becomes a non-zero `exit`. Second, an uncaught terminating error (`throw`) makes `-File` return 1, which is correct but undifferentiated: you cannot tell "the script crashed" from "warnings". Catch, log, and exit with your own code.

### 4.3 Windows: Task Scheduler and the ScheduledTasks module

Task Scheduler has run jobs on Windows for decades. PowerShell controls it with the **ScheduledTasks** module, which ships with Windows (`Register-ScheduledTask` and friends). It is a Windows module: PowerShell 7 on Windows loads it through the Windows PowerShell compatibility layer, and it does not exist on Linux or macOS. A task has four parts that you create as separate objects and then combine:

- **Action** (`New-ScheduledTaskAction`): what to run: the executable (`pwsh.exe`) and its arguments. Use full paths for both, and quote paths that may contain spaces.
- **Trigger** (`New-ScheduledTaskTrigger`): when to run: `-Daily -At 2:00am`, `-Weekly -DaysOfWeek Monday`, `-AtStartup`, `-AtLogOn`, or `-Once -At ... -RepetitionInterval ...`. A task may have several triggers.
- **Principal** (`New-ScheduledTaskPrincipal`): who it runs as and how: the account (`-UserId`), the **logon type** (`-LogonType`) and the privilege level (`-RunLevel Limited` or `Highest`). The logon type matters:
  - `Interactive` runs only while that user is logged on, in their session. Fine on a laptop; useless on a server at 02:00 with nobody logged in.
  - `Password` runs whether or not the user is logged on, using a stored password. A normal service account needs this, and it means the password lives in the Task Scheduler credential store.
  - `ServiceAccount` is for `SYSTEM`, `LOCAL SERVICE`, `NETWORK SERVICE`; no password is stored.
  - `S4U` ("service for user") runs as the user without a stored password but cannot reach network resources with that user's credentials.
- **Settings** (`New-ScheduledTaskSettingsSet`): behaviour around the run. The important ones are `-MultipleInstances` (`IgnoreNew`, `Parallel`, `Queue`, `StopExisting`), `-ExecutionTimeLimit` (the default of three days is far too long for a health check), `-StartWhenAvailable` (run as soon as possible if the machine was off at trigger time), `-RestartCount` with `-RestartInterval`, and `-AllowStartIfOnBatteries`.

You register them with `Register-ScheduledTask -TaskName ... -TaskPath ... -Action ... -Trigger ... -Principal ... -Settings ...`. The **task path** is a folder in the Task Scheduler library (here `\BrewOpsLab\`); keep your own tasks in one so they are easy to find, export and remove.

**The run-as account and the gMSA.** Which identity should a nightly job use? From worst to best:

1. **A person's own account.** The job breaks when they change their password, leave, or are disabled. Avoid.
2. **`SYSTEM`.** Always available and extremely powerful: it can do anything on that machine. A script bug or a writable script folder becomes full compromise. Use only when the job truly needs it.
3. **A normal service account with a password.** Works, but someone must store, rotate and distribute the password, and the password is what attackers look for.
4. **A group managed service account (gMSA).** An Active Directory account whose password is generated and rotated automatically (every 30 days by default) by the domain controllers and fetched by the permitted computers themselves. Nobody ever knows or types it. You register the task with `-UserId 'BREWBASE\svc-brewops$' -LogonType Password` (the trailing `$` marks a computer-style account), after an administrator has created the gMSA, allowed the server to retrieve its password and installed it with `Install-ADServiceAccount`. That needs a domain, so the lab tries it only as an optional step in the C03 domain environment.

The principle behind the list is **least privilege**: give the job exactly the rights it needs (read the logs, call one API, write one folder) using an identity that nobody can log on to.

### 4.4 Linux: systemd timers and cron with pwsh

On Linux the equivalent of a scheduled task is a **systemd timer** that activates a matching **service unit**. C06-L17 and C06-L18 teach timers in depth; here you need only the PowerShell-specific points. The service unit runs `pwsh` with the same flags as on Windows:

```ini
[Service]
Type=oneshot
User=brewops
ExecStart=/usr/bin/pwsh -NoProfile -NonInteractive -File /opt/brewops/BrewOpsHealth.ps1 -WorkDir /var/lib/brewops
SuccessExitStatus=1
```

- `Type=oneshot` means the unit counts as "running" until the process exits, then it is done: right for a job, wrong for a daemon.
- `User=brewops` runs the job as an unprivileged account created for it (`useradd --system`): the Linux counterpart of "an identity nobody logs in as".
- Use the absolute path to `pwsh` (check with `command -v pwsh`; the Microsoft package installs `/usr/bin/pwsh`). A timer's environment has a minimal `PATH`.
- `SuccessExitStatus=1` tells systemd that exit code 1 (our "warning") is still a success, so the unit is not marked `failed`. Any other non-zero code marks the unit failed, which `systemctl --failed` and monitoring will show. This is exactly why exit codes are a contract.

The timer unit says when:

```ini
[Timer]
OnCalendar=*-*-* 02:00:00
RandomizedDelaySec=300
Persistent=true
```

`Persistent=true` runs a missed activation when the machine next starts, the counterpart of `-StartWhenAvailable`. `RandomizedDelaySec` spreads fleet-wide jobs so a hundred machines do not hit one API in the same second. The service's standard output and standard error go to the **journal** automatically, so `journalctl -u brewops-health.service` shows what the script printed, with timestamps, and `systemctl status` shows the exit status. That is why on Linux a script can simply write its log lines to stdout.

**cron** does the same job more simply: a crontab line such as `0 2 * * * /usr/bin/pwsh -NoProfile -NonInteractive -File /opt/brewops/BrewOpsHealth.ps1 >> /var/log/brewops-cron.log 2>&1`. Cron has no notion of missed runs, no exit-code handling, and mails or loses output unless you redirect it as shown. systemd timers are the better default on current distributions, but you will meet cron everywhere.

### 4.5 Evidence: transcripts, structured logs and rotation

When a job fails at 02:00, you debug it at 09:00 from whatever it left behind. Two kinds of evidence are cheap and complementary.

**Transcripts.** `Start-Transcript -Path file.txt` records everything that appears in the session: commands, output and errors written to the host, with a header listing user, machine, PowerShell version and the exact command line (section 7.3 shows one). Stop with `Stop-Transcript`. A transcript is a raw diary for humans. It is excellent for "what did this script print before it died?", and it is also a security control (C07-L19 will use the same idea through Group Policy). Limits: it records only what goes through the PowerShell host, so output of a child process that wrote straight to a file or another console is missing; and it grows without bound unless you prune it.

**Structured logs.** A **structured log** is one machine-readable record per event, with fixed fields. We write **JSON Lines** (`.jsonl`): one compact JSON object per line.

```json
{"ts":"2026-11-16T12:45:40.2490694Z","level":"WARN","runId":"4fa062ca","host":"BREW-SRV01","message":"Another run holds the lock; exiting","data":{"lock":"D:\\brewops\\health.lock"}}
```

Why this shape: the timestamp is UTC in ISO 8601 (`o` format) so logs from machines in different time zones sort correctly; `runId` ties together all lines of one run (a **correlation ID**); `level` allows filtering; `data` carries details without breaking the format. Later you can answer questions with one line of PowerShell: `Get-Content log.jsonl | ConvertFrom-Json | Where-Object level -eq 'ERROR'`. Plain-text logs force you to guess the format with regular expressions.

**Rotation.** A log that is never trimmed eventually fills the disk, and a full disk breaks the job that was supposed to warn you about full disks. **Log rotation** means starting a new file regularly (daily file names such as `brewops-20261116.jsonl`) and deleting files older than a retention period (14 days in our script). PowerShell can do it in four lines (see the script in section 7.2). On Linux, if you log to the journal only, `journald` rotates for you.

### 4.6 Locks: do not run over yourself

Schedules overlap more often than you expect: a run that normally takes five minutes takes an hour because the API is slow, and the next trigger fires. Two copies then write the same report, hit the API twice as hard, or, for a cleanup job, delete files the other copy is reading. The cure is a **lock**: a resource only one process can own at a time. If you cannot get it, you are the second copy and you stop.

The Task Scheduler setting `-MultipleInstances IgnoreNew` already refuses to start a second instance of the same *task*. It does not help when someone starts the script by hand while the task is running, or when two different tasks run it, or on Linux. A lock inside the script covers all cases. There are three common mechanisms:

- **An exclusive file handle.** Open a lock file with sharing disabled: `[IO.File]::Open($path, 'OpenOrCreate', 'ReadWrite', 'None')`. A second process that tries the same gets an `IOException`. The operating system releases the handle if the process dies, so a crash cannot leave a stale lock. This works the same on Windows and Linux, which is why BrewOps uses it.
- **A named mutex.** `New-Object System.Threading.Mutex($false, 'Global\BrewOpsHealth')` is a system-wide lock on Windows. On Linux the scope of a .NET named mutex differs (it can be limited to a user or session), so prefer the file approach when the script must behave the same on both platforms.
- **A lock file you create and delete** (`if (Test-Path lock) { exit 3 }`, then `New-Item lock`). Simple, and dangerous: if the script is killed, the lock file stays and the job never runs again; and two copies can both pass `Test-Path` before either creates the file. Avoid it unless you also store a process ID and check that it is alive.

### 4.7 Background work: jobs and thread jobs

Sometimes one script must do several slow things at once: ask ten servers for their disk space, call three APIs. PowerShell has **jobs** for this. Their command set is the same for every type of job:

- `Start-Job -ScriptBlock { ... }` starts the script block in a **new PowerShell process** and returns a job object immediately. The process is separate, so a crash in it does not harm your session. The price: starting a process takes time (seconds on a busy machine), and the objects you get back are **deserialised copies**, not live objects: they have properties but no methods, and their type name begins with `Deserialized.`. In Windows PowerShell 5.1 and PowerShell 7 alike, a job cannot see your variables; pass values with `-ArgumentList` and `param()` or with `$using:name`.
- `Start-ThreadJob` (PowerShell 7 includes it; in Windows PowerShell 5.1 you install the `ThreadJob` module from the PowerShell Gallery) runs the script block in a **new thread inside the same process**. It starts in milliseconds and uses little memory, which makes it right for many short tasks. Because it shares the process, a thread job can see `$using:` variables cheaply, but it also shares the process's fate and its current directory and environment variables. Use `-ThrottleLimit` to bound concurrency. For simple fan-out in PowerShell 7 you can also write `ForEach-Object -Parallel`.
- `Wait-Job -Timeout 30` blocks until the jobs finish or the time limit passes. **Always set a timeout** in unattended code.
- `Receive-Job` collects output (and, with the default error preference, re-emits the job's errors into your error stream); `-Keep` leaves the output readable again; `-AutoRemoveJob -Wait` waits and cleans up in one step.
- `Get-Job`, `Remove-Job`, `Stop-Job` list, delete and cancel jobs. Jobs live only as long as the session that started them. A job is **not** a way to survive logoff or a reboot; for that, use a scheduled task or service.

A job ends in a state: `Completed`, `Failed` (a terminating error occurred; the reason is in `$job.ChildJobs[0].JobStateInfo.Reason`), `Stopped` or `Blocked`. Always look at the state before trusting the output: an empty output from a `Failed` job looks the same as "nothing to report".

### Key terms

- **Unattended run:** a run started by a scheduler or service manager with no person present.
- **Principal:** the identity (account, logon type, privilege) a scheduled task runs under.
- **gMSA:** a group managed service account whose password Active Directory generates and rotates for you.
- **Exit code:** the integer a process returns; 0 conventionally means success.
- **Transcript:** a text recording of a PowerShell session made with `Start-Transcript`.
- **Structured log (JSON Lines):** one JSON object per line with fixed fields such as `ts`, `level` and `runId`.
- **Correlation ID:** an identifier carried on every log line of one run so they can be found together.
- **Lock:** an exclusive resource a process must own to proceed, used to prevent overlapping runs.
- **Job / thread job:** background work in a separate process (`Start-Job`) or a thread of the same process (`Start-ThreadJob`).

## 5. Architecture and working principles

What happens at 02:00 on the Windows server when the BrewOps task fires:

1. **The Task Scheduler service** (`Schedule`) evaluates triggers. At 02:00 the daily trigger matches. It checks the settings: is an instance already running (`MultipleInstances`)? Is the machine on battery? If the machine was off at 02:00 and `-StartWhenAvailable` is set, the task is queued the next time it can run.
2. **A session for the principal** is created. For a gMSA or `SYSTEM` that is a non-interactive service-style session; for `Interactive` it is the logged-on user's session. The account's token, not yours, decides which files and network resources are reachable.
3. **The action starts** `pwsh.exe -NoProfile -NonInteractive -File wrapper.ps1 ...`. The task records the process start in its history (event 100 "task started" and 200 "action started" in the `Microsoft-Windows-TaskScheduler/Operational` log, section 7.3).
4. **The wrapper** starts a transcript, calls the health script and remembers `$LASTEXITCODE`.
5. **The health script** tries to take the lock. If it fails: log `WARN`, exit 3. If it succeeds: it writes `INFO` lines, performs the checks, writes the JSON report, rotates old logs and chooses the exit code from the worst check.
6. **The `finally` blocks** release the lock (the handle is closed) and stop the transcript, even when an error occurred.
7. **The process exits** with the code. The scheduler records the action completion (event 201 with the result code) and stores it as `LastTaskResult`, where monitoring and humans can read it. Event 102 marks the task completed.
8. **Evidence remains:** the report, the JSONL log, the transcript and the task history, each answering a different question (what was found, what happened step by step, what was printed, did the scheduler start it).

On Linux the chain is systemd timer, then service unit, then `pwsh`, then the same script; stdout lands in the journal, the exit code in `systemctl status`, and the same lock and report files are produced. A single design rule holds the whole thing together: **the script owns its own safety** (lock, logging, exit codes); the scheduler only starts it. Then the script behaves identically under Task Scheduler, systemd, cron, a CI job or your terminal.

## 6. Real-world engineering examples

Illustrative scenarios.

- **The backup check that passed for six weeks while failing.** A nightly script checked that last night's backup file existed. It was scheduled with `-Command`, and a final `Write-Warning` had been added to report missing files, but the last statement of the script always succeeded, so the exit code was 0 every night. The task showed "last result: 0x0" while the backups were missing. Switching to `-File` and `exit 2` on a missing file made the failure visible the same night.
- **The report that doubled the load.** A report job normally took four minutes. After a database slowdown it took forty, and the next five triggers started on top of it. The API fell over under eleven concurrent runs of the same report. An exclusive lock plus `-MultipleInstances IgnoreNew` limited the damage to one slow report, and the log's `Another run holds the lock` lines were the first sign of the slowdown.
- **The job that worked as an administrator.** A cleanup task ran as `SYSTEM`. When the security team removed that right, nothing reported a problem for weeks because the script swallowed access-denied errors. Moving to a gMSA with explicit rights on one folder, and making `Remove-Item` errors terminating, gave a clear error on the first night and a smaller blast radius.
- **The password that expired.** A service-account password was stored in each task. After a mandatory rotation, forty tasks across twelve servers failed with result `0x8007052E` ("logon failure") at the same hour. The team's fix was a gMSA, so that rotation became automatic.
- **Fan-out that took longer than serial.** An engineer used `Start-Job` to query 200 servers, one job each. The machine spent minutes starting 200 processes. With `Start-ThreadJob -ThrottleLimit 20` the same work finished in a fraction of the time and memory, because threads are cheap and the throttle bounded the load.

## 7. Technical demonstration

Everything below was run on Windows 11 with Windows PowerShell 5.1.26100.9711, as a standard (non-administrator) user. PowerShell 7 was not installed on the authoring machine; the commands are identical with `pwsh` except where noted. In the outputs, the machine name is replaced by `BREW-LAP01` and the user profile path is shortened.

### 7.1 Exit codes with `-File` and `-Command`

Four tiny scripts: `exit7.ps1` contains `exit 7`; `throws.ps1` contains `throw "boom"`; `falls.ps1` prints text and then runs a failing `Get-Item` with `-ErrorAction SilentlyContinue`; `nonterm.ps1` runs `Get-Item C:\nope` with no error handling. Each was run as `powershell.exe -NoProfile -NonInteractive -File <script>` and the process exit code read from `$LASTEXITCODE`:

```text
-File    exit7.ps1   -> exit 7
-File    throws.ps1  -> exit 1
-File    falls.ps1   -> exit 0
-File    nonterm.ps1 -> exit 0
-Command exit7.ps1   -> exit 1      (powershell.exe -Command "& 'exit7.ps1'")
-Command throws.ps1  -> exit 1
```

Reading it: with `-File` your own `exit 7` arrives intact. A script that prints a red error with no `throw` still ends with 0 (`nonterm.ps1`): a scheduler would call that a success. With `-Command` the 7 is flattened to 1. The lesson is to use `-File`, set `$ErrorActionPreference = 'Stop'` and choose your own exit codes.

### 7.2 The unattended script: log, lock, report, exit code

The reference script is `files/BrewOpsHealth.ps1` in the lab. Its skeleton, with the parts this lesson is about (the full file is in the lab):

```powershell
$ErrorActionPreference = 'Stop'
$runId   = [guid]::NewGuid().ToString('N').Substring(0, 8)
$logFile = Join-Path $logDir ('brewops-{0:yyyyMMdd}.jsonl' -f (Get-Date))

function Write-BrewLog {
    param([string]$Level, [string]$Message, [hashtable]$Data = @{})
    $entry = [ordered]@{ ts = (Get-Date).ToUniversalTime().ToString('o'); level = $Level
                         runId = $runId; host = [Environment]::MachineName; message = $Message; data = $Data }
    [IO.File]::AppendAllText($logFile, ($entry | ConvertTo-Json -Compress -Depth 4) + [Environment]::NewLine)
}

try {
    try   { $lock = [IO.File]::Open($lockPath, 'OpenOrCreate', 'ReadWrite', 'None') }
    catch [IO.IOException] { Write-BrewLog WARN 'Another run holds the lock; exiting'; exit 3 }
    # ... checks, report, rotation; $exitCode chosen from the worst check ...
}
catch   { $exitCode = 4; Write-BrewLog ERROR 'Unexpected error' @{ error = $_.Exception.Message } }
finally { if ($lock) { $lock.Dispose() } }
exit $exitCode
```

Points to notice: `[IO.File]::AppendAllText` appends atomically-enough for one writer and does not hold the file open; `ConvertTo-Json -Compress` produces one line; the lock is opened with sharing mode `None`; and `exit 3` inside the `catch` is reached before the lock exists, so there is nothing to release.

Running it once with no orders-api listening (the health URL refuses connections):

```text
> powershell.exe -NoProfile -NonInteractive -File BrewOpsHealth.ps1 -WorkDir $env:TEMP\c07-try
> $LASTEXITCODE
2
```

The log, one JSON object per line (`host` and path shortened):

```text
{"ts":"2026-11-16T12:36:38.8357142Z","level":"INFO","runId":"505a6fff","host":"BREW-LAP01","message":"Run started","data":{"minFreePercent":10,"psVersion":"5.1.26100.9711"}}
{"ts":"2026-11-16T12:36:43.3560772Z","level":"INFO","runId":"505a6fff","host":"BREW-LAP01","message":"Report written","data":{"path":"...\\reports\\health-20261116-180643-505a6fff.json","status":"Critical"}}
{"ts":"2026-11-16T12:36:43.4122100Z","level":"INFO","runId":"505a6fff","host":"BREW-LAP01","message":"Run finished","data":{"status":"Critical","exitCode":2}}
```

and the report:

```json
{
    "schemaVersion":  1,
    "runId":  "505a6fff",
    "host":  "BREW-LAP01",
    "generatedUtc":  "2026-11-16T12:36:43.3269009Z",
    "status":  "Critical",
    "checks":  [
                   { "name":  "disk:C:\\", "state":  "OK", "detail":  "59 percent free" },
                   { "name":  "orders-api", "state":  "Critical", "detail":  "Unable to connect to the remote server" }
               ]
}
```

(The real output spreads each check over several lines; they are folded here to save space.) The five seconds between the first and second log line is the HTTP timeout: a script that talks to the network must always set a timeout, or an unreachable server stalls the whole run until the scheduler's limit. The exit code 2 came from the Critical `orders-api` check.

### 7.3 Registering the scheduled task

The lab's `solution.ps1` builds the four parts and registers the task (shortened here; paths are quoted in the real file):

```powershell
$exe       = (Get-Command pwsh -ErrorAction SilentlyContinue).Source
if (-not $exe) { $exe = (Get-Command powershell.exe).Source }       # fall back to 5.1
$action    = New-ScheduledTaskAction -Execute $exe -Argument '-NoProfile -NonInteractive -File "C:\...\Invoke-BrewOpsScheduled.ps1" -ScriptPath "C:\...\BrewOpsHealth.ps1" -WorkDir "C:\...\work"'
$trigger   = New-ScheduledTaskTrigger -Daily -At 2:00am
$principal = New-ScheduledTaskPrincipal -UserId ([Security.Principal.WindowsIdentity]::GetCurrent().Name) -LogonType Interactive -RunLevel Limited
$settings  = New-ScheduledTaskSettingsSet -MultipleInstances IgnoreNew -ExecutionTimeLimit (New-TimeSpan -Minutes 30) -StartWhenAvailable
Register-ScheduledTask -TaskName 'BrewOps-NightlyHealth' -TaskPath '\BrewOpsLab\' -Action $action -Trigger $trigger -Principal $principal -Settings $settings -Force
Start-ScheduledTask -TaskPath '\BrewOpsLab\' -TaskName 'BrewOps-NightlyHealth'
```

On the authoring machine, a standard user could register a task for themselves with the `Interactive` logon type without administrator rights, which is why the lab is runnable on a laptop. `Password` and `ServiceAccount` principals (a service account, `SYSTEM`, a gMSA) need an elevated session and were not run. Reading the result a few seconds later:

```text
> Get-ScheduledTask -TaskPath '\BrewOpsLab\' -TaskName 'BrewOps-NightlyHealth' | Format-List TaskName, TaskPath, State
TaskName : BrewOps-NightlyHealth
TaskPath : \BrewOpsLab\
State    : Ready

> (Get-ScheduledTask -TaskPath '\BrewOpsLab\' -TaskName 'BrewOps-NightlyHealth').Principal | Format-List UserId, LogonType, RunLevel
UserId    : student
LogonType : Interactive
RunLevel  : Limited

> Get-ScheduledTaskInfo -TaskPath '\BrewOpsLab\' -TaskName 'BrewOps-NightlyHealth' | Format-List LastRunTime, LastTaskResult, NextRunTime, NumberOfMissedRuns
LastRunTime        : 16-11-2026 18:14:44
LastTaskResult     : 0
NextRunTime        : 17-11-2026 02:00:00
NumberOfMissedRuns : 0
```

`LastTaskResult : 0` is the exit code of the process. A non-zero result is shown by the scheduler as a hexadecimal HRESULT in the GUI (for example `0x2` for our code 2), and `0x8007052E`-style values are Windows errors such as a logon failure. The task history, read from the `Microsoft-Windows-TaskScheduler/Operational` log (enabled on this machine; on some servers it is disabled and you turn it on in Task Scheduler), shows the lifecycle with event IDs 100 (task started), 200 (action started), 201 (action completed) and 102 (task completed) between 18:14:44 and 18:15:11: the run took about 27 seconds, mostly Windows PowerShell start-up.

```powershell
Get-WinEvent -FilterHashtable @{ LogName = 'Microsoft-Windows-TaskScheduler/Operational'; StartTime = (Get-Date).AddHours(-1) } |
    Where-Object { $_.Message -match 'BrewOps-NightlyHealth' } |
    Sort-Object TimeCreated | Select-Object TimeCreated, Id
```

The transcript written by the wrapper script is short, because the health script wrote its detail to its own log rather than to the host (header lines trimmed):

```text
**********************
Windows PowerShell transcript start
Start time: 20261116181509
Username: BREW\student
Machine: BREW-LAP01 (Microsoft Windows NT 10.0.26200.0)
Host Application: C:\WINDOWS\System32\WindowsPowerShell\v1.0\powershell.exe -NoProfile -NonInteractive -File ...\Invoke-BrewOpsScheduled.ps1 -ScriptPath ...\BrewOpsHealth.ps1 -WorkDir ...\work -HealthUrl http://localhost:3000/healthz
PSVersion: 5.1.26100.9711
**********************
BrewOpsHealth exit code: 0
**********************
Windows PowerShell transcript end
End time: 20261116181511
**********************
```

The "Host Application" line is what proves the task really ran with `-NoProfile -NonInteractive -File`.

### 7.4 Simulating an overlapping run

To see the lock work, the lab runs the script in the background with `-HoldSeconds 12` (it sleeps while holding the lock), waits four seconds, and runs a second copy in the foreground:

```text
Overlap test: second run exit code 3 (expected 3), first run exit code 0
```

The log shows both runs interleaved, told apart by `runId`: the first run started, the second said `Another run holds the lock; exiting`, and the first completed normally:

```text
{"ts":"2026-11-16T12:45:35.1053980Z","level":"INFO","runId":"43a4452f", ... "message":"Run started" ...}
{"ts":"2026-11-16T12:45:40.2490694Z","level":"WARN","runId":"4fa062ca", ... "message":"Another run holds the lock; exiting","data":{"lock":"...\\work\\health.lock"}}
{"ts":"2026-11-16T12:45:47.8379877Z","level":"INFO","runId":"43a4452f", ... "message":"Report written", ... "status":"OK" ...}
{"ts":"2026-11-16T12:45:47.9287975Z","level":"INFO","runId":"43a4452f", ... "message":"Run finished", ... "exitCode":0 ...}
```

### 7.5 Jobs: results, deserialised objects and failures

Three `Start-Job` jobs, each sleeping three seconds and returning a custom object, collected with `Wait-Job` and `Receive-Job`:

```powershell
$jobs = 'web01','web02','web03' | ForEach-Object {
    Start-Job -Name $_ -ArgumentList $_ -ScriptBlock { param($n) Start-Sleep 3; [pscustomobject]@{ Server = $n; Disk = Get-Random -Minimum 20 -Maximum 80 } }
}
$null = $jobs | Wait-Job -Timeout 30
$res  = $jobs | Receive-Job -AutoRemoveJob -Wait
```

```text
Id Name  State
-- ----  -----
 1 web01 Completed
 3 web02 Completed
 5 web03 Running

elapsed 38.3s

Server Disk PSComputerName
------ ---- --------------
web01    60 localhost
web02    37 localhost
web03    79 localhost

Deserialized.System.Management.Automation.PSCustomObject
```

Three things to see. The jobs have odd IDs (1, 3, 5) because each job owns a hidden child job. `web03` was still `Running` at the moment the table was printed, which is why you wait before you look. And the whole thing took **38 seconds for three 3-second tasks**: on this busy laptop each `Start-Job` spent about ten seconds starting a new Windows PowerShell process, while the sleeping itself was three seconds. That is the cost of process-based jobs, and the reason thread jobs exist. The returned objects are `Deserialized.` copies with the extra `PSComputerName` property.

A failed job:

```powershell
$j = Start-Job { throw 'disk gone' }
$null = Wait-Job $j
$j.State                                           # Failed
$j.ChildJobs[0].JobStateInfo.Reason.Message        # disk gone
Receive-Job $j -ErrorAction SilentlyContinue -ErrorVariable ev    # no output; $ev[0] is 'disk gone'
```

```text
Failed
disk gone
error var: disk gone
```

`Start-ThreadJob` is not part of Windows PowerShell 5.1: on the authoring machine `Get-Command Start-ThreadJob` returned `False`, as expected. The syntax in PowerShell 7 is identical:

```powershell
$jobs = 1..20 | ForEach-Object { Start-ThreadJob -ThrottleLimit 5 -ArgumentList $_ -ScriptBlock { param($i) Start-Sleep -Milliseconds 200; $i * $i } }
$jobs | Wait-Job -Timeout 60 | Receive-Job -AutoRemoveJob -Wait
```

The expected result is the squares of 1 to 20 (in completion order, not necessarily sorted) in about one second rather than the ten-plus seconds of twenty processes. This particular snippet was not executed here.

### 7.6 The Linux side (not run here)

On the Ubuntu VM you copy the two files from the lab's `files/linux/` folder to `/etc/systemd/system/`, the script to `/opt/brewops/`, create the `brewops` user and enable the timer. These commands are standard systemd usage and were not run on the authoring machine:

```bash
sudo useradd --system --home /var/lib/brewops --create-home --shell /usr/sbin/nologin brewops
sudo systemctl daemon-reload
sudo systemctl enable --now brewops-health.timer
systemctl list-timers brewops-health.timer
sudo systemctl start brewops-health.service     # run it now
systemctl status brewops-health.service         # exit status and last lines
journalctl -u brewops-health.service --since today
```

`systemctl list-timers` shows `NEXT` (the next 02:00 plus up to five minutes of random delay) and `LAST`. After a manual start, `status` shows `Active: inactive (dead)` with `status=0/SUCCESS` for a healthy run, and the journal contains whatever the script wrote to standard output. Our reference script logs to a file, so the journal will show only PowerShell's own messages; to see structured lines in the journal, also write each JSON line with `Write-Output` when `$IsLinux` is true.

## 8. Hands-on lab

The full lab is in [`../labs/LAB16_Nightly_Health_Report_On_Two_Platforms/README.md`](../labs/LAB16_Nightly_Health_Report_On_Two_Platforms/README.md). Summary:

- **Starting state:** `setup.ps1` copies the reference BrewOps scripts to `%TEMP%\c07-lab16\bin` and starts a stub orders-api on port 3000 that answers `/healthz` with 200.
- **Your task:** register `BrewOps-NightlyHealth` (daily 02:00, `-NoProfile -NonInteractive -File`, overlap policy `IgnoreNew`, 30-minute limit), trigger it by hand, read its result, report, log and transcript, then simulate an overlapping run and prove the second copy exits with code 3. Optional on the Ubuntu VM: install the systemd timer and read the journal. Optional in the domain lab: register the task under a gMSA.
- **Validation:** `check.ps1` prints `PASS`/`FAIL` lines for the task definition, last result, report content, JSON log validity, transcript, overlap evidence and lock release. `solution.ps1` is the reference solution.
- **Cleanup:** `cleanup.ps1` unregisters the task, stops the stub and deletes the folder.
- **Automation level:** `partial`. The scripts are PowerShell, not Bash. The Windows half ran for real (see the README for what was verified); the systemd timer and the gMSA need VMs.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| Task "runs" but nothing happens; last result `0x1` | The script threw immediately (wrong path, syntax error, missing module) | Run the exact command line from the action in a console as the task's account, with `-NonInteractive`; add a transcript in a wrapper; use full paths |
| Works in my console, fails as the task | Different account, profile, working directory or environment (section 4.1) | Test with the task's account; use absolute paths; never rely on `$PROFILE`, mapped drives or `Set-Location` |
| `LastTaskResult` `0x8007052E` | Logon failure: password changed, account locked or wrong logon type | Re-register with the right credentials, or move to a gMSA |
| Result `0x41301` | Task is currently running (not an error) | Wait; if it stays for hours add an execution time limit and a timeout to every network call |
| Result `0x41303` | Task has never run yet | Trigger it, or check the trigger and `-StartWhenAvailable` |
| Result `0x800710E0` | The scheduler refused to start a new instance (`IgnoreNew`) while one was running | Intended; investigate why the previous run is slow |
| Result `0xC000013A` | The process was terminated (for example by the execution time limit or `Stop-ScheduledTask`) | Find why it ran past its limit |
| Task runs only when I am logged in | Logon type `Interactive` | Use a principal with `-LogonType Password` or `ServiceAccount` (gMSA) |
| Nothing in the report folder; no error anywhere | The script swallowed errors (`SilentlyContinue`) and exited 0 | `$ErrorActionPreference = 'Stop'`, catch, log, non-zero exit |
| The script never runs again after a crash | A lock file that was created and not removed | Use the exclusive file handle, which the OS releases when the process dies |
| `systemctl status` shows `failed` for warnings | Exit code 1 is treated as failure | `SuccessExitStatus=1` in the service |
| Timer never fires | You enabled the `.service` instead of the `.timer`, or forgot `daemon-reload` | `systemctl enable --now name.timer`; `systemctl list-timers` |
| `pwsh: command not found` in the unit | Minimal `PATH` or `pwsh` not installed | Use `/usr/bin/pwsh`; check with `command -v pwsh` |
| `Receive-Job` returns nothing | The job `Failed`, or the script block used a variable from the caller | Check `$job.State` and `$job.ChildJobs[0].JobStateInfo.Reason`; pass values with `-ArgumentList` or `$using:` |
| `Start-ThreadJob` is not recognised in Windows PowerShell | Module not installed | Use PowerShell 7, or `Install-Module ThreadJob` (PowerShellGet) |
| Log grows without limit | No rotation | Daily files plus deletion by age (section 7.2) |

**General debugging recipe.** (1) Read `LastTaskResult` and the task history. (2) Open the newest transcript and log line for that `runId`. (3) Reproduce with the exact command line and the task's account. (4) Only then change the script.

## 10. Best practices

- **Own your safety in the script**, not in the scheduler: lock, timeout, logging and exit codes work wherever the script runs.
- **Run as a dedicated identity with least privilege**: a gMSA on Windows domains, an unprivileged system user on Linux. Never a person's account; avoid `SYSTEM` unless required.
- **Use `-NoProfile -NonInteractive -File`**, absolute paths, and never `-ExecutionPolicy Bypass` as a habit.
- **Bound everything:** task execution time limit, HTTP and `Wait-Job` timeouts, retention on logs and transcripts.
- **Log in UTC, in JSON, with a run ID**, and log both the start and the end of a run, so "no end line" means the run died.
- **Define exit codes once**, document them in the script header and the README, and map them in the scheduler (`SuccessExitStatus` on systemd).
- **Treat warnings as data:** exit 1 for "worked but noticed something" lets alerting distinguish the cases.
- **Test the failure paths on purpose:** hold the lock, break the URL, fill a temp disk, then confirm the evidence is good enough to debug at 09:00.
- **Never put secrets in task arguments, scripts or logs.** Anyone who can read the task definition can read its arguments. Use a secret store (C07-L11) or the account's own identity.
- **Keep the scheduled definition in code** (a script like `solution.ps1` or an exported XML) so a rebuilt server gets the same task.

## 11. Knowledge check

1. **(Multiple choice)** A scheduled task runs `powershell.exe -Command "& C:\BrewOps\Health.ps1"` and the script ends with `exit 2`. What does Task Scheduler record as the result? a) 0 b) 1 c) 2 d) 0x8007052E
2. **(Conceptual)** Explain why a gMSA is better than a normal service account for a nightly task, and name one thing that still has to be done by a person.
3. **(Scenario)** A health-check task shows `LastTaskResult 0x0` every night, yet the report folder has been empty for three weeks. The script ends with a `foreach` that calls `Get-Item` with `-ErrorAction SilentlyContinue`. Explain how this is possible and give two fixes.
4. **(Output interpretation)** After a run, `journalctl -u brewops-health.service` shows `brewops-health.service: Main process exited, code=exited, status=1/FAILURE` and the unit is `failed`, although the report says status Warning and the script is working as designed. What single line fixes it, and in which file?
5. **(Practical)** Write the four PowerShell statements that create a task action, a trigger, a settings set and register the task `Nightly` in the folder `\Brewbase\` to run `C:\BrewOps\Run.ps1` every day at 03:30 with PowerShell 7, ignoring a second start while one is running and stopping after 20 minutes. (Use the current user as the principal.)
6. **(Scenario)** Two operators start the cleanup script by hand within a minute of each other, and the scheduled task fires in between. Name two mechanisms that stop the copies from overlapping and say which one still protects you when the script is started by hand.
7. **(Output interpretation)** What will this print, and why does the second line not show `Server` as a live object with methods? `$j = Start-Job { [pscustomobject]@{ Server = 'web01' } }; $r = Wait-Job $j | Receive-Job; $r.Server; $r.PSObject.TypeNames[0]`
8. **(Decision)** You must run a read-only query against 200 servers from one script, each taking about two seconds. Choose between `Start-Job`, `Start-ThreadJob -ThrottleLimit 20` and a plain `foreach` loop, and defend the choice with the time and memory cost of each.

Answers with explanations: [`../exercises/L16_answers.md`](../exercises/L16_answers.md)

## 12. Practical assignment

**Make the Brewbase stuck-order sweeper safe to run at night.** The lab's `setup.ps1` gives you `assignment\Sweep-StuckOrders.ps1` and a sample `orders.json` standing in for the API (two PENDING orders older than 30 minutes, one recent, one confirmed). The starter "cancels" stuck orders by appending to a CSV. It works interactively but has no logging, no lock, no `-WhatIf` and always exits 0. Turn it into an unattended job and schedule it.

**Acceptance criteria** (checked by running your solution, not by reading it):

- Runs with `-NoProfile -NonInteractive -File`; every path is absolute or derived from `$PSScriptRoot` or a parameter.
- Writes JSON Lines to `<WorkDir>\logs\sweep-yyyyMMdd.jsonl` with `ts` (UTC ISO 8601), `level`, `runId` and `message` on every line, and logs the start and the end of the run.
- Takes an exclusive lock; a second copy started while the first is running exits with code 3 and logs a `WARN` line.
- Exit codes: 0 nothing stuck, 1 stuck orders found (cancelled, or would be cancelled under `-WhatIf`), 3 another run is active, 4 unexpected error (for example the input file is missing), and never 0 on an error.
- Supports `-WhatIf` (nothing is written to the CSV; the log says what would have happened).
- Registered as a task `\Brewbase\Sweep-StuckOrders`, daily at 03:30, `IgnoreNew`, 15-minute limit; `Get-ScheduledTaskInfo` shows `LastTaskResult` 1 after you start it once with stuck orders present.
- Logs older than 7 days are deleted by the script.

Hints (open only after a real attempt): [`../exercises/L16_hints.md`](../exercises/L16_hints.md) · Reference solution (open last): [`../exercises/L16_solution.md`](../exercises/L16_solution.md)

## 13. Lesson summary

- Unattended runs lose the console, profile, working directory, your identity and your attention. Design the script for that world.
- Start PowerShell with **`-NoProfile -NonInteractive -File`**; use full paths; do not bypass the execution policy out of habit.
- **Exit codes are the contract** with the scheduler. `-File` passes your `exit` value; `-Command` flattens it; a script that only prints errors still exits 0.
- On Windows a task has an **action, trigger, principal and settings**; choose the logon type deliberately, set `-MultipleInstances IgnoreNew` and an execution time limit, and prefer a **gMSA** as the run-as account.
- On Linux use a **systemd timer** and a `Type=oneshot` service with an unprivileged `User=`, `Persistent=true` and `SuccessExitStatus` for warning codes; cron is simpler but weaker.
- Leave evidence: a **transcript** for what was printed, **JSON Lines** logs with UTC time, level and run ID, and **rotation**.
- Prevent overlap with an **exclusive file handle**; avoid check-then-create lock files.
- **Jobs** run in a separate process and return deserialised objects; **thread jobs** are lighter threads (PowerShell 7 or the `ThreadJob` module). Always wait with a timeout and check the job state.

## 14. Further learning

Optional. This lesson is complete without these.

- [PowerShell documentation](https://learn.microsoft.com/en-us/powershell/) (Microsoft): the reference for `about_Jobs`, `Start-Transcript` and the ScheduledTasks module cmdlets.
- [Windows Server documentation](https://learn.microsoft.com/en-us/windows-server/) (Microsoft): covers Task Scheduler and group managed service accounts in the identity and management sections.
