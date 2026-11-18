# C07-L12 Package the Brewbase toolkit: reference solution and marking notes

`labs/LAB12_Package_The_BrewOps_Module/solution.ps1` builds the module and "installs" it into `<lab>\modules\BrewOps\0.1.0`. Run on Windows PowerShell 5.1 it printed `Installed to ...\modules\BrewOps\0.1.0`, and `check.ps1` then printed seven `PASS` lines and `All checks passed`.

Key files:

```powershell
# BrewOps.psm1
$public  = @(Get-ChildItem -Path (Join-Path $PSScriptRoot 'Public')  -Filter *.ps1 -ErrorAction SilentlyContinue)
$private = @(Get-ChildItem -Path (Join-Path $PSScriptRoot 'Private') -Filter *.ps1 -ErrorAction SilentlyContinue)
foreach ($file in $public + $private) { . $file.FullName }
Export-ModuleMember -Function $public.BaseName
```

```powershell
# manifest
New-ModuleManifest -Path BrewOps.psd1 -RootModule 'BrewOps.psm1' -ModuleVersion '0.1.0' -Guid ([guid]::NewGuid()) `
    -Author 'Brewbase Ops' -Description 'Brewbase operations toolkit' -PowerShellVersion '5.1' `
    -CompatiblePSEditions 'Desktop', 'Core' -FunctionsToExport 'Get-BrewOrderSummary', 'Test-BrewPort' `
    -CmdletsToExport @() -VariablesToExport @() -AliasesToExport @()
```

## A starting-state finding worth teaching

The first version of `Get-BrewOrderSummary` piped `ConvertFrom-Json` straight into `Group-Object` and, on Windows PowerShell 5.1, returned one group with an empty name and a count of 1, because the JSON array was passed as one object. Assigning to `$orders` first fixes it (the variable's array is unrolled when piped). PowerShell 7 unrolls the array either way. This is a good example of a behaviour that differs by edition.

## PUBLISHING.md (model, not run)

```powershell
New-Item -ItemType Directory C:\brewrepo | Out-Null
Register-PSResourceRepository -Name BrewLocal -Uri C:\brewrepo -Trusted
Publish-PSResource -Path .\BrewOps -Repository BrewLocal
scp -r C:\brewrepo brew@ubu1:/home/brew/brewrepo
# on ubu1, in pwsh
Register-PSResourceRepository -Name BrewLocal -Uri /home/brew/brewrepo -Trusted
Install-PSResource -Name BrewOps -Repository BrewLocal -TrustRepository
Get-BrewHealth
```

The PSResourceGet commands were not run by the author; validate them on a machine with the module installed.

## Marking notes

| Criterion | Evidence | Common errors |
|---|---|---|
| Layout and root module | Public/Private split; helper hidden | Exporting with `*` or leaving helper in Public |
| Manifest | `Test-ModuleManifest` passes; version `0.1.0`; two explicit exports | Version folder not matching `ModuleVersion`; new GUID each build |
| Fresh-process proof | Import in a new process returns `CANCELLED=1;PAID=2;PENDING=1` | Testing only in the authoring console |
| PUBLISHING.md | Correct command sequence; at least five checklist items | `Publish-Module` mixed with PSResourceGet commands; no review step |
