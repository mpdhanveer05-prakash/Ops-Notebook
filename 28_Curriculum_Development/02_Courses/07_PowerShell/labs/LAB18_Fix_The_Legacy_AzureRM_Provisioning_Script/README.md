# C07-LAB18 Fix the legacy AzureRM provisioning script

> Lesson: [C07-L18 Automating Azure with the Az module](../../lessons/L18_Automating_Azure_With_The_Az_Module.md) · Tier: `cloud-free` · Cost: under USD 0.10 if the resource group is deleted the same day · About 180 minutes · Status: draft · Automation: `partial` · Broken start: yes

## Objective

Start from a legacy script that uses the retired AzureRM module, a hard-coded subscription and no tags. Migrate it to the Az module, make it idempotent, tag everything, add `-WhatIf`, and write a cleanup script that proves nothing remains. Pass the offline checks first; then run it for real on an Azure free account, add a budget alert, query the result and delete the resource group.

## Environment and cost

- **Offline half (no account):** any machine with Windows PowerShell 5.1 or PowerShell 7. Free. Uses stand-in functions for the Az cmdlets.
- **Azure half (manual):** an Azure free account or student credits and the Az modules. **Do not use a work or production subscription.** Cost box: one resource group and one empty StorageV2 `Standard_LRS` account, deleted the same day, under USD 0.10. A leftover storage account costs a few cents per GB-month; a leftover group of other resource types can cost much more, which is why the lab ends with verified deletion.
- **Safety:** create the budget (step 10) before the first `New-*` call. A budget sends alerts; it does not stop spending.

## Prerequisites

C07-L18 read; C07-L11 (secrets); a text editor.

## Tools and versions

Offline checks recorded on Windows 11 with Windows PowerShell 5.1.26100.9711. Azure half: record your versions (`Get-InstalledPSResource Az.Accounts, Az.Resources, Az.Storage`, `$PSVersionTable.PSVersion`). The Az cmdlets were **not** run by the authors.

## What you will build (sketch)

```text
%TEMP%\c07-lab18\
  Provision.ps1     starts as the legacy AzureRM script; you turn it into an Az script
  Remove-Lab.ps1    you write it: delete the group, then prove nothing remains
  AzMock.ps1        offline stand-ins for Get/Set-AzContext, Get/New/Remove-AzResourceGroup, Get/New-AzStorageAccount, Get-AzResource
```

## Steps

1. **Set up:** `powershell.exe -NoProfile -File .\setup.ps1`. Expected: `Lab folder: ...\c07-lab18`.
2. **See it fail:** `.\check.ps1`. Expected: `FAIL` lines (12 checks fail). Read each failure: they are the bugs.
3. **Read** `Provision.ps1`. List what is wrong (the lesson, section 7.1, lists eight problems).
4. **Optional:** on a copy, try the migration tooling: `Install-PSResource Az.Tools.Migration`, then `Find-AzUpgradeCommandReference -FilePath .\Provision.ps1`. Compare its suggestions with your manual migration.
5. **Migrate** `Provision.ps1`: Az cmdlet names, `-SkuName`, subscription from a mandatory validated parameter, no sign-in inside the script (check `Get-AzContext`), deterministic storage name, tags on both resources (`app`, `env`, `owner`, `delete-by`), get-then-create, `SupportsShouldProcess`.
6. **Write `Remove-Lab.ps1`:** `Remove-AzResourceGroup`, then `Get-AzResource` and `Get-AzResourceGroup` to prove it is gone; exit 1 and say `NOT CLEAN` if anything remains.
7. **Check:** `.\check.ps1` until every line is `PASS`. If you are stuck, `.\solution.ps1` copies the reference scripts into place so you can compare.
8. **Azure: sign in** in a new window, for example `Connect-AzAccount -UseDeviceAuthentication`, then `Get-AzSubscription` and note your subscription ID (do not paste it into the script).
9. **Azure: dry run:** `.\Provision.ps1 -SubscriptionId <id> -WhatIf`. Expected: two `What if` lines.
10. **Azure: budget alert** (portal: Cost Management, Budgets, 5 USD, alert at 80 percent actual; or `New-AzConsumptionBudget`, see the lesson).
11. **Azure: create and repeat:** run `.\Provision.ps1 -SubscriptionId <id>` twice. Expected: created on the first run, "already exists" twice on the second.
12. **Azure: query:** `Get-AzResource -ResourceGroupName brewbase-lab-rg | Select-Object Name, ResourceType, Tags`.
13. **Azure: clean up:** `.\Remove-Lab.ps1`. Expected: `Verified: brewbase-lab-rg and its resources are gone`. Check the portal's Resource groups list too, and look at cost analysis the next day.
14. **Assignment:** the lab janitor from the lesson, tested against `AzMock.ps1`.

## Validation

```powershell
.\check.ps1
```

Offline. Static checks (using the PowerShell parser): the script parses; no `AzureRm` cmdlets; no hard-coded GUID; subscription from a mandatory parameter; no `Connect-AzAccount` call; get before new for both the group and the storage account; `-SkuName` not `-Type`; `-Tag` on both `New-*` calls; `SupportsShouldProcess`. Behaviour checks against the stand-ins: run 1 creates tagged resources; run 2 creates nothing; `-WhatIf` creates nothing; `Remove-Lab.ps1` deletes and prints `Verified`. After setup it must **fail** (broken start); after the solution it must **pass**. Azure validation: `Get-AzResource -ResourceGroupName brewbase-lab-rg` returns nothing after step 13.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Check says `still uses: ...AzureRm...` | Old cmdlet names remain (including in comments? only commands count) | Rename every `*-AzureRm*` command |
| Check says `False` for the GUID rule | A subscription-looking GUID remains outside comments | Pass it only through the parameter |
| `A parameter cannot be found that matches parameter name 'Type'` (offline run) | Old parameter | `-SkuName` |
| Check fails with `Not signed in` in the offline run | The stand-ins were not loaded | `check.ps1` loads `AzMock.ps1` itself; if running by hand, `. .\AzMock.ps1; Reset-AzMock` |
| Real Azure: `StorageAccountAlreadyTaken` | The derived name collides | Change `-NamePrefix` |
| Real Azure: `AuthorizationFailed` | No role on the subscription | Use a free account where you are Owner, or ask for Contributor on the resource group |
| Group stuck deleting | Lock or dependency | `Get-AzResourceLock`; portal activity log |

## Cleanup

Azure first: `.\Remove-Lab.ps1` (step 13), and delete the budget if you created one just for this lab. Then the local files: `.\cleanup.ps1` (this does not touch Azure). Finally `Disconnect-AzAccount` or `Clear-AzContext`.

## Verification record

- Run on 2026-11-16, Windows 11, Windows PowerShell 5.1.26100.9711, non-administrator: `setup.ps1`, `check.ps1` (12 failures as expected from the broken start), `solution.ps1`, `check.ps1` (all checks passed), `cleanup.ps1`. The janitor assignment solution was run against the stand-ins.
- Not run: any Az cmdlet, PSResourceGet installation, `Az.Tools.Migration`, budget creation, any sign-in mode, PowerShell 7.

## Stretch goals

- Add a blob container `reports` with `New-AzStorageContext -UseConnectedAccount` and `New-AzStorageContainer`, idempotently.
- Run the script from a GitHub Actions workflow using workload identity federation (C11 covers pipelines).
- Replace the script with a Bicep file and compare how each handles a second run (C13).
