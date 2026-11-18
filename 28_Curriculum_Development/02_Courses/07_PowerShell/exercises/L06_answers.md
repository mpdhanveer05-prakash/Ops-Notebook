# C07-L06 Functions and scripts: knowledge check answers

1. **b) three objects.** `'a'`, `'b'` and `'c'` are emitted; `return 'c'` emits `c` and exits, so `'d'` never runs. (a) is the mistake of thinking only `return` produces output; (c) forgets that `return` ends the function.

2. `$set.Add('x')` leaks. `HashSet.Add` returns `$true` when the item was new (`$false` if it already existed), and an uncaptured return value becomes output. Fix: `[void]$set.Add('x')` or `$null = $set.Add('x')`. Credit noting that `| Out-Null` also works but is slower inside loops.

3. The **verbose stream**, written with `Write-Verbose`. The caller switches it on with the common parameter `-Verbose` (which exists when the function uses `[CmdletBinding()]`, or when it is an advanced function or script). Without `-Verbose` the messages are not shown. Credit also mentioning `$VerbosePreference = 'Continue'` to turn it on for a whole session.

4. `Write-Host` writes to the console host (and the information stream) but not to the success stream, so nothing is captured by `$value = Get-Result`. Fix: emit the data with `Write-Output $result` or simply `$result` on its own line, and keep `Write-Host` only for display.

5. The script reads `thresholds.json` with a relative path, which resolves against the **current directory**, and the scheduler starts the script in a different directory (often `C:\Windows\System32`). Fix: `Join-Path $PSScriptRoot 'thresholds.json'`, which is always the folder holding the script.

6. For example:
   ```powershell
   $params = @{ Path = 'C:\Windows'; Filter = '*.log'; Recurse = $true; ErrorAction = 'SilentlyContinue' }
   Get-ChildItem @params
   ```
   Credit any equivalent hashtable splatted with `@`. A common error is writing `$params` instead of `@params` on the call line, which passes the whole hashtable as one positional argument.

7. `.\lib.ps1` **runs** the file in a child scope: functions and variables it defines disappear when it finishes. `. .\lib.ps1` (dot-source) runs it in the **current** scope, so its functions and variables remain. Run a script to do a job; dot-source a script to load a set of functions into your session or into another script.

8. A switch is true when present and false when absent. If it defaults to `$true`, the caller has no natural way to turn it off (`-Flag:$false` works but is awkward and easy to forget), so the parameter is effectively not optional. Design the switch so that the default behaviour is "off" and the caller opts in.
