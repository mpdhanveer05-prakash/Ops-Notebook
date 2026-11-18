# C07-L18 Automating Azure with the Az module: reference solution

Verified on 2026-11-16 on Windows 11 with Windows PowerShell 5.1.26100.9711 **against the lab's in-memory Az stand-ins only** (`files/AzMock.ps1`); it was not run against Azure.

## `Remove-ExpiredLabs.ps1`

```powershell
#Requires -Version 5.1
<#
.SYNOPSIS
    Finds lab resource groups whose 'delete-by' tag date has passed; deletes them only with -Remove.
.DESCRIPTION
    Sign in first (Connect-AzAccount ...). Without -Remove the script only reports. With -Remove it asks
    ShouldProcess, so -WhatIf shows what would be deleted without deleting anything.
    Output: one object per expired group (Name, DeleteBy, Action).
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [datetime]$AsOf = (Get-Date),
    [switch]$Remove
)
$ErrorActionPreference = 'Stop'
if (-not (Get-AzContext)) { throw 'Not signed in. Run Connect-AzAccount first.' }

$expired = Get-AzResourceGroup | Where-Object {
    $_.Tags -and $_.Tags['env'] -eq 'lab' -and $_.Tags['delete-by'] -and ([datetime]$_.Tags['delete-by']) -lt $AsOf.Date
}
foreach ($g in $expired) {
    $action = 'Reported'
    if ($Remove) {
        if ($PSCmdlet.ShouldProcess($g.ResourceGroupName, 'Delete resource group')) {
            Remove-AzResourceGroup -Name $g.ResourceGroupName -Force | Out-Null
            $action = 'Removed'
        }
        else { $action = 'WouldRemove' }
    }
    [pscustomobject]@{ Name = $g.ResourceGroupName; DeleteBy = $g.Tags['delete-by']; Action = $action }
}
```

## Test run (stand-ins)

Groups created: `brewbase-lab-old` (env lab, delete-by 2026-11-10), `brewbase-lab-new` (lab, 2026-11-20), `brewbase-prod` (env prod, delete-by 2020-01-01), `untagged`. `-AsOf 2026-11-16`.

```text
--- report
Name             DeleteBy   Action
----             --------   ------
brewbase-lab-old 2026-11-10 Reported

--- -Remove -WhatIf
What if: Performing the operation "Delete resource group" on target "brewbase-lab-old".
Name             DeleteBy   Action
----             --------   ------
brewbase-lab-old 2026-11-10 WouldRemove
groups: brewbase-lab-new, brewbase-lab-old, brewbase-prod, untagged

--- -Remove
Name             DeleteBy   Action
----             --------   ------
brewbase-lab-old 2026-11-10 Removed
groups: brewbase-lab-new, brewbase-prod, untagged
```

## Marking notes

- **No sign-in inside the script:** it checks `Get-AzContext` and throws.
- **Safe filtering:** the `-and` chain handles `$null` tags and a missing `delete-by`; `prod` and future-dated groups are never touched, with or without `-Remove`.
- **`-WhatIf`:** `ShouldProcess` only inside the `-Remove` branch; `-WhatIf` leaves all four groups in place.
- **Output:** objects with `Name`, `DeleteBy`, `Action`.
- **Date parsing:** `[datetime]'2026-11-10'` depends on the culture only for ambiguous formats; `yyyy-MM-dd` is unambiguous. Marks for noticing this, or for using `[datetime]::ParseExact`.
- **Extra check (any one, reasoned):** an allow-list of subscriptions, listing a group's resources and refusing groups with untagged resources, a confirmation of names, or requiring the subscription name to contain "lab".
- **Against real Azure:** `Get-AzResourceGroup` also returns groups managed by other services; mention locks (`Get-AzResourceLock`) as a reason a delete might fail.
