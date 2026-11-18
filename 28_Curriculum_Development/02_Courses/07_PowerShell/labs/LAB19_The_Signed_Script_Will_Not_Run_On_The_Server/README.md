# C07-LAB19 The signed script will not run on the server

> Lesson: [C07-L19 Execution policy, signing and PowerShell security](../../lessons/L19_Execution_Policy_Signing_And_PowerShell_Security.md) · Tier: `local-vm` · Cost: Free · About 150 minutes · Status: draft · Automation: `partial` · Broken start: yes

## Objective

Three scripts refuse to run for three different reasons. Diagnose each refusal from the signature and file facts, fix it correctly **without** setting the policy to `Bypass`, run the scripts under `AllSigned` and `RemoteSigned`, record a transcript, and find your own commands in the script block log.

## Environment and cost

- Windows 10/11 or Windows Server with Windows PowerShell 5.1 (PowerShell 7 also works for most steps). Free. A disposable VM or a machine you own is best.
- Everything happens in your own user account (`CurrentUser` stores, `%TEMP%`). **No administrator rights** are needed except for step 10 (enable logging) which is optional and needs a local administrator.
- **Safety:** the lab certificate is self-signed and lab-only. Trusting a certificate in the Root store means Windows will trust anything signed by it for this account. Remove it at the end (Cleanup).

## Prerequisites

C07-L19 read; C07-L12 (modules) helpful.

## Tools and versions

Recorded: Windows 11, Windows PowerShell 5.1.26100.9711, non-administrator. Not run: PowerShell 7, any Group Policy, WDAC/AppLocker, the trust step, the logging policy.

## What you will build (sketch)

```text
%TEMP%\c07-lab19\
  Get-BrewHealth.ps1   signed, certificate not trusted yet
  Rotate-Logs.ps1      signed, then edited -> signature broken
  Import-Menu.ps1      unsigned, marked as downloaded (Zone.Identifier)
  Find-OwnBlocks.ps1   helper: searches event 4104 for a marker
  lab-cert.txt         thumbprint of the lab certificate in Cert:\CurrentUser\My
  transcripts\         your Start-Transcript output
```

## Steps

1. **Set up:** `powershell.exe -NoProfile -File .\setup.ps1`. Expected: `Lab folder: ...\c07-lab19` and the certificate subject and thumbprint.
2. **See it fail:** `.\check.ps1`. Expected: 7 `FAIL` lines. Each is a symptom.
3. **Diagnose without changing anything.** For each script run `Get-AuthenticodeSignature .\X.ps1 | Format-List Status, StatusMessage, SignerCertificate` and `Get-Item .\X.ps1 -Stream *`. Write one sentence per script: the status, the cause, the fix. Then try to run one under `powershell.exe -NoProfile -ExecutionPolicy AllSigned -File ...` and read the error.
4. **Fault 1, hash mismatch (`Rotate-Logs.ps1`):** compare the file with `files\Rotate-Logs.ps1` (`Compare-Object (Get-Content ...) (Get-Content ...)`). Decide whether the change (`KeepDays` 14 to 7) is acceptable. If yes, re-sign: `Set-AuthenticodeSignature .\Rotate-Logs.ps1 -Certificate (Get-Item Cert:\CurrentUser\My\<thumbprint>)`.
5. **Fault 2, Mark of the Web (`Import-Menu.ps1`):** read the script (`Get-Content`), confirm it is harmless, then `Unblock-File .\Import-Menu.ps1`. Confirm with `Get-Item .\Import-Menu.ps1 -Stream *`: only `:$DATA` remains.
6. **Run under the right policy:** `powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File .\Import-Menu.ps1`. Expected: `Menu import dry run: 12 drinks, 0 errors`.
7. **Fault 3, untrusted certificate:** the signature is intact but the signer is not trusted. Export the public certificate and trust it **for your user only**: `Export-Certificate`, then `Import-Certificate` into `Cert:\CurrentUser\TrustedPublisher` and into `Cert:\CurrentUser\Root` (Windows shows a Security Warning for the Root store: read it and choose Yes only because this is your own lab certificate). The solution script does the same with `.\solution.ps1 -TrustLabCertificate`.
8. **Run under AllSigned:** `powershell.exe -NoProfile -ExecutionPolicy AllSigned -File .\Get-BrewHealth.ps1`. Expected: one object with `Host`, `FreeGB`, `CheckedAtUtc`. Then `Rotate-Logs.ps1`.
9. **Transcript:** `Start-Transcript -Path .\transcripts\run1.txt`, run the three scripts, `Stop-Transcript`. Open the file and find the header (host, user, process ID) and your commands.
10. **Optional, administrator:** enable script block logging and module logging with Group Policy (`gpedit.msc`, Computer Configuration, Administrative Templates, Windows Components, Windows PowerShell). Run `'BrewMarker-123'` in a new PowerShell window, then `.\Find-OwnBlocks.ps1 -Marker BrewMarker-123`. Expected: one 4104 event. Without the policy it reports that nothing was found, because ordinary blocks are not logged.
11. **Check:** `.\check.ps1` until every line is `PASS`. If stuck, `.\solution.ps1 -TrustLabCertificate`.

## Validation

```powershell
.\check.ps1
```

Checks (read-only): the two signatures are intact (`Valid`, or `UnknownError` when the root is not yet trusted); `Import-Menu.ps1` has no `Zone.Identifier` stream; no `Bypass` or `Unrestricted` at the machine or user scope; the certificate is in `CurrentUser\TrustedPublisher` and `CurrentUser\Root`; the two signed scripts run under `AllSigned` and the third under `RemoteSigned` (each in a child `powershell.exe` with a process-scope policy); a transcript exists. After setup it **fails** (7 checks); after the solution **with** `-TrustLabCertificate` it should pass. Recorded on the authoring machine: after the solution **without** trust, 4 failures: the trust check and the two AllSigned runs.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `HashMismatch` | The file changed after signing | Review the change, then sign again |
| `NotSigned` after you edited a *signed* file | You appended text after the signature block | Remove the old `# SIG` block, edit, sign again |
| `UnknownError` / `A certificate chain processed, but terminated in a root certificate which is not trusted` | Self-signed certificate not in a trusted root | Step 7 (lab) or a deliberate enterprise trust deployment |
| `...is not digitally signed` under RemoteSigned | The file has a Mark of the Web and no signature | Read it, then `Unblock-File` (or sign it) |
| `...running scripts is disabled on this system` | Policy `Restricted` | Set `RemoteSigned` or `AllSigned` for the right scope |
| A prompt `Do you want to run software from this untrusted publisher?` | Chain trusted, publisher not in TrustedPublisher | Add the certificate to TrustedPublisher |
| Step 10 finds nothing | Logging policy not enabled, or the log is not refreshed | Enable by policy, restart the shell, run the marker command again |

## Cleanup

`.\cleanup.ps1` removes the lab folder and the certificate from `CurrentUser\My` and `TrustedPublisher`. If you trusted the certificate in the Root store, remove it there too (`certmgr.msc`, Trusted Root Certification Authorities, Certificates, find "BrewOps Lab Signing", Delete). If you enabled logging by policy only for this lab, set it back.

## Verification record

- Run on 2026-11-16, Windows 11, Windows PowerShell 5.1.26100.9711, non-administrator: `setup.ps1`, `check.ps1` (7 failures), `solution.ps1` (without trust), `check.ps1` (4 failures, all trust-related), `cleanup.ps1`.
- Not run: the trust step, any AllSigned success, timestamping (needs a timestamp server), Group Policy logging, event 4104 for ordinary script blocks, PowerShell 7.

## Stretch goals

- Add `-TimestampServer` to the signing command with a timestamp authority your organisation approves, and explain what changes when the certificate expires.
- Write a Pester test that fails when any `.ps1` in a folder has a signature status other than `Valid`.
- Read about App Control for Business (WDAC) in audit mode and list which of your scripts it would block.
