# C07-L06 Functions and scripts: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: the skeleton</summary>

Start with the help block and `[CmdletBinding()]`, then `param()` with `[Parameter(Mandatory)][string]$Path`, `[int]$Top = 5` and `[switch]$IncludeHidden`. Run `Get-Help .\Get-DiskReport.ps1 -Examples` straight away to see whether your help block is recognised.
</details>

<details>
<summary>Hint 2: finding the files</summary>

`Get-ChildItem -Path $Path -File -Recurse` returns files only. Hidden and system files appear only with `-Force`, so build a small splat hashtable and add `Force = $true` when `-IncludeHidden` is set. Wrap the call in `@( )` so that a single file still gives an array with a `.Count`.
</details>

<details>
<summary>Hint 3: the empty-folder case</summary>

If the array is empty, call `Write-Warning` and then `return` with no value. Test it by creating an empty folder with `New-Item -ItemType Directory`. `Write-Warning` output is a `WarningRecord` on stream 3; you can check it with `3>&1`.
</details>

<details>
<summary>Hint 4: building the objects</summary>

Sort with `Sort-Object Length -Descending`, take `Select-Object -First $Top`, and create each result with `[pscustomobject]@{ Name = ...; FullPath = ...; SizeMB = [math]::Round($_.Length / 1MB, 2); LastWrite = $_.LastWriteTime }`. Do not use `Format-Table` or `Write-Host` inside the script.
</details>

<details>
<summary>Hint 5: stray output</summary>

If `Measure-Object` reports more objects than `-Top`, something leaked. Run the script and pipe to `Get-Member`; extra objects of type `System.Int32` or `System.Boolean` point to an uncaptured method call. Prefix it with `[void]`.
</details>
