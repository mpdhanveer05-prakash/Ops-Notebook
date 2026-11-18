---
id: C07-L19
course: C07
module: C07-M7
title: Execution policy, signing and PowerShell security
level: intermediate
type: hands-on
estimated_minutes: 150
prerequisites: [C07-L12]
environment: local-vm
cost: "Free. Everything runs in your own user account on a Windows machine; an optional step needs a local administrator."
tools: ["Windows PowerShell 5.1 (the lab was run on 5.1.26100.9711 as a non-administrator); PowerShell 7 current LTS behaves the same for the signing cmdlets on Windows", "New-SelfSignedCertificate, Set-AuthenticodeSignature, Get-AuthenticodeSignature, Unblock-File", "Group Policy editor (gpedit.msc) for the optional logging step"]
diagrams: [C07-D09]
labs: [C07-LAB19]
deprecations: []
status: draft
last_reviewed: 2026-11-16
validated_on: null
---

# Execution policy, signing and PowerShell security

## 1. Lesson introduction

The Brewbase platform team has a nightly maintenance script that works perfectly on the laptop where it was written. On the production jump server it dies with one line: `File ... cannot be loaded. A certificate chain processed, but terminated in a root certificate which is not trusted by the trust provider.` A colleague says "just run `Set-ExecutionPolicy Bypass`", and for ten seconds that looks like a fix.

It is not a fix. The jump server belongs to a security-conscious organisation that requires every script to be signed, records everything PowerShell runs, and blocks the language features attackers love. The script is not wrong; the server is doing its job, and your job is to understand each of its refusals well enough to satisfy it **legitimately**.

PowerShell is the most capable tool on a Windows machine, and attackers know it. That is why defenders instrument it so heavily. This lesson covers the controls in the order you will meet them: **execution policy** (a seat belt, not a locked door), **the Mark of the Web** on downloaded files, **code signing**, **logging and transcription** (what ran, and who ran it), and the harder controls: **Constrained Language Mode**, **application control**, **AMSI**, and the retired PowerShell 2.0 engine.

**The problem this lesson solves:** secured servers refuse unsigned, modified or downloaded scripts and log everything; if you cannot read the refusal, the temptation is to switch protection off. You will learn what each control does, what it does not do, and how to fix each refusal without weakening anything.

## 2. Prerequisites

- Modules and the Gallery from [C07-L12](L12_Modules_And_The_PowerShell_Gallery.md): what a module folder and a manifest are, because signing applies to every `.ps1`, `.psm1` and `.psd1` file in a module.
- Credentials and secrets from C07-L11: signing is about *integrity and origin*, secrets are about *confidentiality*; do not confuse them.
- From C03 (Windows administration, owner of the Windows security basics): what a certificate store is, and what a Group Policy setting is. This lesson only uses them.
- A Windows machine you may experiment on. Use a disposable VM if you can; you will create a certificate and, optionally, trust it.

**Self-check:**
1. What does a file path with `:` after the filename, such as `report.ps1:Zone.Identifier`, refer to?
2. What is the difference between the `CurrentUser` and `LocalMachine` scopes in a Windows certificate store?
3. Why is a hash (a fixed-length fingerprint of file content) useful for detecting a modified file?

## 3. Learning objectives

After this lesson you will be able to:

1. **Explain** execution policies, their scopes and precedence, and why they are a safety feature and not a security boundary.
2. **Sign** a script with a code-signing certificate, read its signature status, and run it under `AllSigned`.
3. **Enable and read** script block logging (event 4104), module logging and transcription.
4. **Explain** Constrained Language Mode, AMSI and application control, and how each affects a script.
5. **Diagnose** the three common refusals (hash mismatch, untrusted signer, Mark of the Web) and fix each without `Bypass`.

## 4. Conceptual explanation

### 4.1 Execution policy: a seat belt, not a locked door

An **execution policy** decides which script *files* the PowerShell host will start. It exists to stop **accidents**: double-clicking a script that arrived by e-mail, or running a file you did not mean to. Microsoft states plainly that it is not a security boundary, because a user who can type a command can always pass the same text another way: paste it into the console, pipe it to `Invoke-Expression`, or run `powershell -ExecutionPolicy Bypass -File x.ps1` (a command-line switch that overrides most settings). Execution policy only governs *script files*; it does not govern commands typed interactively.

So why bother? Because policy changes behaviour in the cases that matter for safety: it stops *unintentional* execution, and when set by Group Policy it makes the organisation's intent visible and testable. Treat it like a seat belt: you wear it, it prevents a class of mistakes, and nobody confuses it with a bank vault.

The policies (Windows):

| Policy | Meaning |
|---|---|
| `Restricted` | No script files run at all; only interactive commands. Default on Windows client editions (Windows 10 and 11). |
| `AllSigned` | Only scripts with a valid signature from a **trusted publisher** run. Even your own scripts must be signed. |
| `RemoteSigned` | Local scripts run unsigned; scripts that carry the **Mark of the Web** (downloaded) must be signed by a trusted publisher. Default on Windows Server. |
| `Unrestricted` | Everything runs; for downloaded scripts you are warned and asked. |
| `Bypass` | Nothing is blocked and nothing warns. Meant for hosts that embed PowerShell inside their own controls (build agents, installers). |
| `Undefined` | No policy at this scope; the next scope decides. |

On Linux and macOS the setting exists but is `Unrestricted` and is **not enforced**; the cmdlets are unavailable. Everything in this lesson about the policy applies to Windows.

### 4.2 Scopes and precedence

A policy can be set at five **scopes**. PowerShell evaluates them in a fixed order and uses the **first one that is not `Undefined`**:

1. `MachinePolicy`: set by the Group Policy "Turn on Script Execution" under *Computer Configuration*. Wins over everything.
2. `UserPolicy`: the same setting under *User Configuration*.
3. `Process`: only this PowerShell process (the `-ExecutionPolicy` switch, or `Set-ExecutionPolicy -Scope Process`). Disappears when the process ends.
4. `CurrentUser`: stored in the user's registry hive. Needs no administrator rights.
5. `LocalMachine`: stored machine-wide. Needs administrator rights.

You inspect it with `Get-ExecutionPolicy -List`. On the authoring machine:

```text
        Scope ExecutionPolicy
        ----- ---------------
MachinePolicy       Undefined
   UserPolicy       Undefined
      Process       Undefined
  CurrentUser    RemoteSigned
 LocalMachine       Undefined
```

The effective policy is `RemoteSigned`, because `CurrentUser` is the first scope that is defined. If `MachinePolicy` were `AllSigned`, nothing you set below it, including `-ExecutionPolicy Bypass`, would change the effective policy: a Group Policy setting **cannot be overridden by the user**. That is the difference between a policy you chose and a policy your organisation enforces, and why `Set-ExecutionPolicy Bypass` "does nothing" on managed servers (it prints an error that the setting is overridden by a more specific scope).

`Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope CurrentUser` is the safe change for a developer; use `-Scope Process` for a one-off. Do not change `LocalMachine` casually, and never leave `Bypass` set permanently at any scope.

### 4.3 The Mark of the Web, Zone.Identifier and Unblock-File

When a browser or mail client saves a file from the internet, Windows attaches a small piece of metadata to it: the **Mark of the Web (MOTW)**. On the NTFS file system a file can carry extra named data streams besides its normal content (the default stream is called `:$DATA`). The MOTW is a stream called **`Zone.Identifier`**, containing a **zone** number: 0 local computer, 1 local intranet, 2 trusted sites, 3 Internet, 4 restricted sites. The lab writes exactly this and reads it back:

```text
Stream          Length
------          ------
:$DATA             190
Zone.Identifier     75

[ZoneTransfer]
ZoneId=3
HostUrl=https://example.invalid/Import-Menu.ps1
```

Under `RemoteSigned`, a file with zone 3 is treated as *remote* and must be signed. Copying the file to a USB stick formatted FAT32, or through some archive tools, can silently drop the stream; extracting from a zip with a tool that propagates the stream can add it to every file. When a script "stopped working after we moved it", look at the streams first: `Get-Item .\x.ps1 -Stream *`.

`Unblock-File .\x.ps1` deletes the `Zone.Identifier` stream. It is a *statement of trust*, not a repair: it says "I have read this file and accept it". Read the file first, every time. Unblocking a folder of downloaded scripts with `Get-ChildItem | Unblock-File` without reading them throws away the one protection `RemoteSigned` gave you.

### 4.4 Code signing: what a signature proves

A **digital signature** attaches two things to a script: a hash of its content encrypted with the signer's **private key**, and the signer's **certificate** (which contains the matching **public key**). PowerShell appends them as a comment block at the end of the file, between `# SIG # Begin signature block` and `# SIG # End signature block`. When the script is loaded, PowerShell:

1. recomputes the hash of the file content **above** the block and compares it with the signed hash. A different hash means the file was edited after signing: status **`HashMismatch`**.
2. validates the certificate **chain**: is the signing certificate issued by an authority that ends in a **trusted root** certificate in the store? If the chain ends in an unknown root: status **`UnknownError`** with the message *a certificate chain processed, but terminated in a root certificate which is not trusted*. (The exact status name for this case differs between versions, so read `StatusMessage`.)
3. checks that the certificate is valid for **code signing** (the *Enhanced Key Usage* `1.3.6.1.5.5.7.3.3`) and not expired or revoked at signing time.
4. under `AllSigned`, checks that the signer is a **trusted publisher** (certificate in the `TrustedPublisher` store), otherwise asks whether to run software from this untrusted publisher.

What a signature proves: *this exact text was approved by the holder of this key and has not changed since*. What it does **not** prove: that the script is safe. A signed script can be malicious if the holder of the key is. So signing answers "who approved it and has it changed", and you still need review.

The statuses you will see from `Get-AuthenticodeSignature` are `Valid`, `NotSigned`, `HashMismatch`, `UnknownError` (chain problems, with a message), `NotTrusted` (signer explicitly distrusted), `NotSupportedFileFormat` and `Incompatible`.

**Certificates.** Production signing uses a certificate from an enterprise certification authority (CA, often Active Directory Certificate Services) or a public code-signing CA, so every machine in the organisation already trusts the root. Training uses a **self-signed** certificate that you create and trust yourself. The code is identical; only the trust differs. The private key should live in a protected place (a hardware token, an HSM or a key vault in production); a signing key on a developer laptop is a credential like any other (C07-L11).

**Timestamping.** A certificate eventually expires, and then a script signed with it looks invalid. If you sign with `-TimestampServer <url>`, a trusted timestamp authority adds a countersignature proving *when* the signature was made, so the signature stays valid after the certificate expires as long as it was valid at signing time. Production signing should always timestamp. The lab does not (it needs an internet timestamp service and the lab certificate lasts 30 days).

### 4.5 Logging: script block logging, module logging, transcription

Preventing everything is impossible, so defenders **record**. PowerShell has three built-in recorders, each enabled by Group Policy under *Administrative Templates, Windows Components, Windows PowerShell*:

- **Script block logging** writes the text of each block of code PowerShell compiles to the event log `Microsoft-Windows-PowerShell/Operational` as **event ID 4104**. Because it logs what PowerShell *compiled*, it records the deobfuscated code: a script that builds its commands from encoded strings is logged after decoding. A long block is split across several events (`Creating Scriptblock text (1 of 3)`).
- **Module logging** writes pipeline execution details (the commands and the parameter values bound to them) for the modules you list, as **event ID 4103**. Use `*` for all modules.
- **Transcription** writes a text file of every session's input and output to a folder you choose (ideally a write-only share), with a header showing user, host and process. You can start one by hand with `Start-Transcript` (the lab does) or force it for everyone by policy.

Two details learners miss. First, **even without any policy**, PowerShell 5 and later log script blocks that contain strings it rates as suspicious (certain .NET reflection and download-and-execute patterns) as **Warning** level 4104 events. On the authoring machine the log already contained such events before any policy was set. Second, the logs contain **everything typed**, including secrets in command lines; protect the log and the transcript folder like credentials, and write scripts so secrets never appear as plain text (C07-L11).

### 4.6 Constrained Language Mode, application control and AMSI

Logging tells you what happened. Three further controls limit what can happen.

**Constrained Language Mode (CLM).** PowerShell has a **language mode**: `FullLanguage` (everything) or `ConstrainedLanguage` (a restricted subset). In CLM you can still run cmdlets and use variables, loops and functions, but you **cannot** create arbitrary .NET objects, call most .NET methods, use `Add-Type` to compile C#, or use COM objects freely. Check the current mode with `$ExecutionContext.SessionState.LanguageMode`; on the authoring machine it prints `FullLanguage`. You do not normally switch CLM on by hand. It is switched on **automatically** when an application control policy is enforced, for any script that the policy does not trust.

**Application control.** *App Control for Business* (the current name of Windows Defender Application Control, WDAC) and *AppLocker* are Windows features that decide which programs and scripts may run at all, by rules about publisher, path or file hash. With an enforced policy, a script that the policy *trusts* (for example, signed by an approved publisher) runs in `FullLanguage`; every other script runs in `ConstrainedLanguage`. This is the control that is a real **security boundary**, unlike the execution policy, because the operating system enforces it and the user cannot override it with a setting. It is also the reason a script that "works on my laptop" may fail on a server with a message such as *Cannot create type. Only core types are supported in this language mode*: the script uses `Add-Type` or `[System.Something]::new()` and the server runs it in CLM. The fixes are to rewrite the script with cmdlets, or to have the platform team sign it with a publisher the policy trusts. The fix is **not** to ask for the policy to be turned off. Application control is a concept in this course; deploying it belongs to the security courses.

**AMSI, the Antimalware Scan Interface.** Windows gives antivirus products a way to inspect content **at the moment it is about to run**, even if it was never written to disk. PowerShell hands each script block, after it has been decoded, to AMSI. If the installed antimalware product recognises it as malicious, the block is stopped with an error such as `This script contains malicious content and has been blocked by your antivirus software.` AMSI is why heavy obfuscation does not help attackers on a defended host (the decoded text is what is scanned) and why a perfectly innocent script can occasionally be blocked: it was *written to look like* something malicious, for example a long encoded string passed to `Invoke-Expression`. If your own script is blocked, do not hunt for ways around AMSI. Remove the pattern (use real parameters instead of encoded strings), and if you still think it is a false positive, report the sample to the antimalware vendor.

### 4.7 Removing PowerShell 2.0 and downgrade attacks

Windows PowerShell 2.0 (2009) has none of the controls above: no script block logging, no AMSI, no CLM. If an attacker can run `powershell -Version 2`, the old engine starts and the controls vanish. That is a **downgrade attack**. Windows shipped the engine as an optional feature (`MicrosoftWindowsPowerShellV2`) for compatibility; it has been deprecated since 2017 and Microsoft has been removing it from current Windows releases. Two practical rules: **disable or remove** the feature on every machine that still has it (check with `Get-WindowsOptionalFeature -Online -FeatureName MicrosoftWindowsPowerShellV2*`, which needs administrator rights; not run on the authoring machine), and make sure your own scripts never need `-Version 2`. PowerShell 7 does not contain a 2.0 engine at all.

### 4.8 The security model in one sentence each

- **Execution policy**: stops accidents; not a boundary.
- **MOTW**: marks where a file came from.
- **Signing**: proves who approved exactly this text.
- **Logging and transcription**: record what ran, after the fact.
- **CLM and application control**: restrict what untrusted scripts can do; this one is a boundary.
- **AMSI**: lets antimalware inspect what is about to run.

Layers, not walls: each covers a gap in the others.

## 5. Architecture and working principles

```mermaid
%% C07-D09 Execution policy and signing decision flow
%% Used in: C07-L19. Alt text: A flowchart of what happens when a script file is started. PowerShell reads the effective execution policy; Restricted blocks all script files; Bypass runs everything. For AllSigned and RemoteSigned it checks whether a signature is required, then whether the signature is intact, then whether the signer is trusted, and finally the Mark of the Web. Each refusal points to its fix. Constrained Language Mode, AMSI and logging apply after the file is allowed to run.
flowchart TD
    S["Script file started"] --> P{"Effective execution policy?<br/>Get-ExecutionPolicy -List<br/>(first defined scope wins)"}
    P -- "Restricted" --> X1["Blocked: running scripts is disabled<br/>Fix: choose RemoteSigned or AllSigned"]
    P -- "Bypass / Unrestricted" --> RUN
    P -- "AllSigned" --> SIG{"Signed and signature intact?<br/>Get-AuthenticodeSignature"}
    P -- "RemoteSigned" --> MOTW{"Mark of the Web present?<br/>(Zone.Identifier stream)"}
    MOTW -- "no: local file" --> RUN
    MOTW -- "yes: downloaded" --> SIG
    SIG -- "NotSigned" --> X2["Blocked: not digitally signed<br/>Fix: review, then sign it - or Unblock-File for RemoteSigned"]
    SIG -- "HashMismatch" --> X3["Blocked: file changed after signing<br/>Fix: review the change, then re-sign"]
    SIG -- "intact" --> TR{"Chain ends in a trusted root<br/>and signer is a trusted publisher?"}
    TR -- "root not trusted" --> X4["Blocked: certificate chain not trusted<br/>Fix: distribute the root deliberately; never disable the check"]
    TR -- "publisher unknown" --> X5["Prompt or block under AllSigned<br/>Fix: add to Trusted Publishers by policy"]
    TR -- "trusted" --> RUN["Script is allowed to start"]
    RUN --> LM{"Language mode and<br/>application control"}
    LM -- "Constrained (WDAC / AppLocker policy)" --> CLM["Runs with limited language: no arbitrary .NET, no Add-Type"]
    LM -- "Full" --> AMSI["AMSI scans script content<br/>before it executes"]
    CLM --> AMSI
    AMSI --> LOG["Script block logging 4104, module logging,<br/>transcription record what ran"]
```

*Figure C07-D09: what PowerShell decides, in order, when you start a script file on Windows. Every blocked box is a refusal with a legitimate fix.*

How to read it:

1. PowerShell first computes the **effective policy** from the five scopes; the first defined scope wins and Group Policy beats the user.
2. `Restricted` stops here. `Bypass` and `Unrestricted` skip the signature checks.
3. `RemoteSigned` asks whether the file carries a Mark of the Web; a local file runs, a downloaded file must pass the signature checks. `AllSigned` goes straight to the signature checks.
4. The signature must exist, and its hash must match the content (so editing a signed file breaks it).
5. The certificate chain must end in a trusted root and, under `AllSigned`, the signer must be a trusted publisher.
6. Only then is the file allowed to start; application control can still run it in Constrained Language Mode, AMSI scans each block, and logging records what ran.

*Alt text: a decision flow from the execution policy through signature, trust and Mark of the Web checks to Constrained Language Mode, AMSI and logging, with a fix beside each refusal.*

**What the signature block looks like.** After signing, the end of a script gains a comment block. The lab's `Rotate-Logs.ps1` ends with:

```text
# SIG # Begin signature block
# MIIF... (base64 text, many lines)
# TogW/G10cRmO7aAYdSre8g==
# SIG # End signature block
```

Two consequences follow directly from how the hash works. **The block must stay last**: appending any text *after* the block (for example `Add-Content` to a signed file) makes PowerShell stop recognising the signature at all, and the status becomes `NotSigned` rather than `HashMismatch`; the authoring run confirmed this. And **any edit above the block** gives `HashMismatch`, even a changed comment or a different line ending. Re-signing replaces the old block.

**Trust is a store lookup, not magic.** Windows keeps certificates in *stores*: `Cert:\CurrentUser\My` (your own certificates with private keys), `Root` (trusted root authorities), `TrustedPublisher` (signers you accept). Group Policy can push certificates into the `LocalMachine` versions of these stores on every server; that is how an enterprise makes "signed by our code-signing CA" trusted everywhere without touching each script.

## 6. Real-world engineering examples

Illustrative scenarios.

- **The hotfix that was not a hotfix.** An engineer fixed a typo in a signed deployment script on the server with Notepad. The next run failed with `HashMismatch`. The correct fix was to make the change in the repository, review it, and let the release job re-sign. Editing the file on the server would have bypassed review even if signing had been disabled.
- **`Bypass` in the build pipeline.** A pipeline ran its scripts with `-ExecutionPolicy Bypass` because the agent has no signing certificate. That is defensible, since the agent runs only code from the repository, but the *deployed* scripts on production servers were still signed and checked at `AllSigned`. The two places had different purposes and different settings.
- **The zip that carried the mark.** A team shared scripts in an e-mailed zip. Extracted on a server, every file had `ZoneId=3` and `RemoteSigned` blocked all of them. Someone ran `Get-ChildItem -Recurse | Unblock-File` and moved on; six months later an audit found a script in that batch that had been modified in transit. Reading the file before unblocking is the step that matters.
- **A 4104 event saved an investigation.** A server began making odd outbound connections. Script block logging showed the exact decoded commands a scheduled task had run, with the account that ran them. Without the log, the encoded command line in the task definition would have been unreadable.
- **CLM on the jump server.** Scripts using `Add-Type` for a speed-up failed on servers with an enforced policy. The team replaced the inline C# with cmdlets and had the module signed by the platform team; the same code then ran in `FullLanguage` because the policy trusted that signer.
- **The expired certificate.** A signing certificate expired on a Friday and every script signed without a timestamp stopped running under `AllSigned`. Re-signing 200 files over the weekend led to two rules: always timestamp, and calendar the certificate expiry.

## 7. Technical demonstration

**What was and was not run.** Everything below marked "recorded" was run on Windows 11 with Windows PowerShell 5.1.26100.9711 as a non-administrator. **Not run:** trusting the lab certificate (the machine's trust store was deliberately left alone), so no `Valid` status and no successful `AllSigned` run was recorded; Group Policy logging (needs administrator rights); WDAC/AppLocker; PowerShell 7 (not installed). Those parts are described from Microsoft's documented behaviour and labelled "expected".

### 7.1 Create a lab code-signing certificate and sign a script

```powershell
$cert = New-SelfSignedCertificate -Type CodeSigningCert `
    -Subject 'CN=BrewOps Lab Signing (lab only)' `
    -CertStoreLocation Cert:\CurrentUser\My -NotAfter (Get-Date).AddDays(30)
$cert | Format-List Subject, NotAfter, HasPrivateKey, EnhancedKeyUsageList
Set-AuthenticodeSignature -FilePath .\Get-BrewHealth.ps1 -Certificate $cert
```

Flags: `-Type CodeSigningCert` sets the code-signing usage; `-CertStoreLocation` puts the certificate and its private key in your personal store (no administrator rights); `-NotAfter` keeps the lab certificate short-lived.

```text
Subject              : CN=BrewOps Lab Signing (lab only) 35932
NotAfter             : 16-12-2026 20:14:34
HasPrivateKey        : True
EnhancedKeyUsageList : {Code Signing (1.3.6.1.5.5.7.3.3)}
```

(The lab appends a random number to the subject so each run creates a distinct certificate.)

### 7.2 Read the three refusals (recorded)

After `setup.ps1` signs two scripts, edits one, and marks the third as downloaded:

```powershell
foreach ($f in 'Get-BrewHealth.ps1','Rotate-Logs.ps1','Import-Menu.ps1') {
    $s = Get-AuthenticodeSignature .\$f
    '{0,-18} {1,-13} signer={2}' -f $f, $s.Status, $(if ($s.SignerCertificate) { $s.SignerCertificate.Subject } else { '(none)' })
}
```

```text
Get-BrewHealth.ps1 UnknownError  signer=CN=BrewOps Lab Signing (lab only) 35932
Rotate-Logs.ps1    HashMismatch  signer=CN=BrewOps Lab Signing (lab only) 35932
Import-Menu.ps1    NotSigned     signer=(none)
```

Three different statuses, three different causes. `UnknownError` with a signer present means the signature is intact but the chain is not trusted. `StatusMessage` says so:

```text
A certificate chain processed, but terminated in a root certificate which is not trusted by the trust provider
```

`HashMismatch` means the file body changed after signing. `NotSigned` for `Import-Menu.ps1` is not an error by itself: it was never signed; the problem is the Mark of the Web, shown with `Get-Item .\Import-Menu.ps1 -Stream *` (section 4.3).

### 7.3 What each policy does to each script (recorded)

`powershell.exe -NoProfile -ExecutionPolicy <policy> -File <script>` sets the policy for that one process. Under `RemoteSigned`, the downloaded unsigned script is refused:

```text
File ...\b.ps1 cannot be loaded. The file ...\b.ps1 is not digitally signed. You cannot run this script on the
current system. For more information about running scripts and setting execution policy, see about_Execution_Policies
```

After reading the file and running `Unblock-File`, the same command prints the script's output. Under `Restricted`, the same file fails differently, which tells you the policy and not the file is the problem:

```text
File ...\b.ps1 cannot be loaded because running scripts is disabled on this system. For more information, see about_Execution_Policies
```

Under `AllSigned`, the signed-but-untrusted script from 7.2 failed with the "root certificate which is not trusted" text and exit code 1 (the lab's `check.ps1` records this). A script that edits a signed file by *appending* text gives `NotSigned` instead of `HashMismatch`, as section 5 explained; the lab's fault edits above the block so you meet `HashMismatch`.

### 7.4 Fix each refusal correctly

```powershell
# Fault 1: review what changed, then re-sign.
Compare-Object (Get-Content .\files\Rotate-Logs.ps1) (Get-Content .\Rotate-Logs.ps1 | Where-Object { $_ -notlike '# SIG*' -and $_ -notmatch '^# [A-Za-z0-9+/=]{20,}$' })
Set-AuthenticodeSignature .\Rotate-Logs.ps1 -Certificate (Get-Item Cert:\CurrentUser\My\<thumbprint>)

# Fault 2: read it, then remove the Mark of the Web.
Get-Content .\Import-Menu.ps1
Unblock-File .\Import-Menu.ps1

# Fault 3: trust the signer FOR THIS ACCOUNT (lab only). In an enterprise a policy deploys the root and the publisher.
Export-Certificate -Cert $cert -FilePath .\lab-cert.cer
Import-Certificate -FilePath .\lab-cert.cer -CertStoreLocation Cert:\CurrentUser\TrustedPublisher
Import-Certificate -FilePath .\lab-cert.cer -CertStoreLocation Cert:\CurrentUser\Root   # Windows shows a Security Warning
```

Recorded: after fixes 1 and 2 (without trust), `check.ps1` reported the two signatures intact and no Mark of the Web; the only failures left were the trust check and the two `AllSigned` runs. **Expected, not recorded:** after fault 3 `Get-AuthenticodeSignature` reports `Valid` and `powershell.exe -ExecutionPolicy AllSigned -File .\Get-BrewHealth.ps1` prints one object with `Host`, `FreeGB` and `CheckedAtUtc`.

Notice what you did **not** do: set `Bypass`, lower the policy, or disable a check. The root of trust moved from nothing to a certificate that *you* decided to trust.

### 7.5 Transcription (recorded)

```powershell
Start-Transcript -Path .\transcripts\demo.txt
'hello'
Stop-Transcript
```

The file starts with a header (user and machine names replaced here):

```text
**********************
Windows PowerShell transcript start
Start time: 20261116201447
Username: OCNHOU\<user>
RunAs User: OCNHOU\<user>
Machine: <host> (Microsoft Windows NT 10.0.26200.0)
Host Application: C:\WINDOWS\System32\WindowsPowerShell\v1.0\powershell.exe -NoProfile -File ...
Process ID: 58728
PSVersion: 5.1.26100.9711
**********************
hello
**********************
Windows PowerShell transcript end
End time: 20261116201447
**********************
```

The header answers who, where, with which engine and which process. Anything typed or printed is in the file, so a secret echoed to the console would be too.

### 7.6 Script block logging: reading event 4104

Without administrator rights the log can still be read:

```powershell
Get-WinEvent -FilterHashtable @{ LogName = 'Microsoft-Windows-PowerShell/Operational'; Id = 4104 } -MaxEvents 5
```

On the authoring machine the newest 4104 events were already present at level **Warning**, because PowerShell logs blocks it rates suspicious even with no policy. Their message begins `Creating Scriptblock text (1 of 1):` followed by the code. To log **every** block you enable the policy (administrator required, **not run**): in `gpedit.msc`, *Computer Configuration, Administrative Templates, Windows Components, Windows PowerShell*, enable *Turn on PowerShell Script Block Logging*, *Turn on Module Logging* (add `*`) and *Turn on PowerShell Transcription* (set an output folder). The setting lives under the registry key `HKLM\SOFTWARE\Policies\Microsoft\Windows\PowerShell\ScriptBlockLogging`; the authoring account was **denied** creating the same key under `HKCU`, which is a small demonstration that policy keys are protected. Then:

```powershell
'BrewMarker-123'
.\Find-OwnBlocks.ps1 -Marker BrewMarker-123
```

Expected with the policy on: one row with the time, a level of `Verbose` and the length of the block. Without the policy it reports that nothing was found, as shown above in its message text (the helper itself was not run on the authoring machine).

## 8. Hands-on lab

The full lab is in [`../labs/LAB19_The_Signed_Script_Will_Not_Run_On_The_Server/README.md`](../labs/LAB19_The_Signed_Script_Will_Not_Run_On_The_Server/README.md). Summary:

- **Starting state (broken):** `setup.ps1` creates a lab certificate, three scripts, signs two, then edits one, marks one as downloaded and leaves the certificate untrusted. `check.ps1` reports 7 failures.
- **Your task:** diagnose each refusal from `Get-AuthenticodeSignature` and `Get-Item -Stream *`, fix it without `Bypass`, trust the lab certificate for your user only, run under `AllSigned` and `RemoteSigned`, record a transcript, and (optionally, as administrator) enable script block logging and find your own command.
- **Validation:** `check.ps1`; after the solution it passes once you grant trust.
- **Cost:** free. Remove the certificate afterwards, including from the Root store.
- **Automation level:** `partial`. The scripts ran on Windows 11 with PowerShell 5.1; the trust step and the logging policy need the learner and were not run by the authors.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `...is not digitally signed` | Unsigned script under `AllSigned`, or a downloaded unsigned script under `RemoteSigned` | Sign it (AllSigned); read and `Unblock-File` (RemoteSigned) |
| `HashMismatch` | File edited after signing | Review the change, then re-sign |
| `NotSigned` on a file you signed | Text appended after the signature block | Remove the old block, edit, sign again |
| `A certificate chain processed, but terminated in a root certificate which is not trusted` | Signer's root not trusted on this machine | Deploy the root and publisher by policy; in the lab, step 7 |
| `running scripts is disabled on this system` | Effective policy `Restricted` | `Set-ExecutionPolicy RemoteSigned -Scope CurrentUser` (or ask for the Group Policy to change) |
| `Set-ExecutionPolicy` succeeds but nothing changes | A more specific scope (Group Policy) overrides | `Get-ExecutionPolicy -List`; change the policy at its source |
| Signed script fails after the certificate expired | No timestamp | Re-sign with `-TimestampServer` in future |
| `Cannot create type. Only core types are supported in this language mode` | Constrained Language Mode from application control | Replace `Add-Type`/.NET calls with cmdlets, or get the script signed by a trusted publisher |
| `This script contains malicious content and has been blocked` | AMSI rated the content malicious | Remove encoded or obfuscated patterns; report false positives to the vendor |
| Everything in a folder is blocked after an unzip | Archive propagated the Mark of the Web | Read the files; unblock deliberately |
| No 4104 events for your commands | Script block logging not enabled by policy | Enable the policy; restart the shell |

**General recipe.** (1) `Get-ExecutionPolicy -List`: who decides? (2) `Get-AuthenticodeSignature`: status and `StatusMessage`. (3) `Get-Item -Stream *`: Mark of the Web? (4) `$ExecutionContext.SessionState.LanguageMode`: constrained? (5) Read the log. Fix the *cause*; never make the check weaker.

## 10. Best practices

- **Never set `Bypass` to make a problem go away.** Find which control refused and why. `Bypass` is for embedded hosts that have their own controls.
- **Set policy at the right scope.** Developers: `RemoteSigned` at `CurrentUser`. One-off: `-Scope Process`. Servers: Group Policy (`MachinePolicy`) so users cannot override it.
- **Review before you trust.** Read a script before `Unblock-File`, and review a change before re-signing.
- **Sign in the release job, not on a laptop.** The signing key belongs in a protected place; every signature should come from a reviewed commit.
- **Always timestamp** production signatures, and calendar the certificate's expiry.
- **Sign everything that ships:** `.ps1`, `.psm1`, `.psd1`, and format files. An unsigned file in a signed module breaks `AllSigned`.
- **Record what ran:** script block logging, module logging and transcription to a protected location; keep the logs long enough to investigate.
- **Keep secrets out of commands.** Logs and transcripts capture everything typed (C07-L11).
- **Write scripts that survive Constrained Language Mode:** prefer cmdlets to `Add-Type` and raw .NET calls.
- **Disable the PowerShell 2.0 feature** and never depend on it.
- **Do not fight AMSI.** If your script is blocked, change the script.
- **Treat a self-signed certificate as a lab tool.** In production use a CA your organisation already trusts.

## 11. Knowledge check

1. **(Multiple choice)** `Get-ExecutionPolicy -List` shows `MachinePolicy = AllSigned` and `CurrentUser = RemoteSigned`. Which policy is effective? a) `RemoteSigned` b) `AllSigned` c) `Restricted` d) `Bypass`
2. **(Conceptual)** Why does Microsoft say the execution policy is not a security boundary? Name two ways a user who can type commands gets around it.
3. **(Output interpretation)** `Get-AuthenticodeSignature .\Sync.ps1` shows `Status : HashMismatch`. What happened, and what is the correct next step?
4. **(Output interpretation)** `Get-Item .\Import.ps1 -Stream *` lists `:$DATA` and `Zone.Identifier`. What does that mean for a `RemoteSigned` server, and what must you do before running `Unblock-File`?
5. **(Scenario)** A signed script prints `A certificate chain processed, but terminated in a root certificate which is not trusted by the trust provider` on a server but runs on your laptop, where you created the certificate yourself. Explain the cause and name two legitimate fixes.
6. **(Scenario)** A script that worked yesterday now fails with `Cannot create type. Only core types are supported in this language mode`. What changed on the server, and how do you fix the script?
7. **(Conceptual)** What is the difference between event 4104 and event 4103, and why does script block logging record the *decoded* text of an encoded command?
8. **(Practical)** Write the commands to (a) show the effective execution policy and where it comes from, (b) set `RemoteSigned` for only your user, (c) show whether a file has a Mark of the Web, (d) show a signature's status and message.
9. **(Decision)** For each control say whether it is a security boundary, a safety feature or a detection control: execution policy, application control, transcription, AMSI.
10. **(Scenario)** The team's signing certificate expired on Friday and scripts signed last month fail under `AllSigned`. What should have been done at signing time, and what do you do now?

Answers with explanations: [`../exercises/L19_answers.md`](../exercises/L19_answers.md)

## 12. Practical assignment

**Write a script-trust audit.** Write `Test-ScriptTrust.ps1` that takes a folder and reports, for every `.ps1`, `.psm1` and `.psd1` file under it, whether it would run under `AllSigned` and `RemoteSigned`, and why not.

**Acceptance criteria** (tested against the lab folder after `setup.ps1`, before you fix anything):

- One object per file with `Path`, `SignatureStatus`, `HasMarkOfTheWeb` (boolean), `AllSigned` (`Allowed` or `Blocked`), `RemoteSigned` (`Allowed` or `Blocked`) and `Reason` (a short sentence naming the cause: for example `File changed after signing`).
- A file with `Valid` status is `Allowed` under both; a file with `HashMismatch`, `NotSigned` or an untrusted chain is `Blocked` under `AllSigned`; an unsigned local file with no Mark of the Web is `Allowed` under `RemoteSigned`; an unsigned file with a Mark of the Web is `Blocked` under `RemoteSigned`.
- It uses `Get-AuthenticodeSignature` and `Get-Item -Stream`, reads nothing from the files' content, and **changes nothing**: no signing, no unblocking.
- It returns a non-zero exit code if any file is `Blocked` under `AllSigned` when run with `-FailOnBlocked`.
- A short note explains why this audit is not the same as testing what PowerShell does, and what it cannot see (for example application control and AMSI).

Hints (open only after a real attempt): [`../exercises/L19_hints.md`](../exercises/L19_hints.md) · Reference solution (open last): [`../exercises/L19_solution.md`](../exercises/L19_solution.md)

## 13. Lesson summary

- **Execution policy** stops accidents and is **not a security boundary**; five scopes, first defined wins, Group Policy cannot be overridden by the user.
- **Mark of the Web** is the `Zone.Identifier` stream; `Unblock-File` removes it and is a statement of trust, so read first.
- A **signature** proves who approved exactly this text. `HashMismatch` means edited after signing; a chain error means the root is not trusted; `NotSigned` means no valid block (including text appended after it).
- Sign with `Set-AuthenticodeSignature`, check with `Get-AuthenticodeSignature`, **timestamp** production signatures.
- **Script block logging** (4104), **module logging** (4103) and **transcription** record what ran; protect them like credentials.
- **Constrained Language Mode** and **application control** (App Control for Business, AppLocker) restrict untrusted scripts and are a real boundary; **AMSI** scans decoded content; remove the **PowerShell 2.0** engine to prevent downgrade attacks.
- Fix the cause of a refusal; never fix it by weakening a control.

## 14. Further learning

Optional. This lesson is complete without these.

- [PowerShell documentation](https://learn.microsoft.com/en-us/powershell/) (Microsoft): the `about_Execution_Policies`, `about_Signing`, `about_Logging_Windows` and `about_Language_Modes` articles cover this lesson in full.
- [PowerShell 101 (free online book)](https://learn.microsoft.com/en-us/powershell/scripting/learn/ps101/00-introduction) (Microsoft, Mike F. Robbins): the foundations this security material builds on.
- [Windows Server documentation](https://learn.microsoft.com/en-us/windows-server/) (Microsoft): Group Policy, certificate services and application control background.
