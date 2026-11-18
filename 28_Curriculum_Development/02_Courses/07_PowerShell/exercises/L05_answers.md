# C07-L05 Control flow and iteration: knowledge check answers

1. **b) `a` and `b`.** `switch` tests every case. The value 5 equals the first case, and `$_ -gt 3` is true for the second case, so both run. `default` runs only if nothing matched, so `c` does not print. Adding `break` to the first case would print only `a`.

2. **b) prints `no`.** A one-element array takes the truth of its element, and 0 is false. (`@(0, 0)` would be true: two or more elements are true.) For "does it contain items?" use `.Count -gt 0`.

3. - `foreach ($i in 1..0) { "i=$i" }` prints `i=1` then `i=0`: the range `1..0` counts **down**, so it has two items, not none. For a count that may be zero use `for ($i = 1; $i -le $count; $i++)`.
   - `do { 'ran' } while ($false)` prints `ran`: a `do` loop tests **after** the body, so it always runs at least once.
   - `while ($false) { 'ran' }` prints nothing: `while` tests first.

4. `ForEach-Object` is a cmdlet and its script block is not a loop. `break` has no enclosing loop to leave, so it terminates the whole pipeline and, in a script file, the rest of the script as well (this is why the later lines never ran). To **skip** 4: `1..10 | ForEach-Object { if ($_ -eq 4) { return }; $_ }` (`return` ends only that block call). To **stop** at 4: use the `foreach` statement, `foreach ($n in 1..10) { if ($n -eq 4) { break }; $n }`, or filter the pipeline (`1..10 | Select-Object -First 3`, or `Where-Object { $_ -lt 4 }`). Credit for either of the two ways for each requirement.

5. ```powershell
   foreach ($line in $lines) {
       switch -Regex ($line) {
           '^ERROR' { "error: $line"; break }
           'WARN'   { "warning: $line"; break }
       }
   }
   ```
   Run on `'ERROR WARN disk', 'WARN low', 'INFO ok', 'ERROR down'` this prints `error`, `warning`, and `error` for the first, second and fourth lines; the `INFO` line matches nothing and is ignored. The detail is `break` in the first case: without it the `ERROR WARN` line would also match the second case and be counted twice. The order of the cases also matters: the error rule comes first. The `break` leaves only the `switch`, which is what you want inside a `foreach`.

6. Sequential: 12 slow endpoints x 2 s = **24 s** (the 8 instant ones add almost nothing). With a throttle of 5 the 12 slow items run in `ceil(12 / 5) = 3` waves of 2 s = **6 s**. With a limit of 12, all start at once: about **2 s**. Real runs add start-up overhead per item. A limit of 12 is faster but puts 12 simultaneous requests on the target, which may not be acceptable.

7. ```powershell
   # PowerShell 7 only
   $count = 2
   $hosts | ForEach-Object -ThrottleLimit 10 -Parallel {
       [pscustomobject]@{ Host = $_; Up = Test-Connection -TargetName $_ -Count $using:count -Quiet }
   }
   ```
   (`-TargetName` is the PowerShell 7 parameter; Windows PowerShell 5.1 uses `-ComputerName`.) The keyword is `$using:`. Without it the block runs in a new runspace where `$count` does not exist: it is `$null`, so `-Count` gets an empty value and the command fails or behaves wrongly. `-Parallel` needs **PowerShell 7 or later**; on 5.1 the parameter does not exist.

8. PowerShell 7: `robocopy $src $dst /E || Write-Warning 'copy failed'` is **not** correct for robocopy, because robocopy returns exit codes 1 to 7 for successful copies, and `||` treats every non-zero exit code as failure. So even in PowerShell 7 test the number: `robocopy $src $dst /E; if ($LASTEXITCODE -ge 8) { Write-Warning 'copy failed' }`. This also works in Windows PowerShell 5.1, which has no `||`. (Checked on 5.1: one new file gave exit code 1 and the script reported success; a missing source gave 16 and the warning.) Full credit for noticing that robocopy's codes 0 to 7 mean success and for the `-ge 8` test; partial credit for a plain `||`.

9. Every parallel item runs in its own runspace, which costs a few milliseconds to start, plus the cost of copying `$using:` values and collecting the output. If each item takes 5 ms, the overhead can be as large as the work, and the thread switching adds more, so the parallel version is slower. Parallelism pays when each item takes much longer than the start-up cost and the time is spent **waiting** (network, disk). To find out, measure: `Measure-Command` the loop and the `-Parallel` version on the real data, several times, and compare; also try a few `-ThrottleLimit` values.
