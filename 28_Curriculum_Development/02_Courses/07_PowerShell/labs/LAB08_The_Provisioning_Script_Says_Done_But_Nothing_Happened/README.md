# C07-LAB08 The provisioning script says "done" but nothing happened

> Lesson: [C07-L08 Error handling and debugging](../../lessons/L08_Error_Handling_And_Debugging.md) · Tier: `local` · Cost: free · Troubleshooting scenario (starts broken) · About 90 minutes · Status: draft

## Objective

A provisioning script reports "Provisioning complete." and exits 0 while failing silently in four places. Find each fault with the debugger, strict mode and static analysis, fix the error handling, and prove it with failure-injection tests.

## Environment and cost

Windows with Windows PowerShell 5.1 or PowerShell 7 (the provided validator is a Windows batch file). No internet, accounts or paid services. Everything lives in `%TEMP%\c07-lab08` and is deleted by `cleanup.ps1`.

## Prerequisites

C07-L08 read. Optional: Visual Studio Code with the PowerShell extension, and PSScriptAnalyzer (`Install-Module PSScriptAnalyzer -Scope CurrentUser`).

## Tools and versions

Windows PowerShell 5.1 or PowerShell 7. `cmd.exe` and `findstr` (built into Windows). Authored and run on Windows PowerShell 5.1.26100; not run on PowerShell 7. The VS Code debugger and PSScriptAnalyzer steps were not run during authoring (no GUI and no Gallery module on the authoring machine).

## What you will build

```text
%TEMP%\c07-lab08\
  Provision-Brewbase.ps1   the script to fix (setup installs the broken one)
  validate.cmd             native validator: exit code 3 when a {{token}} is left unreplaced
  config.json              region and two services (orders-api, web)
  templates\               orders-api.tmpl, web.tmpl
```

The script renders `<service>.cfg` for each service from its template, validates the result with `validate.cmd` and writes `summary.txt` listing what it provisioned.

## Steps

1. **Set up** (from the lab folder). This installs the broken script:

   ```powershell
   powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\setup.ps1
   ```

2. **See the symptom.** The check fails, as it should:

   ```powershell
   powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\check.ps1
   ```

   Expected: `PASS` for a couple of checks and about nine `FAIL` lines, ending with `9 check(s) failed.`

3. **Run the script on a bad input yourself.** In `%TEMP%\c07-lab08` make a copy of `templates`, add a `payments.tmpl` entry to a copy of `config.json` without creating the template, and put `tier={{TIER}}` in a copy of `web.tmpl`. Run:

   ```powershell
   cd $env:TEMP\c07-lab08
   .\Provision-Brewbase.ps1 -ConfigPath .\mycfg.json -TemplateDir .\mytemplates -OutDir .\myout
   ```

   Expected (abridged): `OK orders-api`, `validate: unreplaced token in ...web.cfg`, `OK web`, a red `Copy-Item` error for payments, then `Provisioning complete.` Look at `myout\summary.txt`: it is empty.

4. **Find each fault.** Work through the four, using these tools:
   - *Swallowed error:* run with `$ErrorActionPreference = 'Stop'` at the top and see where the `catch` now fires. Put `Set-PSBreakpoint -Script .\Provision-Brewbase.ps1 -Line <the Copy-Item line>` and step.
   - *Ignored exit code:* after the `& $Validator` line add `Write-Host "exit: $LASTEXITCODE"` (or a `-Action` breakpoint) and compare with the printed complaint.
   - *Typo:* add `Set-StrictMode -Version Latest` and force a failure; read the error message.
   - *Empty pipeline:* put a breakpoint inside the `ForEach-Object` of the summary step (it never hits), or inspect `Get-ChildItem $OutDir` and the filter.

5. **Fix the script** so that: any failure for a service is caught, recorded and reported by name; the native exit code is checked; strict mode is on; the summary lists the services that were provisioned; the script throws (non-zero exit) at the end if any service failed or none were provisioned; and "Provisioning complete." appears only on full success. Do not hide errors with an empty `catch`.

6. **Check my work:**

   ```powershell
   powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\check.ps1
   ```

   Expected: `All checks passed.` If you are stuck, `solution.ps1` installs the reference fix; compare it with your version.

## Validation

`check.ps1` creates scenario folders under the lab folder and runs your script in a child process in each:

| Scenario | Must happen |
|---|---|
| T0 good config | exit 0; two `.cfg` files without leftover tokens; `summary.txt` lists `orders-api` and `web` |
| T1 missing template | non-zero exit; an error line naming `payments`; `payments` not in the summary |
| T2 unknown token in `web.tmpl` | non-zero exit; an error line naming `web`; `web` not in the summary |
| T3 empty service list | non-zero exit |
| T4 | "Provisioning complete." never appears after a failure |
| static | the script contains `Set-StrictMode -Version Latest` (or 2 and above) and reads `$LASTEXITCODE` |

It prints one `PASS` or `FAIL` line each and exits 1 if any fail. It fails after setup (the broken start) and passes after `solution.ps1`.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Parse error `':' was not followed by a valid variable name character` | `"$name: text"` inside a string | Write `"${name}: text"` |
| `Join-Path : Cannot bind argument to parameter 'Path' because it is an empty string` | `$PSScriptRoot` used in a `param()` default of a `[CmdletBinding()]` script on Windows PowerShell 5.1 | Set the default inside the body |
| Everything fails after you add strict mode | A property or variable is genuinely missing | Read the message; fix the name or test the property first |
| `T0` fails after your fix | Your fix broke the happy path | Run the script on the good config and read the output |
| `check.ps1` cannot find the script | You edited a copy | Edit `%TEMP%\c07-lab08\Provision-Brewbase.ps1` |

## Cleanup

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\cleanup.ps1
```

Deletes `%TEMP%\c07-lab08`.

## Stretch goals

- Run `Invoke-ScriptAnalyzer` on the broken and fixed scripts and list the rule names that fire.
- Make the script retry a failed copy twice before recording a failure.
- Write a Pester 5 test file for the four scenarios (preview of L13).
