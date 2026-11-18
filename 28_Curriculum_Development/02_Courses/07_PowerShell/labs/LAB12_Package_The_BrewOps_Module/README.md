# C07-LAB12 Package the BrewOps module

> Lesson: [C07-L12 Modules and the PowerShell Gallery](../../lessons/L12_Modules_And_The_PowerShell_Gallery.md) · Tier: `local` · Cost: free · About 90 minutes · Status: draft

## Objective

Turn three loose functions into a `BrewOps` script module with a manifest and version `0.1.0`, install it into a private module path, prove it works in a fresh session, and (manually) publish it to a folder repository and use it on the Ubuntu VM.

## Environment and cost

Windows PowerShell 5.1 or PowerShell 7. Parts A to C need nothing else. Part D needs the `Microsoft.PowerShell.PSResourceGet` module and the Ubuntu 24.04 VM with PowerShell 7 (from C07-L01). No accounts, no cost.

## Prerequisites

C07-L07 (advanced functions), C07-L12 sections 4 to 7.

## Tools and versions

Windows PowerShell 5.1 (scripts run on build 5.1.26100.9711). Part D: PSResourceGet 1.x, PowerShell 7 on Ubuntu.

## What you will build

```text
%TEMP%\c07-lab12\
  orders.json                 fixture
  src\functions.ps1           the loose functions (given)
  BrewOps\                    your module: BrewOps.psd1, BrewOps.psm1, Public\, Private\
  modules\BrewOps\0.1.0\      the "installed" copy used for the fresh-session test
```

## Steps

1. **Create the starting state.**

   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File .\setup.ps1
   ```

   Expected: `Lab folder ready: ...\c07-lab12` and a hint line.

2. **Part A: split the functions.** Create `BrewOps\Public` and `BrewOps\Private`. Put `Get-BrewOrderSummary` and `Test-BrewPort` in their own files under `Public`, and `ConvertTo-BrewSlug` under `Private`.

3. **Part B: the root module and manifest.** Write `BrewOps.psm1` (lesson 4.6) and create `BrewOps.psd1` with `New-ModuleManifest`: version `0.1.0`, author, description, `PowerShellVersion 5.1`, `CompatiblePSEditions Desktop, Core`, `FunctionsToExport` of the two public names. Run `Test-ModuleManifest .\BrewOps\BrewOps.psd1`.

4. **Part C: install and test in a fresh process.** Copy `BrewOps\*` to `c07-lab12\modules\BrewOps\0.1.0\`. Then:

   Start a new window with `powershell -NoProfile` and run:

   ```powershell
   $env:PSModulePath = "$env:TEMP\c07-lab12\modules;" + $env:PSModulePath
   Import-Module BrewOps
   Get-BrewOrderSummary -Path "$env:TEMP\c07-lab12\orders.json"
   Test-BrewPort -Port 3000 | Format-List
   ```

   Expected:

   ```text
   Status    Count
   ------    -----
   CANCELLED     1
   PAID          2
   PENDING       1

   Port  : 3000
   Valid : True
   ```

   (Piping the second command to `Format-List` matters: in Windows PowerShell 5.1 a second, differently shaped table after the first can print as blank lines.)

5. **Check.**

   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File .\check.ps1
   ```

   Expected:

   ```text
   PASS manifest BrewOps.psd1 exists
   PASS manifest passes Test-ModuleManifest
   PASS version is 0.1.0
   PASS FunctionsToExport lists the two public functions (got: Get-BrewOrderSummary,Test-BrewPort)
   PASS private helper lives in Private\
   PASS installed module imports in a clean session and returns the summary
   PASS private function is not visible outside the module
   All checks passed
   ```

   Run on the untouched starting state it printed `4 check(s) failed`; with the reference `solution.ps1` it passes.

6. **Part D (manual): publish and install elsewhere.** On the Windows machine with PSResourceGet:

   ```powershell
   New-Item -ItemType Directory C:\brewrepo | Out-Null
   Register-PSResourceRepository -Name BrewLocal -Uri C:\brewrepo -Trusted
   Publish-PSResource -Path "$env:TEMP\c07-lab12\BrewOps" -Repository BrewLocal
   Get-ChildItem C:\brewrepo
   ```

   Expect `BrewOps.0.1.0.nupkg`. Copy the folder to the VM (`scp -r C:\brewrepo brew@ubu1:/home/brew/brewrepo`), then on the VM in `pwsh`:

   ```powershell
   Register-PSResourceRepository -Name BrewLocal -Uri /home/brew/brewrepo -Trusted
   Install-PSResource -Name BrewOps -Repository BrewLocal -TrustRepository
   Get-InstalledPSResource BrewOps
   Test-BrewPort -Port 3000
   ```

   Expect a `Port 3000 / Valid True` result. **Not run by the author.**

## Validation

`check.ps1` checks the manifest exists and passes `Test-ModuleManifest`, the version is `0.1.0`, the exported functions are exactly `Get-BrewOrderSummary` and `Test-BrewPort`, the private helper file exists in `Private\`, and a clean child process (`pwsh` if present, otherwise `powershell.exe`) can import the installed module, return `CANCELLED=1;PAID=2;PENDING=1`, and does not see `ConvertTo-BrewSlug`. Part D is not covered by the script.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Summary returns one row with an empty status | JSON array piped directly on Windows PowerShell 5.1 | `$orders = ... | ConvertFrom-Json`, then `$orders | Group-Object ...` |
| `no valid module file was found` | Version folder name differs from `ModuleVersion`, or wrong `PSModulePath` | The path must be `modules\BrewOps\0.1.0\BrewOps.psd1` |
| Private helper is visible | `Export-ModuleMember` missing, or `FunctionsToExport = '*'` | Export only `$public.BaseName`; list names in the manifest |
| `Register-PSResourceRepository` fails | Folder does not exist or module not installed | Create the folder first; `Get-Module -ListAvailable Microsoft.PowerShell.PSResourceGet` |
| `Install-Module` asks for NuGet | Using legacy PowerShellGet on 5.1 | Use PSResourceGet commands |

## Cleanup

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\cleanup.ps1
Unregister-PSResourceRepository -Name BrewLocal      # if you did part D
Remove-Item C:\brewrepo -Recurse                      # if you created it
```

On the VM: `Uninstall-PSResource BrewOps; Unregister-PSResourceRepository -Name BrewLocal`.

## Stretch goals

1. Add comment-based help to both public functions and verify with `Get-Help Test-BrewPort -Examples`.
2. Write a `build.ps1` that fills `FunctionsToExport` from the Public folder and bumps the patch version.
3. Publish `0.1.1` and use `Update-PSResource` on the VM; then pin back to `0.1.0` with `-Version`.
