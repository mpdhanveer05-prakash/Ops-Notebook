# C07-L05 Health-check twenty endpoints, fast: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: the shape of the script</summary>

Read the comments at the top of `check-endpoints.ps1` first. Write **one** script block (or function) that takes **one** CSV row and returns one `[pscustomobject]` with `Name`, `Url`, `StatusCode`, `ElapsedMs` and `Class`. Both modes will call it. Get that working on a single row before you write any loop.
</details>

<details>
<summary>Hint 2: making the web request without crashing</summary>

Use `System.Net.Http.HttpClient` (in Windows PowerShell 5.1 start with `Add-Type -AssemblyName System.Net.Http`). Set `Timeout` to 5 seconds. `$client.GetAsync($url).Result.StatusCode` gives the status even for 503, which is a normal answer. When nothing listens, `.Result` throws: put it in `try { } catch { $status = 0 }`. Time the request with `[Diagnostics.Stopwatch]::StartNew()` and cast `ElapsedMilliseconds` to `[int]`.
</details>

<details>
<summary>Hint 3: the switch</summary>

`switch ($status) { 200 { ... } default { 'failed' } }`. Inside the `200` case decide between `healthy` and `slow` with a plain `if ($ms -ge 1000)`. A `switch` returns its output, so you can write `$class = switch ($status) { ... }`. Remember that `switch` does not stop at the first match: a literal `200` case and `default` do not clash, but add `break` if you add more cases.
</details>

<details>
<summary>Hint 4: the sequential loop and the summary</summary>

`$results = foreach ($row in $rows) { & $checkOne $row }` collects the objects. Count with `@($results | Where-Object Class -eq 'healthy').Count` (the `@()` makes `.Count` work even for 0 or 1 result). Time the whole run with a stopwatch started before the loop, and round with `[math]::Round($clock.Elapsed.TotalSeconds, 2)`. Write the files with `Export-Csv -NoTypeInformation` and `ConvertTo-Json | Set-Content`.
</details>

<details>
<summary>Hint 5: the parallel mode</summary>

Only PowerShell 7. Start with `if ($PSVersionTable.PSVersion.Major -lt 7) { throw '...' }`. A script block variable cannot be passed with `$using:`, so convert it to text first (`$text = $checkOne.ToString()`), pass `$using:text`, and rebuild inside with `[scriptblock]::Create($using:text)` and `& $block $_`. Results come back in completion order: build a hashtable `Name -> index` and `Sort-Object { $order[$_.Name] }`.
</details>

<details>
<summary>Hint 6: the note</summary>

If you only have Windows PowerShell 5.1, use the reasoning of section 5.2: the sequential time is the sum of the waits; with a throttle of 10 all 9 slow or dead endpoints start together, so expect about the longest single wait (about 2 seconds here) plus overhead. For 200 endpoints, consider what the target server can take and pick a limit between 10 and 50, saying why.
</details>
