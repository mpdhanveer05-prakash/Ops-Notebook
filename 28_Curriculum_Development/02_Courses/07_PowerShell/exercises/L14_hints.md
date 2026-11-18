# C07-L14 Delegate service restarts without admin rights: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: start from the generators</summary>

Use `New-PSRoleCapabilityFile` and `New-PSSessionConfigurationFile` to create files with the right schema, then edit. Validate the session file with `Test-PSSessionConfigurationFile` and read the role file with `Import-PowerShellDataFile` to catch syntax mistakes before you go near the server.
</details>

<details>
<summary>Hint 2: where the role file must live</summary>

JEA looks for role capabilities in a `RoleCapabilities` folder inside a **module** that is on the target's `PSModulePath`: for example `C:\Program Files\WindowsPowerShell\Modules\BrewHelpDesk\RoleCapabilities\BrewHelpDesk.psrc`. The module needs a manifest (`New-ModuleManifest`). The role name in the `.pssc` is the file name without extension.
</details>

<details>
<summary>Hint 3: restricting parameters</summary>

A visible cmdlet is a hashtable: `@{ Name = 'Restart-Service'; Parameters = @{ Name = 'Name'; ValidateSet = 'BrewApi', 'BrewWorker' } }`. Note the doubled `Name`: the first is the cmdlet name, the second is the parameter name.
</details>

<details>
<summary>Hint 4: a function instead of a raw cmdlet</summary>

Add `FunctionDefinitions = @(@{ Name = 'Get-BrewServiceStatus'; ScriptBlock = { Get-Service -Name BrewApi, BrewWorker | Select-Object Name, Status } })` and `VisibleFunctions = 'Get-BrewServiceStatus'` to the role. The function always asks for the same two services, so the help desk cannot widen the query.
</details>

<details>
<summary>Hint 5: registering and testing</summary>

Registration needs an elevated session on `APP01` and restarts WinRM briefly. Test from the client as a member of `HelpDesk`: `Enter-PSSession -ComputerName APP01 -ConfigurationName BrewHelpDesk`. Run `Get-Command` to list what the role exposes; it should be short.
</details>

<details>
<summary>Hint 6: the evidence</summary>

Copy the real console output into `EVIDENCE.md`. For the transcript, list the folder on `APP01` (`Get-ChildItem C:\ProgramData\JEAConfiguration\Transcripts`) and quote two lines. Residual risks to consider: `Get-Service` without `-Name` still lists everything, who may read the transcripts, how group membership is approved and reviewed, and what the virtual account can do outside the role (it is a local administrator on a member server).
</details>
