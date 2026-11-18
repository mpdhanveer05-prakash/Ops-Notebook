# C07-L01 Two PowerShells and a cross-platform setup: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: getting PowerShell 7 and finding it</summary>

On Windows run `winget install --id Microsoft.PowerShell --source winget`, then close the terminal and open a new one. In the new terminal `Get-Command pwsh` should show where it lives. If it does not, check your PATH and try a full sign-out. If winget is missing, use the MSI from the official releases page.
</details>

<details>
<summary>Hint 2: the profile marker</summary>

Each edition has its own profile. In `pwsh` run `$PROFILE` to get the path, create the file if it does not exist (guard with `Test-Path`), and add `$env:C07_PROFILE_MARKER = 'brewbase-c07'`. Do the same in `powershell.exe`. Start a **new** shell and test with `$env:C07_PROFILE_MARKER`; it must print `brewbase-c07`.
</details>

<details>
<summary>Hint 3: running the report so the marker is recorded</summary>

Do not use `-NoProfile` for the report runs, because the marker comes from the profile. Use `-OutFile` to write the JSON, for example `pwsh -File "$env:TEMP\c07-lab01\Get-ShellReport.ps1" -OutFile "$env:TEMP\c07-lab01\report-7.json"`. The file name must be `report-5.1.json` for Windows PowerShell and start with `report-7` for PowerShell 7.
</details>

<details>
<summary>Hint 4: the Linux report</summary>

Install PowerShell 7 in the VM with the commands from section 5.3, create `~/.config/powershell/Microsoft.PowerShell_profile.ps1` with the marker line, then run `pwsh -File ./Get-ShellReport.ps1 -OutFile report-7-linux.json`. Copy the file back (for WSL, the Windows drives are under `/mnt/c`). `Platform` should say `Linux` and `DirectorySeparator` should be `/`.
</details>

<details>
<summary>Hint 5: the differences to write about</summary>

Compare the reports field by field. `PSEdition` (Desktop or Core), `DotNetRuntime` (.NET Framework 4.8 against a recent .NET), `OS`, `DirectorySeparator` and `SetContentFirstByte` (E9 against C3, which is the encoding change). A script that would break on the move: anything using `Get-WmiObject`, `Get-EventLog`, a hard-coded backslash path, or `curl` as an alias.
</details>

<details>
<summary>Hint 6: choice.md</summary>

State the decision first ("PowerShell 7, version X, for all new scripts and for Linux"), then the exceptions ("5.1 for module Y and the existing scheduled tasks"), then the evidence (where you read the support date) and the next review date. Forty words is the minimum; one short paragraph per part is enough.
</details>
