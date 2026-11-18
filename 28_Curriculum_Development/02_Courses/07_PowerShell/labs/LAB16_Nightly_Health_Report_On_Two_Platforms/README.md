# C07-LAB16 Nightly health report on two platforms

> Lesson: [C07-L16 Scheduling and running unattended](../../lessons/L16_Scheduling_And_Running_Unattended.md) · Tier: `local-vm` · Cost: free · About 120 minutes · Status: draft · Automation: `partial`

## Objective

Schedule the BrewOps health report nightly on Windows (Task Scheduler) and on Ubuntu (systemd timer), with a transcript, JSON logs, rotation and a lock. Trigger it by hand, then simulate an overlapping run and prove the second copy exits with code 3. Finally make a second script (the stuck-order sweeper) safe to run unattended.

## Environment and cost

- **Windows half:** any Windows 10 or 11 machine or Windows Server, Windows PowerShell 5.1 or PowerShell 7. No administrator rights are needed (the task runs as you, with the `Interactive` logon type). Free.
- **Linux half (manual):** Ubuntu Server 24.04 VM with PowerShell 7 installed (C07-L01) and systemd.
- **gMSA half (manual, optional):** the domain lab from C03 with a Windows Server that can create a gMSA.

## Prerequisites

C07-L16 read; the scripts in `files/` copied (the lab folder is self-contained). Port 3000 on localhost must be free.

## Tools and versions

Recorded run: Windows 11, Windows PowerShell 5.1.26100.9711. PowerShell 7 was not installed on the authoring machine, so the PowerShell 7 and Linux parts are unverified. The solution uses `pwsh` automatically if it finds it.

## What you will build (sketch)

```text
%TEMP%\c07-lab16\
  bin\BrewOpsHealth.ps1          the unattended script (log, lock, report, exit code)
  bin\Invoke-BrewOpsScheduled.ps1  wrapper: transcript + exit code passthrough
  bin\Start-StubApi.ps1          stand-in for orders-api /healthz on port 3000
  work\logs\brewops-<date>.jsonl   JSON Lines log
  work\reports\health-*.json       the report
  work\transcripts\run-*.txt       transcripts
  work\health.lock                 the lock file
  assignment\Sweep-StuckOrders.ps1 + orders.json   practical assignment starter
Task Scheduler: \BrewOpsLab\BrewOps-NightlyHealth
```

## Steps

Run the scripts from this folder in a PowerShell window: `powershell.exe -NoProfile -File .\setup.ps1` (or `pwsh -File`). If your execution policy blocks them, see Troubleshooting.

1. **Set up.**

   ```powershell
   .\setup.ps1
   ```

   Expected: `Stub orders-api answers HTTP 200 on port 3000`, then the lab folder and assignment paths. Why: the health script needs something to check, and the stub makes the lab offline.

2. **Read the reference script** `files\BrewOpsHealth.ps1`. Find the lock, the JSON log function, the exit-code logic and the rotation. Run it once by hand and check `$LASTEXITCODE`:

   ```powershell
   powershell.exe -NoProfile -NonInteractive -File "$env:TEMP\c07-lab16\bin\BrewOpsHealth.ps1" -WorkDir "$env:TEMP\c07-lab16\work"
   $LASTEXITCODE        # 0 with the stub running
   ```

3. **Register the task** (write it yourself first; `solution.ps1` is the reference). Requirements: path `\BrewOpsLab\`, name `BrewOps-NightlyHealth`, daily 02:00, `-NoProfile -NonInteractive -File` on `Invoke-BrewOpsScheduled.ps1` with `-ScriptPath`, `-WorkDir` and `-HealthUrl`, `-MultipleInstances IgnoreNew`, 30-minute time limit.

4. **Trigger it** with `Start-ScheduledTask`, wait until `State` is `Ready`, and read `Get-ScheduledTaskInfo ... | Select LastTaskResult`. Expected: `0`. Open the newest report, log and transcript.

5. **Simulate an overlap:** start one copy with `-HoldSeconds 12` in a hidden window, wait four seconds, run a second copy in the foreground. Expected: second exit code `3`, a `WARN` line `Another run holds the lock; exiting` in the log.

6. **Read the task history:**

   ```powershell
   Get-WinEvent -FilterHashtable @{ LogName='Microsoft-Windows-TaskScheduler/Operational'; StartTime=(Get-Date).AddMinutes(-15) } |
       Where-Object Message -match 'BrewOps-NightlyHealth' | Sort-Object TimeCreated | Select-Object TimeCreated, Id
   ```

   Expected: events 100, 200, 201, 102 for the run (the log may need enabling on servers).

7. **Break it on purpose** and watch the evidence: stop the stub (create `%TEMP%\c07-lab16\stub.stop`), run the task again; expect `LastTaskResult` 2 and a `Critical` report. Then restart the stub with `setup.ps1`.

8. **Linux half (manual).** On the Ubuntu VM copy `BrewOpsHealth.ps1` to `/opt/brewops/`, `files/linux/*.service` and `*.timer` to `/etc/systemd/system/`, create the `brewops` user, then `sudo systemctl daemon-reload && sudo systemctl enable --now brewops-health.timer`, start the service by hand and read `systemctl status` and `journalctl -u brewops-health.service`. Run two copies at once to see exit code 3 on Linux (the lock behaves the same). Set `-HealthUrl` to a reachable endpoint or accept exit code 2.

9. **gMSA (optional, domain lab).** After an administrator creates `svc-brewops`, register the same task with `New-ScheduledTaskPrincipal -UserId 'BREWBASE\svc-brewops$' -LogonType Password -RunLevel Limited` and run it as an elevated user.

10. **Assignment.** Complete the practical assignment in the lesson with `assignment\Sweep-StuckOrders.ps1`.

## Validation

```powershell
.\check.ps1
```

It prints `PASS` or `FAIL` per check and exits 1 on any failure. It checks: the task exists in `\BrewOpsLab\`; its action has `-NoProfile`, `-NonInteractive`, `-File`; a daily trigger at 02:00; `IgnoreNew`; an execution time limit; `LastTaskResult` 0; a report with status `OK`; a log that is valid JSON lines with `runId`; a transcript; the overlap evidence (`overlap-result.txt` and the `WARN` log line); and that the lock is released.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `running scripts is disabled` | Execution policy `Restricted` or `AllSigned` | `Set-ExecutionPolicy -Scope CurrentUser RemoteSigned` (not `Bypass`), or run `powershell.exe -ExecutionPolicy RemoteSigned -File ...` |
| `Stub orders-api did not start` | Port 3000 is in use | Close the other program, or run `setup.ps1 -Port 3100` and pass the same port to `solution.ps1` (`check.ps1` does not need it) |
| `Register-ScheduledTask : Access is denied` | Registering for another user or `SYSTEM` | Use your own account with `-LogonType Interactive`, or run elevated |
| `LastTaskResult` 0x41301 | Still running | Wait for `State` to become `Ready` |
| `LastTaskResult` 2 | orders-api check failed | Is the stub running? |
| Overlap test shows second exit 0 | The first copy had already finished | Increase `-HoldSeconds` or shorten the wait |

## Cleanup

```powershell
.\cleanup.ps1
```

Unregisters the task, stops the stub, deletes `%TEMP%\c07-lab16`. Expected: `Cleaned: no task, no lab folder`. On the VM: `sudo systemctl disable --now brewops-health.timer` and remove the unit files and `/opt/brewops`.

## Verification record

- Run on 2026-11-16, Windows 11, Windows PowerShell 5.1.26100.9711, non-administrator: `setup.ps1`, then `check.ps1` (11 failures as expected before the solution), `solution.ps1`, `check.ps1` (all 11 checks passed), `cleanup.ps1`. The assignment solution was run separately.
- Not run: PowerShell 7, the Ubuntu systemd timer, `Start-ThreadJob`, the gMSA principal, any elevated principal.

## Stretch goals

- Add a `-Json` switch to also print each log line to standard output when `$IsLinux`, so the journal gets structured logs.
- Export the task with `Export-ScheduledTask` and re-import it on a second machine.
- Alert on `LastTaskResult` other than 0 or 1 by writing a small script that reads the task history.
