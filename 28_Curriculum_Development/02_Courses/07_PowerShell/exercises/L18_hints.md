# C07-L18 Automating Azure with the Az module: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: loading the offline stand-ins</summary>

In a PowerShell session: `. .\AzMock.ps1; Reset-AzMock`. Then create test groups with `New-AzResourceGroup -Name x -Location westeurope -Tag @{ env = 'lab'; 'delete-by' = '2026-11-10' }`. The stand-ins mirror the parameters of the real cmdlets, so a call that the real cmdlet would reject fails here too.
</details>

<details>
<summary>Hint 2: finding the groups</summary>

`Get-AzResourceGroup` with no `-Name` returns all groups, and each has a `Tags` hashtable that can be `$null` for untagged groups. Filter with `Where-Object { $_.Tags -and $_.Tags['env'] -eq 'lab' -and $_.Tags['delete-by'] -and ([datetime]$_.Tags['delete-by']) -lt $AsOf.Date }`. The `-and` chain short-circuits, so untagged groups never reach the date conversion.
</details>

<details>
<summary>Hint 3: -Remove and -WhatIf together</summary>

Use `[CmdletBinding(SupportsShouldProcess)]`. Only when `-Remove` is present, call `$PSCmdlet.ShouldProcess($name, 'Delete resource group')`; under `-WhatIf` it returns false and prints the "What if" line, so record the action as `WouldRemove` in that case. Without `-Remove`, never call `Remove-AzResourceGroup`.
</details>

<details>
<summary>Hint 4: what to output</summary>

Emit `[pscustomobject]@{ Name = ...; DeleteBy = ...; Action = 'Reported' }` for each expired group (and change `Action` when you removed or would remove). Emit objects, not strings, so the caller can pipe to `Format-Table` or `Export-Csv`.
</details>

<details>
<summary>Hint 5: your test data</summary>

Create four groups: lab with a past date (expired), lab with a future date, `env = prod` with a past date, and one with no tags. Run with `-AsOf '2026-11-16'` so the result does not depend on today's date. Only the first should ever be reported or deleted.
</details>

<details>
<summary>Hint 6: the extra safety check</summary>

Ideas: restrict to an allow-list of subscription IDs; require typing the group names; list the resources inside each group and refuse groups that contain resources without an `owner` tag; or refuse to run unless the context's subscription name contains "lab".
</details>
