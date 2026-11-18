# C07-L12 Package the Brewbase toolkit: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: the folder layout</summary>

`BrewOps\` contains `BrewOps.psd1`, `BrewOps.psm1`, `Public\` and `Private\`. Each public function gets its own file named after the function (`Get-BrewOrderSummary.ps1`, `Test-BrewPort.ps1`). The slug helper goes in `Private\`.
</details>

<details>
<summary>Hint 2: the root module</summary>

List `Public\` and `Private\` with `Get-ChildItem -Path (Join-Path $PSScriptRoot 'Public')`, dot-source every file in a `foreach` (`. $file.FullName`), then `Export-ModuleMember -Function $public.BaseName`. If a function seems to vanish, check that you dot-sourced it inside the `.psm1` and not inside a function.
</details>

<details>
<summary>Hint 3: the manifest</summary>

Use `New-ModuleManifest -Path .\BrewOps\BrewOps.psd1 -RootModule BrewOps.psm1 -ModuleVersion 0.1.0 -Author ... -Description ... -PowerShellVersion 5.1 -CompatiblePSEditions Desktop,Core -FunctionsToExport ...` and pass the two function names as a list. Run `Test-ModuleManifest` and look at `ExportedFunctions`.
</details>

<details>
<summary>Hint 4: install and import in a clean process</summary>

Copy the finished folder to `<some folder>\modules\BrewOps\0.1.0\`, then in a *new* PowerShell process put that `modules` folder at the front of `$env:PSModulePath` and run `Import-Module BrewOps`. The version folder must match `ModuleVersion`.
</details>

<details>
<summary>Hint 5: the JSON array gotcha on Windows PowerShell 5.1</summary>

If `Get-BrewOrderSummary` returns one group with an empty name, assign the result of `ConvertFrom-Json` to a variable first and pipe the variable. Windows PowerShell 5.1 sends a JSON array down the pipeline as a single object when `ConvertFrom-Json` is piped straight into the next command.
</details>

<details>
<summary>Hint 6: PUBLISHING.md</summary>

Include: create and register the folder repository, `Publish-PSResource`, copy the folder to the VM, register it there, `Install-PSResource -TrustRepository`, and one command run on the VM. For the checklist use the nine points of section 10 in your own words.
</details>
