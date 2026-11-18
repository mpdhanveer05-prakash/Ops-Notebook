# C07-L19 Execution policy, signing and PowerShell security: reference solution

Verified on 2026-11-16 on Windows 11 with Windows PowerShell 5.1.26100.9711, non-administrator, against the lab folder immediately after `setup.ps1` (the broken start). PowerShell 7 was not run.

## `Test-ScriptTrust.ps1`

```powershell
#Requires -Version 5.1
<#
.SYNOPSIS
    Reports whether each script file under a folder would run under AllSigned and RemoteSigned. Changes nothing.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Path,
    [switch]$FailOnBlocked
)
$ErrorActionPreference = 'Stop'
$files = Get-ChildItem -LiteralPath $Path -Recurse -File | Where-Object { $_.Extension -in '.ps1', '.psm1', '.psd1' }
$results = foreach ($f in $files) {
    $sig = Get-AuthenticodeSignature -LiteralPath $f.FullName
    $motw = [bool](Get-Item -LiteralPath $f.FullName -Stream * | Where-Object Stream -eq 'Zone.Identifier')
    $trusted = $sig.Status -eq 'Valid'
    $reason = switch ($sig.Status) {
        'Valid'        { 'Signed by a trusted publisher' }
        'HashMismatch' { 'File changed after signing' }
        'NotSigned'    { if ($motw) { 'Unsigned and marked as downloaded' } else { 'Unsigned' } }
        'UnknownError' { 'Signature intact but signer or root not trusted' }
        default        { "Signature status $($sig.Status)" }
    }
    [pscustomobject]@{
        Path            = $f.FullName
        SignatureStatus = [string]$sig.Status
        HasMarkOfTheWeb = $motw
        AllSigned       = if ($trusted) { 'Allowed' } else { 'Blocked' }
        RemoteSigned    = if ($trusted) { 'Allowed' } elseif ((-not $motw) -and ($sig.Status -eq 'NotSigned')) { 'Allowed' } else { 'Blocked' }
        Reason          = $reason
    }
}
$results
if ($FailOnBlocked -and ($results | Where-Object AllSigned -eq 'Blocked')) { exit 1 }
```

Recorded output against the broken lab folder (formatted one line per file):

```text
Find-OwnBlocks.ps1 NotSigned     MOTW=False All=Blocked  Remote=Allowed  Unsigned
Get-BrewHealth.ps1 UnknownError  MOTW=False All=Blocked  Remote=Blocked  Signature intact but signer or root not trusted
Import-Menu.ps1    NotSigned     MOTW=True  All=Blocked  Remote=Blocked  Unsigned and marked as downloaded
Rotate-Logs.ps1    HashMismatch  MOTW=False All=Blocked  Remote=Blocked  File changed after signing
```

## The note

The audit **predicts**; it does not run PowerShell's own checks. It cannot see a Group Policy setting that overrides the policy, an application control policy (which can block a `Valid` file or force Constrained Language Mode), AMSI, certificate revocation, or whether a publisher prompt would appear. Use it as a pre-flight report and still run the script on a test server.

## Marking notes

- **Correct statuses and reasons** for all four files (2 marks).
- **MOTW detected through the stream**, not by guessing (1 mark).
- **Both policy columns follow the rules**, including `Find-OwnBlocks.ps1` being allowed under `RemoteSigned` (2 marks).
- **Changes nothing and runs nothing** (no `Unblock-File`, no signing, no dot-sourcing) (2 marks).
- **`-FailOnBlocked` exit code** (1 mark).
- **The note** names application control and AMSI or another real gap (1 mark).
- Common errors: treating `UnknownError` as "intact and trusted"; using `Unblock-File` inside the audit; reading file content to guess the status.
