# C07-L07 Advanced functions: knowledge check answers

1. `[CmdletBinding()]` makes the function an advanced function, with the same behaviour as a compiled cmdlet. Any three of: the common parameters (`-Verbose`, `-Debug`, `-ErrorAction`, `-WarningAction`, `-ErrorVariable`, `-OutVariable`, and so on); the `$PSCmdlet` automatic variable; strict rejection of unknown parameters; `begin`/`process`/`end` pipeline behaviour with pipeline-bound parameters; `SupportsShouldProcess` (`-WhatIf`, `-Confirm`) and parameter sets with a default set.

2. **c) fails**, with the binding error "Parameter set cannot be resolved using the specified named parameters": `-Name` and `-Url` belong to different sets, so no set accepts both. (a) uses `ByName`, (b) uses `ByUrl`, and (d) works because the positional argument can only match `-Name`, so the default set is used.

3. (a) `ValidateSet('dev','test','prod')`; (b) `ValidateRange(1,10)`; (c) `ValidatePattern('^[a-z]')` (or the stricter `'^[a-z][a-z0-9-]*$'`); (d) `ValidateScript({ Test-Path $_ })`, ideally throwing a clear message when the path is missing.

4. The parameter accepts pipeline input but the body has no `begin`/`process`/`end` blocks, so PowerShell treats the body as an `end` block. It runs once, after all input has been bound, and `$X` holds only the last value (3). Fix: `process { "got $X" }`.

5. ```powershell
   [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
   param([string]$Path)
   if ($PSCmdlet.ShouldProcess($Path, 'Delete backup')) {
       Remove-Item -LiteralPath $Path
   }
   ```
   The call to `Remove-Item` sits inside the `if`, so that with `-WhatIf` nothing is deleted. Credit also naming the target and action strings that appear in the "What if" message.

6. `ValueFromPipeline` binds the **whole incoming object** to the parameter if its type matches: the string `'orders-api'` piped to a `[string]$Name` parameter. `ValueFromPipelineByPropertyName` binds a **property of the incoming object** whose name (or alias) equals the parameter name: `[pscustomobject]@{ Name = 'orders-api' }` piped to the same parameter. A parameter can have both.

7. PowerShell compares the function's `ConfirmImpact` with `$ConfirmPreference` (default `High`). When the impact is equal to or higher than the preference, the function prompts as if `-Confirm` had been passed. A scheduled task passes `-Confirm:$false` explicitly, which suppresses the prompt and leaves a visible record in the script that the caller accepted the risk.

8. With `process`, each piped object is handled and its result emitted immediately, so memory use stays constant, the next command starts early and the user sees results sooner. Collecting everything into an array first uses memory proportional to the input and delays all output until the end. Collect only when the result truly needs the whole set, such as sorting or grouping.
