# C07-LAB01 Same shell, two operating systems

> Lesson: [C07-L01 Two PowerShells and a cross-platform setup](../../lessons/L01_Two_PowerShells_And_A_Cross_Platform_Setup.md) · Tier: `local-vm` · Cost: free · About 90 to 120 minutes · Status: draft

## Objective

Install PowerShell 7 on your own computer and on a second operating system (an Ubuntu 24.04 VM, or Ubuntu under WSL2), set up Visual Studio Code and a profile, run the same diagnostic script in every shell, and record which edition you would choose for Brewbase and why.

## Environment and cost

- Windows 10 or 11 (or macOS or Linux; skip the "Windows PowerShell 5.1" parts, they need Windows).
- A second operating system: an Ubuntu Server or Desktop 24.04 VM, or WSL2 with Ubuntu 24.04. If you have neither, do the Windows half and mark the Linux report as skipped.
- Internet access for the installers only. The lab scripts are offline. No accounts, no secrets, no paid services.

## Prerequisites

[C07-L01](../../lessons/L01_Two_PowerShells_And_A_Cross_Platform_Setup.md) read, and a terminal you can open (C01-L03).

## Tools and versions

Windows PowerShell 5.1 (in-box), PowerShell 7 current LTS (record the exact version), winget, Visual Studio Code with the PowerShell extension. The scripts were run on Windows PowerShell 5.1 (build 5.1.26100.9711) during authoring. They have **not** been run on PowerShell 7 or on Linux, and the install commands for PowerShell 7 were not executed on the authoring machine.

## What you will build

```text
<temp>/c07-lab01/
  Get-ShellReport.ps1   given: prints facts about the shell that runs it, as JSON
  report-5.1.json       you create: output from Windows PowerShell 5.1
  report-7.json         you create: output from PowerShell 7 on your computer
  report-7-linux.json   optional: output from PowerShell 7 on Ubuntu
  choice.md             you write: the edition you choose for Brewbase and why (at least 40 words)
```

`<temp>` is `$env:TEMP` on Windows and `/tmp` on Linux. Set `LAB_DIR` to use another folder (its name must end in `c07-lab01`).

## Steps

1. **Create the working folder.** From the lab folder, in any PowerShell:

   ```powershell
   powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\setup.ps1
   ```

   Expected output (path differs on your machine):

   ```text
   Lab folder ready: C:\Users\you\AppData\Local\Temp\c07-lab01
   Run Get-ShellReport.ps1 in each shell and save report-5.1.json, report-7.json (and optionally report-7-linux.json) here, then write choice.md.
   ```

   On Linux or macOS use `pwsh -File ./setup.ps1` once PowerShell 7 is installed.

2. **Install PowerShell 7 on your computer** (lesson section 5.2): `winget install --id Microsoft.PowerShell --source winget` on Windows. Open a new terminal and run `pwsh -NoProfile -Command '$PSVersionTable.PSVersion'`. Why: the check wants a report from a real PowerShell 7.

3. **Add a profile marker.** In PowerShell 7 run `code $PROFILE` (or `notepad $PROFILE`), add the line below, save, and start a new `pwsh`. Do the same in Windows PowerShell 5.1 (it has its own, separate profile file).

   ```powershell
   $env:C07_PROFILE_MARKER = 'brewbase-c07'
   ```

   Why: it proves your profile loads. The report records the marker, so run the report **with** your profile (no `-NoProfile`).

4. **Run the report in each shell** and save the output under the lab folder:

   ```powershell
   # Windows PowerShell 5.1
   powershell.exe -ExecutionPolicy Bypass -File "$env:TEMP\c07-lab01\Get-ShellReport.ps1" -OutFile "$env:TEMP\c07-lab01\report-5.1.json"
   # PowerShell 7 on Windows
   pwsh -File "$env:TEMP\c07-lab01\Get-ShellReport.ps1" -OutFile "$env:TEMP\c07-lab01\report-7.json"
   ```

   On the Ubuntu VM copy `Get-ShellReport.ps1` across, install PowerShell 7 (lesson section 5.3), add the same marker line to `~/.config/powershell/Microsoft.PowerShell_profile.ps1`, and run `pwsh -File ./Get-ShellReport.ps1 -OutFile report-7-linux.json`. Copy that file back into the lab folder (optional, but compare the two reports: `Platform`, `OS`, `DirectorySeparator` differ).

5. **Write `choice.md`**: which edition and version you would use for new Brewbase automation, which situations still need 5.1, and what support information you checked. At least 40 words.

6. **Compare the reports.** Open `report-5.1.json` and `report-7.json` and write down three differences. The lesson names them; the report proves them.

## Validation

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\check.ps1
# no PowerShell 7 yet? check the rest first:
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\check.ps1 -Allow51Only
```

`check.ps1` prints `PASS`/`FAIL` lines and exits 1 on any failure. It checks that the reports exist and have every field, that the 5.1 report says edition `Desktop` and version 5, that the 7 reports say `Core`, version 7 or later and UTF-8 as the default file encoding, that your profile marker was loaded, and that `choice.md` has at least 40 words. `solution.ps1` runs the report in every PowerShell it finds and writes a model `choice.md`; it injects the marker itself so your profile stays untouched. Use it after your own attempt.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `pwsh : The term 'pwsh' is not recognized` after installing | The terminal was opened before the install, so its PATH is old | Close and reopen the terminal, or sign out and in |
| `FAIL ... profile marker loaded marker is ''` | You ran with `-NoProfile`, or the marker line is in the wrong profile file | Run without `-NoProfile`; check the path with `$PROFILE` in that shell |
| `File ... cannot be loaded because running scripts is disabled` | Execution policy blocks the profile or script | `Get-ExecutionPolicy -List`; use `-ExecutionPolicy Bypass` for the lab scripts, or `Set-ExecutionPolicy -Scope CurrentUser RemoteSigned` |
| `FAIL ... default encoding is UTF-8 first byte E9` | The report was produced by Windows PowerShell 5.1 but saved under a 7 name | Rerun the report inside `pwsh` |
| winget says the package is not found | Old winget or source not refreshed | `winget source update`, or install the MSI from the official release page |

## Cleanup

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\cleanup.ps1
```

This removes the working folder only. Remove the marker line from your profiles yourself if you do not want it, and delete the VM if you created one only for this lab.

## Stretch goals

- Run `Get-ShellReport.ps1` on a macOS machine and add `report-7-macos.json`.
- Add a function to your profile that prints `Get-Date` and `$PSVersionTable.PSVersion` in the window title.
- Use `$PSStyle` (PowerShell 7) to colour the prompt, then confirm it does not exist in 5.1.
