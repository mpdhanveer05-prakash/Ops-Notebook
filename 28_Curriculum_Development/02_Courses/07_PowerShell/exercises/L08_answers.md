# C07-L08 Error handling and debugging: knowledge check answers

1. A **terminating error** stops the current statement and unwinds until a `catch` handles it or the script ends; raise one with `throw` (or `$PSCmdlet.ThrowTerminatingError()`, or `-ErrorAction Stop` on a failing command). A **non-terminating error** is written to the error stream and the command carries on with the next item; raise one with `Write-Error`, or by a cmdlet failing on one of several inputs (for example `Get-Item` on a missing path).

2. `Copy-Item` reports a missing file as a **non-terminating** error, so nothing is thrown and `catch` is never entered. Fix: `Copy-Item C:\missing.txt C:\backup\ -ErrorAction Stop` (or `$ErrorActionPreference = 'Stop'` for the script).

3. Check `$LASTEXITCODE` immediately after `robocopy` and throw if it indicates failure; PowerShell does not turn a native non-zero exit code into an error, so the job ended 0. For `robocopy`, exit codes below 8 mean success (0 nothing to copy, 1 files copied, 2 extra files, 3 both, and so on) and 8 or higher mean a failure, so the test is `if ($LASTEXITCODE -ge 8) { throw ... }`, not `-ne 0`. Credit also adding `$ErrorActionPreference = 'Stop'` for cmdlet errors elsewhere in the script.

4. It turns a non-zero exit code from a native command into a **non-terminating error** that obeys `$ErrorActionPreference` (so with `Stop` it becomes terminating and `try`/`catch` can handle it). It is available in PowerShell 7.4 and later; it is not in Windows PowerShell 5.1 or in 7.3 and earlier. On those versions you must check `$LASTEXITCODE` yourself after each native command. Credit noting it is off by default, and that a script meant to run on both should check `$LASTEXITCODE` explicitly.

5. `$failedCout++` creates and increments a new variable `$failedCout`; `$failedCount` is never changed, so the `-gt 0` test is always false. Two tools: `Set-StrictMode -Version Latest` (reading or incrementing an unset variable throws "The variable '$failedCout' cannot be retrieved because it has not been set"), and PSScriptAnalyzer (rules such as `PSUseDeclaredVarsMoreThanAssignments` flag variables that are assigned but not used; the VS Code editor also shows the squiggle). A debugger watch on `$failedCount` would show it never changing.

6. For example:
   ```powershell
   try {
       $cfg = Get-Content -LiteralPath $path -Raw -ErrorAction Stop | ConvertFrom-Json
   }
   catch [System.Management.Automation.ItemNotFoundException] {
       $cfg = $defaults
   }
   catch {
       throw "Config $path is not valid JSON: $($_.Exception.Message)"
   }
   finally {
       Write-Verbose 'Config step finished'
   }
   ```
   Credit: `-ErrorAction Stop` on the read, the specific catch first, a clear message in the general catch, and `finally` for the verbose line. Note that `ConvertFrom-Json` failures are terminating; a missing file is not until `-ErrorAction Stop` is added.

7. `$_` (or `$PSItem`) in a `catch` is the ErrorRecord of the error being handled, with `Exception`, `FullyQualifiedErrorId`, `TargetObject` and so on. `$Error` is the session list of recent errors, newest first (`$Error[0]`). `-ErrorVariable name` collects the errors from one command into `$name` (use `-ErrorVariable +name` to append). Use `-ErrorVariable` to gather failures from a single command or a batch without catching them, for example to report all failures at the end while the command continued.

8. (1) In VS Code, click the margin at line 20 and run with F5; inspect `$total` in the Variables pane or add it to Watch. (2) In the console, `Set-PSBreakpoint -Script .\script.ps1 -Line 20` and run the script; at the debugger prompt type `$total` to print it (and `c` to continue). Also acceptable: `Wait-Debugger` placed at that line, or `Set-PSBreakpoint -Variable total -Mode Write` to stop whenever it is assigned, or a `-Action` script block that prints the value.
