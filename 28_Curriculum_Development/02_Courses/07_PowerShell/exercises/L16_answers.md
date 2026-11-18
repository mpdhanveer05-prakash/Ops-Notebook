# C07-L16 Scheduling and running unattended: knowledge check answers

1. **b) 1.** With `-Command`, the process exit code only says whether the last statement succeeded (0) or not (1); it does not carry the script's own `exit 2`. On Windows PowerShell 5.1 the lesson's test showed `exit 7` arriving as 1 with `-Command "& script.ps1"` and as 7 with `-File`. Fix the task to use `-File C:\BrewOps\Health.ps1` and the 2 reaches `LastTaskResult`.

2. **gMSA versus service account.** A gMSA's password is generated and rotated automatically by Active Directory (every 30 days by default) and retrieved by the permitted servers themselves, so nobody knows it, types it, stores it in a task or has to schedule a rotation. A normal service account has a password that a person must create, store, share and rotate, and a forgotten rotation breaks every task that uses it. A person still has to do the set-up: create the gMSA in Active Directory, allow the server (or its group) to retrieve the password, install it on the server (`Install-ADServiceAccount`), and grant the account only the rights the job needs.

3. **Result 0 with no output.** `-ErrorAction SilentlyContinue` turns every failure of `Get-Item` into silence, and a script that reaches its end returns 0 whatever happened on the way, so the scheduler saw success. Fixes: (a) set `$ErrorActionPreference = 'Stop'`, remove `SilentlyContinue`, wrap the work in `try/catch`, log the error and `exit` with a non-zero code; (b) check explicitly after the loop that the expected output exists (`if (-not (Test-Path $report)) { Write-BrewLog ERROR ...; exit 2 }`). Also run with `-File` so the code arrives. A further good control is monitoring the report's age, which catches "silently did nothing".

4. **`SuccessExitStatus=1`** in the `[Service]` section of `brewops-health.service`, then `systemctl daemon-reload`. By default only exit code 0 is a success; the script uses 1 for "completed with warnings", so declaring 1 as success keeps the unit from showing `failed` while codes 2, 3 and 4 still do.

5. **Registering the task.**

   ```powershell
   $action   = New-ScheduledTaskAction -Execute 'C:\Program Files\PowerShell\7\pwsh.exe' -Argument '-NoProfile -NonInteractive -File "C:\BrewOps\Run.ps1"'
   $trigger  = New-ScheduledTaskTrigger -Daily -At 3:30am
   $settings = New-ScheduledTaskSettingsSet -MultipleInstances IgnoreNew -ExecutionTimeLimit (New-TimeSpan -Minutes 20)
   Register-ScheduledTask -TaskName 'Nightly' -TaskPath '\Brewbase\' -Action $action -Trigger $trigger -Settings $settings
   ```

   Without `-Principal`, the task is registered for the current user. `-MultipleInstances IgnoreNew` is the "ignore a second start" policy and `-ExecutionTimeLimit` gives the 20-minute stop. Note the quoting: the script path is in double quotes inside the single-quoted argument string, so a path with spaces still works.

6. **Overlap protection.** (1) The task setting `-MultipleInstances IgnoreNew`, which stops the scheduler starting a second instance of the same task; (2) a lock inside the script, such as an exclusive file handle opened with `[IO.File]::Open(path, 'OpenOrCreate', 'ReadWrite', 'None')`, a named mutex, or a lock file. Only the lock inside the script still protects you when someone starts the script by hand, because the scheduler setting only governs runs the scheduler starts. (An exclusive file handle is preferable to a create-and-delete lock file because the OS releases it if the process crashes.)

7. **Output:** `web01` and `Deserialized.System.Management.Automation.PSCustomObject`. A job runs in another process, so its output objects are serialised to XML and rebuilt in your session as **deserialised copies**: the property values survive, but methods are gone and the type name gains the `Deserialized.` prefix. Plain data (strings, numbers, simple properties) is fine; do not expect to call methods on job output.

8. **Decision.** A plain `foreach` loop: 200 x 2 s = about 400 s (6 to 7 minutes), minimal memory, simplest. `Start-Job` for all 200: each job starts its own PowerShell process; start-up alone took roughly ten seconds per job on the lesson's busy laptop, and 200 processes use gigabytes of memory, so it can end up slower than the loop. `Start-ThreadJob -ThrottleLimit 20`: threads start in milliseconds, 20 at a time gives about 200 / 20 x 2 s = 20 s plus small overhead and modest memory, and the throttle protects the servers and the network. Choose thread jobs (PowerShell 7, or the ThreadJob module on 5.1), with a `Wait-Job -Timeout`, and keep the loop only if the list is short.
