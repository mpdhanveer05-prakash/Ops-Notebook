# C07-L13 Make BrewOpsPorts portable: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: make sure you are running Pester 5</summary>

`Get-Module -ListAvailable Pester | Select-Object Version`. Windows PowerShell 5.1 has 3.4.0 in the box. Install 5 with `Install-Module Pester -MinimumVersion 5.0 -Scope CurrentUser -Force -SkipPublisherCheck`, then `Import-Module Pester -MinimumVersion 5.0`. A test file using `Should -Be` on Pester 3 fails with confusing parameter errors.
</details>

<details>
<summary>Hint 2: structure of the test file</summary>

Start with a `BeforeAll` that imports `..\BrewOpsPorts\BrewOpsPorts.psd1` (build the path with two `Join-Path` calls), then one `Describe` and a `Context` per function. Create all files under `$TestDrive`; never write to a real folder.
</details>

<details>
<summary>Hint 3: reading the five Linux failures</summary>

Ask in order: path, command, data. "A parameter cannot be found that matches parameter name 'Filter'" and a `cat` option error mean aliases resolved to native programs. "The term 'Get-WmiObject' is not recognized" is a Windows-only cmdlet. An expected `root/config/brewops.json` against a `root\config\...` result is a hard-coded separator. "Cannot find path ... defaults.json" when `Defaults.json` exists is a case mismatch.
</details>

<details>
<summary>Hint 4: the fixes</summary>

Replace `ls` and `cat` with `Get-ChildItem` and `Get-Content`. Replace `Get-WmiObject` with `[System.Runtime.InteropServices.RuntimeInformation]::OSDescription` and `[Environment]::MachineName`. Build the config path with nested `Join-Path`. Use the exact names `Data` and `Defaults.json`. Note that `Join-Path` takes only two path parts in Windows PowerShell 5.1, so nest the calls.
</details>

<details>
<summary>Hint 5: the mock</summary>

Mock a command used inside the module, for example `Mock Get-Content { throw 'boom' } -ModuleName BrewOpsPorts`, then assert the function throws and `Should -Invoke Get-Content -ModuleName BrewOpsPorts -Times 1 -Exactly`. Without `-ModuleName` the mock would not be seen by the function.
</details>

<details>
<summary>Hint 6: the analyser</summary>

Create the settings file from lesson 4.8, run `Invoke-ScriptAnalyzer -Path .\BrewOpsPorts -Recurse -Settings .\PSScriptAnalyzerSettings.psd1`, and fix every finding. If a rule seems wrong for a file, suppress it narrowly with a justification rather than disabling it for the project.
</details>
