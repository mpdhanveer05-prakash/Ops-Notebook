# C07-LAB17 Declare the Brewbase web server

> Lesson: [C07-L17 Desired State Configuration](../../lessons/L17_Desired_State_Configuration.md) · Tier: `local-vm` · Cost: free · About 150 minutes · Status: draft · Automation: `partial`

## Objective

Write a DSC configuration that ensures IIS, a site folder, a default page and a site binding on a Windows Server VM; apply it, introduce drift by hand, test and reapply; show that a second run changes nothing. Repeat a simplified version as a DSC v3 configuration document.

## Environment and cost

- **Scripted half (any Windows machine):** Windows PowerShell 5.1, no administrator needed. Compiles the configuration to a MOF and runs the Get/Test/Set convergence demo against the in-box `Registry` resource under `HKCU`.
- **VM half (manual):** a Windows Server 2025 evaluation VM (the C03 lab), elevated Windows PowerShell 5.1. Free.
- **DSC v3 (manual):** the `dsc` command on the VM or your laptop (record `dsc --version`). Free.

## Prerequisites

C07-L17 read; C07-L14 (remoting) for running commands on the VM; a snapshot of the VM taken before you start.

## Tools and versions

Recorded run (scripted half): Windows 11, Windows PowerShell 5.1.26100.9711, PSDesiredStateConfiguration 1.1. Not run: the IIS apply, PowerShell 7 and the `dsc` command.

## What you will build (sketch)

```text
%TEMP%\c07-lab17\
  BrewbaseWeb.ps1                 DSC 1.1 configuration: WindowsFeature IIS, File x2, Script (site + binding)
  brewbase-web.dsc.config.yaml    simplified DSC v3 document
  Invoke-ConvergenceDemo.ps1      Get/Test/Set loop against the Registry resource (HKCU, no admin)
  mof\localhost.mof               compiled by solution.ps1
  convergence.txt                 Test results of the demo
```

## Steps

1. **Set up** (any Windows machine): `powershell.exe -NoProfile -File .\setup.ps1`. Expected: `Lab folder: ...\c07-lab17`.
2. **Read** `BrewbaseWeb.ps1`. Identify the four resources, the `DependsOn` and what `Ensure = 'Present'` means. Which resource has Get, Test and Set blocks that *you* wrote?
3. **Compile** (no elevation): `. $env:TEMP\c07-lab17\BrewbaseWeb.ps1; BrewbaseWeb -OutputPath $env:TEMP\c07-lab17\mof`. Open `localhost.mof`; find each `ResourceID` and the `DependsOn` of `[File]IndexPage`.
4. **Convergence demo** (no elevation): run `Invoke-ConvergenceDemo.ps1`. Expected:

   ```text
   1 start (nothing exists)     Test = False
   2 after first Set            Test = True
   3 second Test, no change     Test = True
   4 after manual drift         Test = False
   5 after reapply              Test = True
   ```

   Explain each line in terms of Get, Test and Set.
5. **Apply on the VM** (elevated Windows PowerShell 5.1, files copied to the VM): `BrewbaseWeb -OutputPath .\mof`, then `Start-DscConfiguration -Path .\mof -Wait -Verbose -Force`. Expect `Set` activity for the feature, the folder, the page and the site. Browse `http://localhost:8080`: it returns the page.
6. **Test:** `Test-DscConfiguration -Detailed`. Expect `InDesiredState : True`.
7. **Second run:** repeat `Start-DscConfiguration`. Expect each resource tested and **no** changes. Save the verbose output.
8. **Drift:** `Remove-Item C:\inetpub\brewbase\index.html`. `Test-DscConfiguration -Detailed` should show `False` and name `[File]IndexPage`. Reapply and confirm the page is back.
9. **DSC v3:** edit `brewbase-web.dsc.config.yaml` if `dsc resource schema --resource Microsoft.Windows/Registry` shows different property names for your version, then run `dsc config get`, `dsc config test`, `dsc config set`, `dsc config test`. After `set`, every result should be in desired state; change the registry value by hand and confirm `test` reports it.
10. **Assignment:** complete the lesson's practical assignment (`BrewbaseOps`).

## Validation

```powershell
.\solution.ps1      # reference solution of the scripted half
.\check.ps1
```

`check.ps1` checks that the MOF exists and declares `[WindowsFeature]IIS`, `[File]SiteFolder`, `[File]IndexPage` and `[Script]BrewbaseSite`; that `IndexPage` depends on `SiteFolder`; that the convergence log has the sequence `False,True,True,False,True`; and that the demo left no registry key behind. On the VM, validation is `Test-DscConfiguration` returning `True` after step 7 and `dsc config test` reporting every resource in desired state.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `Access denied` from `Start-DscConfiguration` | Not elevated | Run Windows PowerShell as administrator |
| `Could not find the module` | Compiled a configuration that imports a module you lack | This lab uses only the in-box `PSDesiredStateConfiguration` |
| Site does not answer on 8080 | The binding was not created, or the firewall blocks the port | `Get-Website`, `Get-WebBinding`; `New-NetFirewallRule` for TCP 8080 if browsing from another machine |
| Every run shows a Set for the site | The Script resource's Test returns false (binding string mismatch) | Print `$b.bindingInformation` and compare with `*:8080:` |
| `dsc` document fails validation | Resource type or property names differ in your version | `dsc resource list`, `dsc resource schema --resource <type>` |
| Convergence check shows `Test = True` on line 1 | A key from an earlier run exists | `.\cleanup.ps1`, then repeat |

## Cleanup

```powershell
.\cleanup.ps1
```

Removes the lab folder and `HKCU:\Software\C07Lab`. On the VM, revert to the snapshot or remove the `Brewbase` site (`Remove-Website Brewbase`), the `C:\inetpub\brewbase` folder and, optionally, the `Web-Server` feature (`Uninstall-WindowsFeature Web-Server`).

## Verification record

- Run on 2026-11-16, Windows 11, Windows PowerShell 5.1.26100.9711, non-administrator: `setup.ps1`, `check.ps1` (fails before the solution, as expected), `solution.ps1`, `check.ps1` (all checks passed), `cleanup.ps1`.
- Not run: applying the IIS configuration (needs an elevated Windows Server VM), the `Script` resource's Get/Test/Set blocks (they compile, but were not executed), PowerShell 7 PSDSC 2, the `dsc` command and the YAML document.

## Stretch goals

- Add a `Service` resource that keeps `W3SVC` running and test drift by stopping it.
- Parameterise the configuration with a configuration data file (`-ConfigurationData`) for staging and production.
- Switch the LCM to `ApplyAndAutoCorrect` with a one-minute interval in the VM, delete the page and watch it return, then set the mode back.
