# C07-LAB05 Health-check twenty endpoints, fast

> Lesson: [C07-L05 Control flow and iteration](../../lessons/L05_Control_Flow_And_Iteration.md) · Tier: `local` · Cost: free · About 60 to 90 minutes · Status: draft

## Objective

Classify twenty service endpoints as *healthy*, *slow* or *failed* with a `switch`, time a sequential loop, and (on PowerShell 7) rewrite it with `ForEach-Object -Parallel` and compare the runtimes.

## Environment and cost

Windows PowerShell 5.1 or PowerShell 7 on Windows or Linux. A small test server runs on `127.0.0.1` only. No internet, no accounts, no cost. The `-Parallel` mode needs PowerShell 7; with only 5.1 you complete the Sequential mode and the checker skips the rest.

## Prerequisites

[C07-L05](../../lessons/L05_Control_Flow_And_Iteration.md) read (sections 4.3 to 4.8).

## Tools and versions

Any PowerShell 5.1 or 7. The scripts ran on Windows PowerShell 5.1 (build 5.1.26100.9711) during authoring: the empty starter fails two checks and the reference solution passes the Sequential checks. They have **not** been run on PowerShell 7 or Linux, so the `-Parallel` code and the speed-up check are untested.

## What you will build

```text
<temp>/c07-lab05/
  endpoints.csv          given: Name, Url (20 rows)
  check-endpoints.ps1    you complete it
  results-<mode>.csv     written by your script
  summary-<mode>.json    written by your script
  server.pid             written by setup
```

The test server answers `/ok` with 200 at once, `/slow` with 200 after 1.5 s, and `/fail` with 503. Eleven endpoints are `ok-*`, five `slow-*`, two `fail-*`; the two `down-*` endpoints point at ports where nothing listens. The rules are at the top of the starter file.

## Steps

1. **Start the lab.**

   ```powershell
   powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\setup.ps1
   ```

   Expected output (paths and the process id differ):

   ```text
   Lab folder ready: C:\Users\you\AppData\Local\Temp\c07-lab05
   Test server running on http://127.0.0.1:18080/ (pid 12345); 20 endpoints in endpoints.csv
   Complete C:\Users\you\AppData\Local\Temp\c07-lab05\check-endpoints.ps1, run it in each mode, then run check.ps1
   ```

2. **Explore one endpoint by hand** and time it: `Measure-Command { [int][Net.Http.HttpClient]::new().GetAsync('http://127.0.0.1:18080/slow').Result.StatusCode }` (in 5.1 run `Add-Type -AssemblyName System.Net.Http` first). Then try a closed port and read the error.

3. **Write the check of one row** as a script block that returns an object with `Name`, `Url`, `StatusCode`, `ElapsedMs`, `Class`, classifying with a `switch`. Test it on one row.

4. **Complete Sequential mode**: a `foreach` over the rows, then the CSV and the JSON summary. Run:

   ```powershell
   cd $env:TEMP\c07-lab05
   .\check-endpoints.ps1 -Mode Sequential
   ```

   The reference solution printed, in this lab:

   ```text
   Mode         : Sequential
   Total        : 20
   Healthy      : 11
   Slow         : 5
   Failed       : 4
   TotalSeconds : 12.4
   ```

   Your time will differ, but it must be at least 7.5 s (five waits of 1.5 s, one after another).

5. **PowerShell 7 only: Parallel mode.** Add `ForEach-Object -Parallel -ThrottleLimit $ThrottleLimit`, pass outside values with `$using:`, restore the input order and run `.\check-endpoints.ps1 -Mode Parallel` (use `pwsh`). Compare the two `TotalSeconds` values; try `-ThrottleLimit 3`, `10` and `20`.

## Validation

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\check.ps1
```

`PASS`/`FAIL` lines, `SKIP` for the Parallel checks when no Parallel results exist, exit code 1 on any failure. Sequential checks: 20 rows in the original order, every endpoint classified correctly, status codes 200, 503 and 0, slow endpoints took at least 1000 ms, summary counts 11/5/4, total time at least 7.5 s, and the source contains a `switch`. If Parallel results exist: the same checks, plus parallel at least twice as fast as sequential. `solution.ps1` writes the reference script and runs it.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `The test server did not start on port 18080` | The port is in use | Set `$env:C07_LAB05_PORT = '18123'` before `setup.ps1`, `check.ps1`, `solution.ps1` and `cleanup.ps1` |
| `FAIL Sequential results exist` | The script was not run, or wrote to another folder | Run it from the lab folder; it writes next to itself (`$PSScriptRoot`) |
| Every status code is 0 | The server is not running, or the script used `Invoke-WebRequest` and a firewall prompt blocked it | Check `Invoke-RestMethod http://127.0.0.1:18080/ok` by hand; run `setup.ps1` again |
| 503 endpoints crash the script | `Invoke-WebRequest` throws on HTTP errors | Use `HttpClient` (status code is a normal result) or read `$_.Exception.Response.StatusCode` |
| The script file disappears after a first run | Endpoint-protection software removed a temp-folder script that makes web calls | Set `LAB_DIR` to an allowed folder whose name ends in `c07-lab05` |
| `Cannot find type [System.Net.Http.HttpClient]` | Windows PowerShell 5.1 needs the assembly loaded | `Add-Type -AssemblyName System.Net.Http` |
| `ForEach-Object : Parameter set cannot be resolved` | `-Parallel` on 5.1 | Run Parallel mode with `pwsh` (PowerShell 7) |
| Parallel results in a different order | `-Parallel` returns items as they finish | Sort by the index of each name in the CSV |
| Variable is empty inside `-Parallel` | Missing `$using:` | Use `$using:name` |
| `FAIL ... slow endpoints really took 1000 ms or more` | Your timer measures something else (for example the time to build the client) | Start the stopwatch just before `GetAsync` and stop after `.Result` |

## Cleanup

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\cleanup.ps1
```

It stops the test server and deletes the lab folder. (In some terminals the command waits a few seconds while the server process exits.)

## Stretch goals

- In Windows PowerShell 5.1 build a runspace pool (`[runspacefactory]::CreateRunspacePool`) to run the same checks concurrently, and compare with the sequential time.
- Add a `-Retry` count: a `failed` endpoint is checked again up to twice, using a `do ... until` loop with a short delay.
- Add `-FailFast`: stop the sequential run at the first failed endpoint with `break`, and explain why the same idea needs a different tool in `-Parallel`.
- Replace the fixed 1000 ms threshold by a parameter `-SlowMs`, validated with `[ValidateRange(100, 10000)]`.
