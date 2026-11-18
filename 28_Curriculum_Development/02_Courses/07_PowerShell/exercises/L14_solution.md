# C07-L14 Delegate service restarts without admin rights: reference solution and marking notes

The lab folder `labs/LAB14_A_Help_Desk_Endpoint_That_Can_Only_Restart_Brewbase_Services/files/` holds a reference `BrewHelpDesk.psrc`, `BrewHelpDesk.pssc` and `Register-BrewJea.ps1`. On Windows PowerShell 5.1 (authoring machine, non-elevated) the `.pssc` passed `Test-PSSessionConfigurationFile` (`True`), `Import-PowerShellDataFile` parsed the `.psrc` (two visible cmdlets) and the registration script parsed with zero syntax errors. **Not run:** registration, connection and transcripts, which need `APP01`, the domain and elevation.

## The extra function (assignment item 1)

```powershell
@{
    GUID = '8c1f0b7e-3f0e-4a0a-9a3b-5a8a1d1b0a11'
    Author = 'Brewbase Ops'
    Description = 'Help desk: Brewbase services only'
    VisibleCmdlets = @(
        @{ Name = 'Restart-Service'; Parameters = @{ Name = 'Name'; ValidateSet = 'BrewApi', 'BrewWorker' } }
    )
    FunctionDefinitions = @(
        @{ Name = 'Get-BrewServiceStatus'; ScriptBlock = { Get-Service -Name BrewApi, BrewWorker | Select-Object Name, Status } }
    )
    VisibleFunctions = 'Get-BrewServiceStatus'
}
```

This removes raw `Get-Service` from the role, which closes the "list every service" gap noted in the lab.

## Expected behaviour on APP01 (model, not recorded)

| Command as `HelpDesk` member | Expected |
|---|---|
| `Restart-Service -Name BrewApi` | Runs; service restarts |
| `Restart-Service -Name Spooler` | Refused: the value is not in the `ValidateSet` |
| `Get-Process` | Not recognised |
| `Set-Content C:\x.txt 1` | Not recognised |
| `Get-Command` | Short list: the role's commands plus the few built-in JEA essentials |

## Marking notes

| Criterion | Evidence | Common errors |
|---|---|---|
| Valid files | Pass `Test-PSSessionConfigurationFile`; role parses | Role file not in a module folder; group name without domain prefix |
| Least privilege | Parameter values restricted; no `Set-Content`, `Start-Process`, `Invoke-Expression` | Exposing `Restart-Service` unrestricted |
| Registration script | Idempotent, elevated check, prints permissions | Hard-coded paths; not testing the config first |
| Evidence | Real output from APP01, a transcript file name, quoted lines | Pasting expected output; no transcript |
| Residual risk | At least two real risks with reasoning | "None"; or only generic statements |

Model residual risks: `Get-Service` without a name is not restricted by a `ValidateSet`; the virtual account is a local administrator, so a bug in a function is powerful; transcripts may contain sensitive output and need access control; the `HelpDesk` group membership process matters as much as the role; and JEA does not stop an attacker who is already an administrator.
