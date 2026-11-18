# C07-L17 Desired State Configuration: reference solution

Compiled on 2026-11-16 with Windows PowerShell 5.1.26100.9711 as a standard user: the MOF contains `[File]Root`, `[File]Logs`, `[File]Reports`, `[File]Readme`, `[Environment]RootVariable` and `[Registry]RoleMarker`, and three `DependsOn` entries point at `[File]Root`. **Applying** (`Start-DscConfiguration`) needs an elevated session on a VM and was **not** run on the authoring machine; the expected results below follow from the resource model.

## `BrewbaseOps.ps1`

```powershell
Configuration BrewbaseOps {
    param([string]$Root = 'C:\BrewOps')
    Import-DscResource -ModuleName PSDesiredStateConfiguration

    Node 'localhost' {
        File Root {
            DestinationPath = $Root
            Type            = 'Directory'
            Ensure          = 'Present'
        }
        File Logs {
            DestinationPath = (Join-Path $Root 'logs')
            Type            = 'Directory'
            Ensure          = 'Present'
            DependsOn       = '[File]Root'
        }
        File Reports {
            DestinationPath = (Join-Path $Root 'reports')
            Type            = 'Directory'
            Ensure          = 'Present'
            DependsOn       = '[File]Root'
        }
        File Readme {
            DestinationPath = (Join-Path $Root 'README.txt')
            Contents        = 'Brewbase operations share'
            Ensure          = 'Present'
            DependsOn       = '[File]Root'
        }
        Environment RootVariable {
            Name   = 'BREWOPS_ROOT'
            Value  = $Root
            Ensure = 'Present'
        }
        Registry RoleMarker {
            Key       = 'HKEY_LOCAL_MACHINE\SOFTWARE\Brewbase'
            ValueName = 'Role'
            ValueData = 'fileserver'
            ValueType = 'String'
            Ensure    = 'Present'
        }
    }
}
```

## Commands

```powershell
. .\BrewbaseOps.ps1
BrewbaseOps -OutputPath .\mof                         # compiles; no elevation needed
Start-DscConfiguration -Path .\mof -Wait -Verbose -Force   # elevated; first run: Set lines for each missing item
Test-DscConfiguration                                  # True
Start-DscConfiguration -Path .\mof -Wait -Verbose -Force   # second run: every resource already in desired state
Remove-Item C:\BrewOps\README.txt
Test-DscConfiguration -Detailed | Select-Object InDesiredState, ResourcesNotInDesiredState   # False, lists [File]Readme
Start-DscConfiguration -Path .\mof -Wait -Verbose -Force   # restores README.txt
```

## Marking notes

- **Compiles:** the five required items (the folder, `logs`, `reports`, the README and the variable/marker) are present, with sub-folders and README depending on the root. Accept any instance names.
- **Environment resource:** has `Name`, `Value`, `Ensure`, `Path`; a `Target` property is an error at compile time (the first draft of this solution made that mistake and the compiler said `The member 'Target' is not valid`).
- **Second run:** the learner's pasted verbose output shows no Set; without it, the criterion is not met even if the configuration is right.
- **Drift:** `Test-DscConfiguration -Detailed` names the README resource under `ResourcesNotInDesiredState`.
- **Note on 200 servers:** a good answer says Machine Configuration (or Azure Policy) if all are Azure or Arc machines and central compliance is the goal; DSC v3 or Ansible if Linux is included; DSC 1.1 only for Windows-only estates that already use it. Marks for naming the reason (reporting, platform, who runs the tool), not for a single "correct" tool.
- **Caution to mention:** a README with `Contents` set is overwritten if someone edits it; if the share is user-editable, use `Ensure = 'Present'` with `Type = 'File'` and no `Contents`, or accept that DSC owns the file.
