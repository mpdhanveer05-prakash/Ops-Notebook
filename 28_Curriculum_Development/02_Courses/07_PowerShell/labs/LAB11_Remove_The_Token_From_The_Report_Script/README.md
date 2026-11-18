# C07-LAB11 Remove the token from the report script

> Lesson: [C07-L11 Credentials and secrets](../../lessons/L11_Credentials_And_Secrets.md) · Tier: `local` · Cost: free · About 60 minutes · Status: draft

## Objective

Take a report script that contains a hard-coded (fake) API token, remove the secret, and make the script work unattended through an environment variable and interactively through a SecretManagement vault. Prove with a scanner that no secret remains.

## Environment and cost

Windows PowerShell 5.1 or PowerShell 7 on Windows, Linux or macOS. No account, and no network except to install the two modules for the optional vault step. The token is invented: `brew-FAKE-...`. Never use a real token in this lab.

## Prerequisites

C07-L10 and C07-L11 sections 1 to 7.

## Tools and versions

Windows PowerShell 5.1 (scripts run on build 5.1.26100.9711). Optional: Microsoft.PowerShell.SecretManagement 1.1.x and Microsoft.PowerShell.SecretStore 1.0.x.

## What you will build

```text
%TEMP%\c07-lab11\             (or the folder in $env:LAB_DIR)
  orders.json                 four fixture orders
  Get-BrewReport.ps1          starts with the token in line 3; ends with no secret
```

## Steps

1. **Create the starting state.**

   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File .\setup.ps1
   ```

   Expected output:

   ```text
   Lab folder ready: C:\Users\you\AppData\Local\Temp\c07-lab11
   Edit ...\Get-BrewReport.ps1 to remove the token, then run check.ps1
   ```

2. **See the problem.** Run `.\check.ps1` the same way. Expected (the starting script fails the scan and, having no token logic, the "clear message" test too):

   ```text
   PASS Get-BrewReport.ps1 exists
   FAIL no hard-coded secret in the script (found: brew-FAKE-0000-1111-2222-3333, token = 'brew-FAKE-0000-1111-2222-3333')
   PASS runs with BREWOPS_TOKEN and prints the status counts
   PASS output does not leak the token
   FAIL fails with a clear message when no token source is available
   2 check(s) failed
   ```

   Why: the scanner finds the literal, and the script cannot fail cleanly because it never asks for a token.

3. **Fix the script yourself.** Add `Get-BrewToken` (lesson section 5.1) and replace the `$token = '...'` line with `$token = Get-BrewToken`. Delete the old literal and its comment.

4. **Run it unattended.**

   ```powershell
   $env:BREWOPS_TOKEN = 'brew-FAKE-demo-0000-1111'
   & "$env:TEMP\c07-lab11\Get-BrewReport.ps1"
   Remove-Item Env:\BREWOPS_TOKEN
   ```

   Expected:

   ```text
   CANCELLED  1
   PAID       2
   PENDING    1
   ```

5. **Run it with no source.** Expected: `No token: set BREWOPS_TOKEN or store BrewOpsToken in a SecretManagement vault.` (If your machine has a registered vault holding `BrewOpsToken`, the script uses it and prints the report: that is the vault path working.)

6. **Optional, manual: the vault path.** Install the modules (`Install-Module Microsoft.PowerShell.SecretManagement, Microsoft.PowerShell.SecretStore -Scope CurrentUser`), then:

   ```powershell
   Register-SecretVault -Name BrewVault -ModuleName Microsoft.PowerShell.SecretStore -DefaultVault
   Set-Secret -Name BrewOpsToken -Secret (Read-Host -Prompt Token -AsSecureString)
   Get-SecretInfo
   ```

   Type `brew-FAKE-vault-0000-1111` when asked. Run the report without `BREWOPS_TOKEN`; it should print the counts. This step was **not executed** by the author.

7. **Check your work.**

   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File .\check.ps1
   ```

   Expected: five `PASS` lines and `All checks passed`. To see the reference answer instead, run `solution.ps1` and then `check.ps1`.

## Validation

`check.ps1` verifies: the script exists; the scanner (two regex patterns) finds no secret; with `BREWOPS_TOKEN` set the report prints the status counts (`PAID 2`, `PENDING 1`); the output does not contain the token; with no source the script fails with a message containing `No token` (skipped if SecretManagement is installed, since a vault may then answer). It exits non-zero on any failure.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `running scripts is disabled on this system` | Execution policy blocks local scripts | Use `-ExecutionPolicy Bypass` for this lab only, or `Set-ExecutionPolicy -Scope Process Bypass` |
| Counts are wrong, or one line of output | Windows PowerShell 5.1 does not unroll a JSON array piped straight from `ConvertFrom-Json` | Keep the `$orders = ...` assignment before the pipeline |
| `Get-Secret` asks for a password and hangs a script | SecretStore default authentication | Fine interactively; for unattended use read lesson 4.4 first |
| Step 5 prints the report instead of an error | A default vault already holds `BrewOpsToken` | Expected; use `Remove-Secret -Name BrewOpsToken` to test the failure |

## Cleanup

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\cleanup.ps1
```

Removes the lab folder. If you registered a vault for the lab: `Unregister-SecretVault -Name BrewVault`, and to wipe the local store, `Reset-SecretStore -Scope CurrentUser -Force`. Remove `Env:\BREWOPS_TOKEN` from your session if it is still set.

## Stretch goals

1. Add `-WhatIf` support (`[CmdletBinding(SupportsShouldProcess)]`) to a "rotate token" function that calls `Set-Secret`.
2. Extend the scanner with an entropy check for long random-looking strings.
3. Write a pre-commit hook (any language) that runs the scanner on staged `.ps1` files and refuses the commit on a hit.
