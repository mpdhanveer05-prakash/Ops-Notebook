# C07-L05 Health-check twenty endpoints, fast: reference solution and marking notes

`labs/LAB05_Health_Check_Twenty_Endpoints_Fast/solution.ps1` writes the reference `check-endpoints.ps1` and runs it. It was run on Windows PowerShell 5.1: the empty starter fails two checks (no sequential results, no `switch`), and after the solution `check.ps1` prints PASS for every check (Sequential: 12.2 to 12.4 s in two runs) and one SKIP line for the Parallel mode. The `-Parallel` code path has **not** been run (PowerShell 7 was not available) and neither has Linux.

## Expected results

| Item | Expected |
|---|---|
| Rows | 20, in the order of `endpoints.csv` (`ok-01` first, `down-02` last) |
| Classes | `ok-*` (11) healthy; `slow-*` (5) slow (status 200, 1500 ms or more); `fail-*` (2) and `down-*` (2) failed |
| Status codes | `ok-*` 200, `slow-*` 200, `fail-*` 503, `down-*` 0 |
| Summary | `Total 20, Healthy 11, Slow 5, Failed 4` |
| Sequential time | at least 7.5 s (5 x 1.5 s); about 12 s on the authoring machine because each closed port took about 2 s |
| Parallel time (PowerShell 7) | at most half of the sequential time; expected 2 to 3 s (estimate, not measured) |

## Reference design (summary)

- `$checkOne` is a script block taking one row: `HttpClient` with a 5 s timeout, a stopwatch, `try { $status = [int]$client.GetAsync(...).Result.StatusCode } catch { $status = 0 }`, and `$class = switch ($status) { 200 { if ($ms -ge 1000) { 'slow' } else { 'healthy' } } default { 'failed' } }`.
- Sequential: `foreach ($row in $rows) { & $checkOne $row }`.
- Parallel: version guard, `ForEach-Object -ThrottleLimit $ThrottleLimit -Parallel` with the block text passed through `$using:` and rebuilt with `[scriptblock]::Create`, then `Sort-Object` on the original index.
- Summary object counted with `Where-Object`, total time from a stopwatch, written with `ConvertTo-Json`.

Alternative designs are acceptable if the checker passes and the requirements hold: for example `Invoke-WebRequest` with `try/catch` and the exception's `Response.StatusCode`, a helper function defined once in the script, or `switch -Regex` on a status text.

## Model `notes.md`

> Sequential run: 12.4 s, the sum of every wait: five slow endpoints at 1.5 s and two closed ports at about 2 s each. I could not run `-Parallel` because I only have Windows PowerShell 5.1. With a throttle of 10 all nine waiting endpoints start in the first wave, so I expect about the longest single wait, around 2 to 3 s, roughly a fivefold speed-up. For 200 endpoints I would start at a throttle of 20: the work is waiting, so more threads help, but 20 simultaneous requests is still polite to the servers; I would measure 10, 20 and 40 and stop when the time stops improving.

## Marking notes

| Requirement | Evidence | Typical shortfall |
|---|---|---|
| Output files and order | `results-*.csv` has 20 rows, `ok-01` first | Rows in completion order after `-Parallel` (no sort) |
| `switch` classification | The source contains a `switch`; every class correct | `if` chain only; 200 s slower than 1000 ms still marked healthy; threshold `-gt` instead of `-ge` |
| No crash on 503 or closed port | `fail-*` have 503 and `down-*` 0 | An exception from `Invoke-WebRequest` ends the script or stores no status code |
| Both modes share the check | One `$checkOne`, used twice | Two copies of the logic that drift apart |
| Parallel correctness | `$using:`, version guard, order restored | Variables used without `$using:` (empty values); `$using:` with a script block |
| Summary | Counts and wall-clock time | Time of the last request instead of the whole run |
| Note | Measured or reasoned numbers and a justified throttle | A throttle chosen with no reason; copied numbers |

**Common wrong answers.** Using `Measure-Command` output as if it printed the script's results (it swallows them); looping with `ForEach-Object` and then `break`; comparing `$status -eq '200'` (works, but note the conversion); treating "no answer" as an error and skipping the row (the report must still have 20 rows).
