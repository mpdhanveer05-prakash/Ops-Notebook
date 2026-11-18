# C07-L07 Advanced functions: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: validation with a useful message</summary>

For `-Path`, use `[ValidateScript({ if (Test-Path -LiteralPath $_ -PathType Container) { $true } else { throw "Folder '$_' does not exist." } })]`. A bare `{ Test-Path $_ }` works but its error message only repeats the script text. `-OlderThanDays` needs `[ValidateRange(0, 3650)]` and `-Environment` needs `[ValidateSet('dev','test','prod')]`.
</details>

<details>
<summary>Hint 2: computing the age</summary>

`(Get-Date) - $file.LastWriteTime` gives a `TimeSpan`; `.TotalDays` is a fractional number of days. Use `[math]::Floor` and compare with `-ge $OlderThanDays`. To create test data, make files with `Set-Content` and set `(Get-Item $path).LastWriteTime = (Get-Date).AddDays(-70)`.
</details>

<details>
<summary>Hint 3: typed output</summary>

Emit `[pscustomobject]@{ PSTypeName = 'Brewbase.OrderFile'; Name = ...; FullPath = ...; AgeDays = ...; SizeKB = ... }` and declare `[OutputType('Brewbase.OrderFile')]`. The `Remove-` function does not need the type; it needs a parameter named `FullPath` with `[Alias('Path')]` and `ValueFromPipelineByPropertyName`.
</details>

<details>
<summary>Hint 4: pipeline and ShouldProcess</summary>

Put the body of `Remove-BrewbaseOrderFile` in a `process { }` block, otherwise only the last file is handled. Declare `[CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]` and wrap `Remove-Item` in `if ($PSCmdlet.ShouldProcess($FullPath, 'Delete order export')) { ... }`. Emit the file name inside the `if`, so nothing is emitted for `-WhatIf`.
</details>

<details>
<summary>Hint 5: proving -WhatIf</summary>

Count the files before and after: `(Get-ChildItem $dir).Count` must be the same after the `-WhatIf` run. Then run with `-Confirm:$false` and check that exactly the old files are gone.
</details>
