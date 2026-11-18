# C07-LAB06 From one-liner to a reusable script

> Lesson: [C07-L06 Functions and scripts](../../lessons/L06_Functions_And_Scripts.md) · Tier: `local` · Cost: free · About 60 minutes · Status: draft

## Objective

Turn a working one-liner that checks HTTP endpoints into a reusable script `Get-EndpointStatus.ps1` with parameters, verbose output and comment-based help that returns objects, not text.

## Environment and cost

Windows with Windows PowerShell 5.1 (built in) or PowerShell 7. The lab starts a small web server on `127.0.0.1:18765` (loopback only, no admin rights) and needs no internet, account or paid service. Everything is deleted by `cleanup.ps1`.

## Prerequisites

C07-L06 read. Use `powershell.exe` (5.1) or `pwsh` (7) from the lab folder.

## Tools and versions

Windows PowerShell 5.1 or PowerShell 7. No extra modules; `check.ps1` is plain PowerShell. The scripts were run on Windows PowerShell 5.1.26100 during authoring; they were not run on PowerShell 7, Linux or macOS. (On a non-Windows system you would need to change the `$env:TEMP` default.)

## What you will build

```text
%TEMP%\c07-lab06\
  endpoints.csv           name,url (five endpoints; given)
  oneliner.ps1            the starting one-liner (given)
  MockServer.ps1          the local web server (given; started by setup)
  Get-EndpointStatus.ps1  your script
```

The server answers `/healthz` 200 fast, `/slow` 200 after 800 ms, `/missing` 404, `/boom` 503, and port 1 refuses connections.

## Steps

1. **Set up.** From the lab folder:

   ```powershell
   powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\setup.ps1
   ```

   Expected output (the pid differs):

   ```text
   Lab folder: C:\Users\you\AppData\Local\Temp\c07-lab06
   Mock server: http://127.0.0.1:18765 (pid 15788)
   Setup complete.
   ```

2. **Run the starting one-liner** and notice what is wrong with it:

   ```powershell
   cd $env:TEMP\c07-lab06
   .\oneliner.ps1
   ```

   ```text
   health 200
   slow-report 200
    FAILED
    FAILED
    FAILED
   ```

   It prints strings, loses the names of failures, has no timeout parameter and cannot be sorted or filtered.

3. **Write `Get-EndpointStatus.ps1`** in that folder with:
   - `[CmdletBinding()]` and a `param()` block: `-Path` (mandatory; must exist), `-TimeoutSec` (default 5), `-SlowMs` (default 500), `-FailedOnly` (switch);
   - one object per endpoint with the properties `Name`, `Url`, `StatusCode`, `ElapsedMs`, `State`;
   - `State` is `Healthy` for a 2xx answer within `SlowMs`, `Slow` for a 2xx answer over `SlowMs`, otherwise `Failed`; a refused connection has a `$null` status code;
   - `Write-Verbose` messages (one for the load and one per request);
   - comment-based help: synopsis, description, a description for every parameter, two examples.

   Hint: with `Invoke-WebRequest`, a 404 or 503 throws, but `$_.Exception.Response.StatusCode` still holds the code; a refused connection throws with no `Response`. Use `-UseBasicParsing` in Windows PowerShell 5.1.

4. **Try it.**

   ```powershell
   .\Get-EndpointStatus.ps1 -Path .\endpoints.csv | Format-Table -AutoSize
   ```

   Expected output (times vary by machine):

   ```text
   Name              Url                            StatusCode ElapsedMs State
   ----              ---                            ---------- --------- -----
   health            http://127.0.0.1:18765/healthz        200       158 Healthy
   slow-report       http://127.0.0.1:18765/slow           200      1642 Slow
   missing           http://127.0.0.1:18765/missing        404         9 Failed
   overloaded        http://127.0.0.1:18765/boom           503         1 Failed
   nothing-listening http://127.0.0.1:1/healthz                     2026 Failed
   ```

   The first request in a new session can be slower than later ones because .NET warms up; that is why the default `SlowMs` is 500, not 100.

5. **Check help and verbose output.**

   ```powershell
   Get-Help .\Get-EndpointStatus.ps1 -Examples
   .\Get-EndpointStatus.ps1 -Path .\endpoints.csv -FailedOnly -Verbose | Out-Null
   ```

6. **Check my work** (from the lab folder, not the work folder):

   ```powershell
   powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\check.ps1
   ```

   Stuck? `powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\solution.ps1` installs the reference script; compare it with yours.

## Validation

`check.ps1` prints one `PASS` or `FAIL` line per check and exits 1 on any failure. It runs your script and verifies: five objects; objects rather than formatted text; the property names; the expected state and status code for each endpoint (Healthy 200, Slow 200, Failed 404, Failed 503, Failed with no status); `-FailedOnly` returns three; `-SlowMs 3000` turns the slow endpoint Healthy; help has at least two examples and every parameter is described; `-Verbose` writes at least five verbose records; a missing file is rejected by parameter validation.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `setup.ps1` waits for several seconds | The mock server takes time to start | Wait; it retries for about ten seconds |
| Port 18765 is in use | Another program or an earlier lab run | Run `cleanup.ps1`, or set `$env:LAB_PORT` to another port before setup, check and cleanup |
| Everything is `Failed` with no status | The server is not running | Run `setup.ps1` again |
| `Get-Help` shows no examples | Help keywords not on their own lines, or the block is not at the top of the file | Fix the comment block |
| `FAIL objects, not formatted text` | The script used `Format-Table` or `Write-Host` | Emit `[pscustomobject]` values only |
| "running scripts is disabled" | Execution policy | Start PowerShell with `-ExecutionPolicy Bypass` as shown, or `Set-ExecutionPolicy -Scope CurrentUser RemoteSigned` |

## Cleanup

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\cleanup.ps1
```

It stops the mock server (by the process id setup recorded) and deletes `%TEMP%\c07-lab06`.

## Stretch goals

- Add a `-Name` parameter that filters the CSV rows by wildcard.
- Accept `-Path` values from the pipeline (preview of L07).
- Splat the request options into a hashtable so you can add `-Headers` later.
