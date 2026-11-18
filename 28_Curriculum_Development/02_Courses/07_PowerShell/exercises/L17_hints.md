# C07-L17 Desired State Configuration: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: shape of the configuration</summary>

Copy the structure of `BrewbaseWeb.ps1`: `Configuration BrewbaseOps { param([string]$Root = 'C:\BrewOps') Import-DscResource -ModuleName PSDesiredStateConfiguration  Node 'localhost' { ... } }`. Build paths with `Join-Path $Root 'logs'` inside the property values; the Node block is ordinary PowerShell evaluated at compile time.
</details>

<details>
<summary>Hint 2: five resources, three types</summary>

Three `File` resources for the folders (`Type = 'Directory'`), one `File` for README.txt (`Contents = '...'`, no `Type` needed), one `Environment` (`Name`, `Value`, `Ensure`) and one `Registry` (`Key = 'HKEY_LOCAL_MACHINE\SOFTWARE\Brewbase'`, `ValueName`, `ValueData`, `ValueType = 'String'`). Use `Get-DscResource -Name Environment -Syntax` to see the allowed properties: `Environment` has no `Target` property, so do not invent one.
</details>

<details>
<summary>Hint 3: dependencies</summary>

`DependsOn = '[File]Root'` on the sub-folders and the README, where `Root` is the instance name of the root folder resource. After compiling, open `localhost.mof` and look for `DependsOn` entries to confirm.
</details>

<details>
<summary>Hint 4: proving idempotence</summary>

Run `Start-DscConfiguration -Path .\mof -Wait -Verbose -Force` twice in an elevated session. On the second run each resource's `Test` line ends with `in desired state` (or similar wording) and there are no lines saying a `Set` was invoked. Copy that verbose output into your note.
</details>

<details>
<summary>Hint 5: showing drift</summary>

`Remove-Item C:\BrewOps\README.txt`, then `Test-DscConfiguration -Detailed | Select-Object InDesiredState, ResourcesNotInDesiredState`. Reapply to restore it. `Test-DscConfiguration` without `-Detailed` returns just `True` or `False`.
</details>

<details>
<summary>Hint 6: the 200-server note</summary>

Think about where the servers are (Azure only, or Azure plus Linux), who runs the tool, and whether you need central compliance reporting. Machine Configuration gives central reporting for Azure; DSC v3 and Ansible cover Linux; DSC 1.1 does not run on Linux at all.
</details>
