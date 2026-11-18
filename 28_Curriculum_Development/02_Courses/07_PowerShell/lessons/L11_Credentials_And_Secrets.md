---
id: C07-L11
course: C07
module: C07-M3
title: Credentials and secrets
level: intermediate
type: hands-on
estimated_minutes: 120
prerequisites: [C07-L10]
environment: local
cost: "Free. No accounts and no paid services."
tools: ["Windows PowerShell 5.1 (in-box; examples recorded on build 5.1.26100.9711, Windows 11)", "PowerShell 7 current LTS for the cross-platform statements (not installed on the authoring machine, so those are not executed)", "Microsoft.PowerShell.SecretManagement 1.1.x and Microsoft.PowerShell.SecretStore 1.0.x (current stable releases when written; their command output is not recorded here)"]
diagrams: []
labs: [C07-LAB11]
deprecations: []
status: draft
last_reviewed: 2026-11-16
validated_on: null
---

# Credentials and secrets

## 1. Lesson introduction

In C07-L10 you wrote a script that pulls orders from the Brewbase `orders-api` and prints a report. To make it work you did the obvious thing: you pasted the API token into the script, on line 3. It ran. You committed it. A colleague copied the script to a file share so the night shift could use it. Three weeks later a new contractor joins, clones the repository, and can now call the production API as the report job. Nobody did anything malicious; the token simply travelled with the code, and code travels.

A **secret** is any value whose possession grants access: a password, an API token, a private key, a connection string. A **credential** is a secret plus the identity it belongs to (a user name and a password, for example). Automation needs secrets, because machines cannot type passwords, and that is exactly the problem: every place a secret is stored is a place it can leak from. The skill is not "never use secrets" but choosing, for each situation, **where the secret lives, who can read it, and how the script obtains it at run time without it ever appearing in source code, logs or history**.

This lesson teaches the PowerShell tools for that job. You will meet the `PSCredential` object and the `SecureString` type, learn honestly what `SecureString` does and does not protect (it is much weaker than its name suggests, and on Linux and macOS it protects almost nothing), use `Export-Clixml` for per-user encrypted files on Windows, and then use the supported modern approach: the **SecretManagement** module as a common interface and the **SecretStore** module as a local encrypted vault. You will decide which source suits an interactive session, a scheduled task or a CI pipeline, and you will remove a hard-coded secret from a script and from its tracking tool.

**The problem this lesson solves:** scripts need secrets to run unattended, but a secret written into the script, a log or a repository is effectively public; you need a repeatable way to supply secrets at run time that works on your laptop, on a server and in a pipeline.

## 2. Prerequisites

- C07-L10: the report script that calls `orders-api` with a bearer token, and the REST basics (`Invoke-RestMethod`, headers). The lab ships a fixture file so no API is needed.
- Advanced functions, error handling and `-WhatIf` from C07-L06 to C07-L09 (you will write a small `Get-BrewToken` function).
- Git basics: you should know what a commit and `git log` are. Git is only used for one demonstration.

**Self-check:**
1. What does `$env:BREWOPS_TOKEN` return when the variable has not been set, and what does `if ($env:BREWOPS_TOKEN)` do with that?
2. What is the difference between `Write-Output` and `Write-Host` when a script's output is captured to a log file?
3. If a function throws a terminating error, what does the caller see unless it uses `try`/`catch`?

## 3. Learning objectives

After this lesson you will be able to:

1. **Use** `PSCredential` objects and **explain** the limits of `SecureString` on Windows and across platforms.
2. **Store and retrieve** secrets with the SecretManagement and SecretStore modules.
3. **Choose** a secret source for interactive, scheduled and CI scenarios (vault, managed identity, pipeline secret).
4. **Detect and remove** hard-coded secrets from scripts and understand what to do about secrets already committed.

## 4. Conceptual explanation

### 4.1 Where secrets leak

Before the tools, list the ways a secret escapes, because each tool in this lesson closes some of them and leaves others:

| Leak path | Example |
|---|---|
| Source code | `$token = 'abc...'` in a script, then committed, copied, pasted in chat |
| Command history | typing `Set-Secret -Secret 'abc...'` records it in the PSReadLine history file |
| Logs and transcripts | `Write-Verbose "Using $headers"`, or `Start-Transcript` capturing a typed password |
| Process listings | passing a secret as a command-line argument so Task Manager or `ps` shows it |
| Files on disk | a `config.json` with `"password"` next to the script, readable by everyone |
| Memory and dumps | the secret sits in a process while it runs (limit its lifetime; it cannot be removed) |
| Backups and images | a VM image or backup that contains a file from the rows above |

A good design keeps the secret out of the first five rows by **fetching it at run time from a controlled place** and never echoing it.

### 4.2 `PSCredential` and `SecureString`

`Get-Credential` asks the person at the keyboard for a user name and password and returns a **`PSCredential`** object. Many cmdlets accept one through a `-Credential` parameter (remote sessions, `Invoke-WebRequest`, `Start-Process` and others). The object has two properties: `UserName` (a plain string) and `Password` (a `System.Security.SecureString`).

```powershell
$ss   = ConvertTo-SecureString 'brew-FAKE-token-123' -AsPlainText -Force
$cred = [pscredential]::new('svc-brewops', $ss)
$ss.GetType().FullName
$cred.UserName
$cred | Format-List
```

```text
System.Security.SecureString
svc-brewops

UserName : svc-brewops
Password : System.Security.SecureString
```

Recorded on Windows PowerShell 5.1. The value is never printed: `Format-List` shows only the type name. That is the whole of the promise `SecureString` makes at the PowerShell level, and it is a **display protection**, not a defence against someone who can run code as you:

```powershell
$cred.GetNetworkCredential().Password
```

```text
brew-FAKE-token-123
```

Anyone holding the `PSCredential` in a session can read the password in one line. Keep this in mind whenever someone says "it is safe, it is a SecureString".

Notes you will meet:

- `-AsPlainText -Force` on `ConvertTo-SecureString` exists because typing a literal secret into a script is *normally a mistake*; the `-Force` makes you acknowledge that. It is fine in a lab with a fake value and in code that has just received the secret from somewhere safe.
- In memory, a `SecureString` is encrypted on Windows with the Data Protection API; in PowerShell 7 on Linux and macOS it is only obfuscated. Microsoft's guidance is not to use `SecureString` for new designs except where a parameter demands it. Treat it as a typed "do not print me" marker.
- `Get-Credential` opens a graphical or console prompt. It is for people. In a scheduled task or pipeline there is nobody to answer, and the call hangs or fails (while authoring this lesson a bare `Get-Credential` waited for a window nobody could see until it was killed).

### 4.3 What "encrypted" means on Windows: DPAPI

`ConvertFrom-SecureString` without a key turns a `SecureString` into an encrypted text string. On Windows the key comes from the **Data Protection API (DPAPI)**: it is derived from the logon credentials of the **current user on the current machine**. Recorded output (the string is 524 characters here; the length varies with the secret):

```powershell
$enc = ConvertFrom-SecureString $ss
$enc.Length
$enc.Substring(0, 40)
```

```text
524
01000000d08c9ddf0115d1118c7a00c04fc297eb
```

The prefix `01000000d08c9ddf0115d1118c7a00c04fc297eb` is the DPAPI signature: it says "this blob belongs to Windows DPAPI". Consequences:

- Another user, or the same user on another computer, **cannot** decrypt it. That is useful for your own scripts on one machine and a trap when you copy the file to a server and it fails with an error such as "Key not valid for use in specified state".
- Anyone who can run code as *you* on *that machine* can decrypt it. Malware running in your session is you.
- **On Linux and macOS there is no DPAPI.** Without `-Key`, `ConvertFrom-SecureString` is not usable there; with `-Key` it uses AES, but then *you* must protect the key, which moves the problem rather than solving it.

`Export-Clixml` applies the same DPAPI protection to a whole `PSCredential`, which is why you see it in older tutorials:

```powershell
$cred | Export-Clixml .\cred.xml
Get-Content .\cred.xml
```

```text
<Objs Version="1.1.0.1" xmlns="http://schemas.microsoft.com/powershell/2004/04">
  <Obj RefId="0">
    <TN RefId="0">
      <T>System.Management.Automation.PSCredential</T>
      <T>System.Object</T>
    </TN>
    <ToString>System.Management.Automation.PSCredential</ToString>
    <Props>
      <S N="UserName">svc-brewops</S>
      <SS N="Password">01000000d08c9ddf0115d1118c7a00c04fc297eb01000000be606d96...</SS>
    </Props>
  </Obj>
</Objs>
```

(The password string is shortened here; the file holds the full 500-plus characters.) `Import-Clixml .\cred.xml` returns a working `PSCredential` for the same user on the same machine. Notice that the *user name is stored in clear text*; only the password is protected.

Using `-Key` with an AES key (a 16, 24 or 32 byte array) makes the encrypted text portable between machines and works on every platform:

```powershell
$key = 1..16 | ForEach-Object { [byte]$_ }       # a fake key for the lesson; never do this
$aes = ConvertFrom-SecureString $ss -Key $key
$aes.Substring(0, 30)
([pscredential]::new('x', (ConvertTo-SecureString $aes -Key $key))).GetNetworkCredential().Password
```

```text
76492d1116743f0423413b16050a53
brew-FAKE-token-123
```

The string begins `76492d11...`, the marker of an AES-encrypted `SecureString`. Everything now depends on where the key is stored; a key next to the file is the same as no encryption. That is the reason for the next section: a *vault* exists to hold the key material and the access control so your script does not.

### 4.4 SecretManagement and SecretStore

Two modules, published by Microsoft on the PowerShell Gallery, work together:

- **Microsoft.PowerShell.SecretManagement** is an *interface*. It defines the commands you use (`Set-Secret`, `Get-Secret`, `Get-SecretInfo`, `Remove-Secret`, `Register-SecretVault`, ...) and loads *vault extensions* that do the real storage. Your script says `Get-Secret -Name BrewOpsToken` and does not care where the secret comes from.
- A **vault extension** is a module that talks to one storage system. **Microsoft.PowerShell.SecretStore** is the extension for a local, encrypted store that works on Windows, Linux and macOS. Other extensions (Azure Key Vault, KeePass, HashiCorp Vault and others) are registered the same way. The Azure Key Vault extension is a concept here; it needs an Azure subscription and belongs to the Az lessons.

The design benefit is *substitution*: a script written against `Get-Secret` runs unchanged on your laptop (SecretStore) and in the cloud (a Key Vault extension) because only the registered vault changes.

Typical first-time setup (commands shown; outputs were **not recorded**, because these modules were not installed on the authoring machine):

```powershell
Install-Module Microsoft.PowerShell.SecretManagement, Microsoft.PowerShell.SecretStore -Scope CurrentUser
# L12 shows the same installs with Install-PSResource
Register-SecretVault -Name BrewVault -ModuleName Microsoft.PowerShell.SecretStore -DefaultVault
Set-Secret -Name BrewOpsToken -Secret 'brew-FAKE-0000-1111-2222-3333'
Get-SecretInfo
Get-Secret -Name BrewOpsToken                  # returns a SecureString
Get-Secret -Name BrewOpsToken -AsPlainText     # returns the text; use with care
```

What each piece does:

- `Register-SecretVault` records "a vault called BrewVault, backed by the SecretStore module" in your user profile. `-DefaultVault` means `Get-Secret` without `-Vault` searches this one.
- `Set-Secret` accepts strings, `SecureString`, `PSCredential`, byte arrays and hashtables. The first time, SecretStore asks you to create a **vault password**.
- `Get-Secret` returns a `SecureString` for a string secret and a `PSCredential` for a credential. `-AsPlainText` returns text. The default is safe by design: ask for plain text only at the moment a cmdlet needs it (for example, building a header) and keep it in the smallest scope.

**Authentication of the store itself** is the subtle part. SecretStore encrypts its data with a key tied to your vault password and to the current user account. By default it **prompts for the password** (`Authentication = Password`) with a timeout, which is right for interactive use and impossible for a scheduled task. For unattended use you configure it with `Set-SecretStoreConfiguration -Authentication None -Interaction None`, which lets any process running as that user read the store. That is a real trade-off: the secret is then protected by *file permissions and the operating-system account*, not by a second password. Two rules follow: run unattended jobs as a dedicated low-privilege account, and keep what that account can read as narrow as possible (a read-only API token, not an administrator password).

Vault choice in a sentence: use SecretStore for individuals and small servers; use a cloud or enterprise vault extension where access must be audited, rotated and revoked centrally.

## 5. Architecture and working principles

### 5.1 Choosing a secret source

The question is always "who is asking, and is a human present?" Four situations cover most work:

| Situation | Best source | Why | Watch out for |
|---|---|---|---|
| You at a keyboard | `Get-Credential`, or SecretStore with a vault password | A human can type the password; nothing is stored in clear | History files; pasting secrets into the console |
| Scheduled task on one server | SecretStore configured for that task's own account, or `Export-Clixml` on Windows run as that account | Unattended; protected by the OS account | Secret only usable by that account on that machine; a copy to another host fails |
| CI/CD pipeline | A **pipeline secret** injected as an environment variable, or a short-lived token obtained by OIDC federation | No long-lived secret stored in the repository at all | Masking only hides exact values in logs; never `Write-Host` it |
| Azure-hosted code | **Managed identity** (the platform gives the code an identity; no secret exists) | Nothing to leak or rotate | Needs an Azure resource; see the Az lessons |

Pipeline secrets and OIDC are taught in C11-L19; scanning tools in C21-L04. This lesson is only the PowerShell side: your script must **accept the secret from the environment** so the pipeline can supply it.

The same decision as a function. It checks the sources in order of how automated they are, and fails clearly when none works:

```powershell
function Get-BrewToken {
    [CmdletBinding()]
    param([string]$Name = 'BrewOpsToken')
    if ($env:BREWOPS_TOKEN) { return $env:BREWOPS_TOKEN }          # pipeline or scheduled task
    if (Get-Command Get-Secret -ErrorAction SilentlyContinue) {     # interactive vault
        $s = Get-Secret -Name $Name -AsPlainText -ErrorAction SilentlyContinue
        if ($s) { return $s }
    }
    throw 'No token: set BREWOPS_TOKEN or store BrewOpsToken in a SecretManagement vault.'
}
```

The caller never knows which source answered. Notice what is missing: there is no `Read-Host` fallback, because a prompt in an unattended run is a hang.

### 5.2 Principles behind the tools

1. **Least privilege.** A token that can only read orders is a smaller loss than one that can cancel them. Ask what the *least* powerful credential is that does the job.
2. **Separation.** Code goes to the repository; secrets go to a store. The only thing in the code is the *name* of the secret (`BrewOpsToken`).
3. **Short lifetime and rotation.** A secret you can replace in five minutes is less dangerous than one nobody dares to change. Design for rotation: the script reads the current value on every run.
4. **Assume it will leak, and limit the damage.** Scope, expiry and audit logs matter as much as encryption.
5. **Never log it.** Even `-Verbose` output can include headers. Redact before logging.

### 5.3 What the secret store protects, and what it does not

SecretStore protects the secret **at rest** (on disk) and, with a password, against another person at your keyboard. It does **not** protect against: code running as the same user (it can call `Get-Secret` too); a user who can read process memory; or you echoing the value afterwards. A vault is a way to stop *copying* secrets around, not a force field.

## 6. Real-world engineering examples

**Scenario A: the nightly report.** The Brewbase operations team runs `Get-BrewReport.ps1` every night on a utility server. The first version has the token in the script. A review finds the token in three file shares and two repository forks. The fix has four parts: (1) revoke and reissue the token because it has leaked; (2) store the new token in a SecretStore vault owned by the service account that runs the task; (3) change the script to call `Get-BrewToken`; (4) add a scanner step to the repository so the pattern cannot return. Step 1 comes first: removing a secret from the file does not make it secret again.

**Scenario B: the pipeline.** The same script runs in a CI job on a Linux runner. The pipeline defines `BREWOPS_TOKEN` as a masked secret variable, and the script finds it through `$env:BREWOPS_TOKEN`. No vault is installed on the runner; the function falls through to the environment first. The log shows `***` where the value would appear, but the engineer also made sure the script never prints headers, because masking only matches the exact text.

**Scenario C: a junior's "secure" file.** A colleague proudly shows `password.txt` produced by `ConvertFrom-SecureString`. It works on their laptop. On the server it fails with "Key not valid for use in specified state", the DPAPI user/machine binding from section 4.3. Their second attempt uses a fixed `-Key` and stores the key beside the file. The review explains why that is no better than plain text and moves them to SecretStore and a per-job account.

**Scenario D: the leaked token in history.** A token was committed two months ago and removed in the next commit. The engineer is told "it is gone". It is not: `git log -S` finds it in the history (shown in 7.4). The correct response is rotation first, history cleanup second, and only then the question of whether the repository was ever public.

## 7. Technical demonstration

All runs use fake values. Windows PowerShell 5.1 on Windows 11; the lab folder is `$env:TEMP\c07-lab11`.

### 7.1 The starting script

`setup.ps1` writes `Get-BrewReport.ps1` with the secret in line 3:

```powershell
$token = 'brew-FAKE-0000-1111-2222-3333'   # fake lab value, never a real token
$headers = @{ Authorization = "Bearer $token" }
```

Anybody who can open the file has the token. A tiny scanner finds it. This is a teaching version of what the real tools in C21 do: it knows the token's *shape* (`brew-` followed by groups) and the suspicious *assignment* pattern (a name like password, token, secret or apikey assigned a quoted literal of eight or more characters):

```powershell
$patterns = 'brew-[A-Za-z0-9]+(-[A-Za-z0-9]+){2,}',
            '(?i)(password|token|secret|apikey)\s*=\s*[''"][^''"]{8,}[''"]'
foreach ($p in $patterns) { [regex]::Matches((Get-Content .\Get-BrewReport.ps1 -Raw), $p) | ForEach-Object Value }
```

```text
brew-FAKE-0000-1111-2222-3333
token = 'brew-FAKE-0000-1111-2222-3333'
```

Both patterns hit the same line. Regex scanners have false positives (test data) and false negatives (an unusual secret shape); entropy checks and provider-specific rules in real tools reduce both.

### 7.2 The fixed script

The fix keeps no literal. It adds `Get-BrewToken` from section 5.1 and calls it:

```powershell
$token = Get-BrewToken
$headers = @{ Authorization = "Bearer $token" }   # never write $headers or $token to a log
```

Run with no token source available:

```text
No token: set BREWOPS_TOKEN or store BrewOpsToken in a SecretManagement vault.
```

Run with the variable set, as a scheduled task or pipeline would do:

```powershell
$env:BREWOPS_TOKEN = 'brew-FAKE-demo-0000-1111'
.\Get-BrewReport.ps1
```

```text
CANCELLED  1
PAID       2
PENDING    1
```

The scanner finds nothing in the fixed file (the count of matches is 0). The report works unattended and the token appears nowhere in the file or the output.

### 7.3 Registering a vault (not recorded)

On a machine with internet access and the two modules installed, the interactive path is:

```powershell
Register-SecretVault -Name BrewVault -ModuleName Microsoft.PowerShell.SecretStore -DefaultVault
$tok = Read-Host -Prompt Token -AsSecureString
Set-Secret -Name BrewOpsToken -Secret $tok
Remove-Item Env:\BREWOPS_TOKEN
.\Get-BrewReport.ps1        # now served by the vault; SecretStore may ask for the vault password
```

`Read-Host -AsSecureString` keeps the typed value out of the command history, unlike putting it on the command line. Later, to make the store usable by an unattended job running as the same account:

```powershell
Set-SecretStoreConfiguration -Authentication None -Interaction None -Confirm:$false
```

Understand that command before running it: the store is then readable by anything running as that account.

### 7.4 Finding a secret in git history

```bash
git log -S"brew-FAKE-0000" --oneline -- Get-BrewReport.ps1
```

`-S` (the "pickaxe") lists commits that added or removed that exact string. A hit means the token lives in history even if the current file is clean. Fixing history (`git filter-repo` or the host's secret-removal tooling) rewrites commits for everyone and is a team decision; the priority is always to **rotate the secret**, because forks, clones and caches may already hold it. (This command was not run as part of the lab, which is not a git repository.)

## 8. Hands-on lab

**C07-LAB11: Remove the token from the report script.** Tier `local`, free, about 60 minutes.

You start from `Get-BrewReport.ps1` with a hard-coded fake token and a fixture file of four orders. You will:

1. Run `setup.ps1` and the scanner to see the secret.
2. Add `Get-BrewToken` and remove the literal.
3. Run the report with `$env:BREWOPS_TOKEN` (the unattended path).
4. If you can install the modules, register a vault and prove the interactive path.
5. Run `check.ps1`.

`check.ps1` fails on the starting state (the scanner finds the token) and passes after the fix. It tests the scanner, the environment path, that the output does not leak the token, and that a missing source gives a clear error.

**Automation level: partial.** The scripts are PowerShell (they ran on Windows PowerShell 5.1), so the Bash-based validation runner cannot execute them. The vault path needs modules from the Gallery and, for unattended use, is a person's decision; it is manual. Full steps are in the lab README: [LAB11](../labs/LAB11_Remove_The_Token_From_The_Report_Script/README.md).

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `Key not valid for use in specified state` when importing a credential file | DPAPI file made by another user or on another machine | Re-create it as the account and on the machine that will read it, or move to SecretStore |
| `Get-Secret` prompts for a password in a scheduled task and the job hangs | SecretStore default is `Authentication = Password` | Configure the store for the task account (`Set-SecretStoreConfiguration -Authentication None -Interaction None`), accepting the trade-off in 4.4 |
| `Get-Secret : The term is not recognized` | The module is not installed or not imported in this session or edition | `Get-Module -ListAvailable Microsoft.PowerShell.SecretManagement`; install for the right PowerShell edition (5.1 and 7 have separate module folders) |
| `No vault was found` or `A default vault was not found` | No vault registered, or none marked default | `Get-SecretVault`; register one with `-DefaultVault` or pass `-Vault` |
| Secret works interactively but not in the pipeline | The vault is per-user and the runner has none | Supply the secret as an environment variable from the pipeline's secret store and read it first |
| Token appears in the job log | Script printed headers, or masking does not match a transformed value (Base64, URL-encoded) | Stop logging the value; masking is a last line of defence |
| Decrypting a DPAPI string fails on Linux | DPAPI does not exist there | Use a vault; or `-Key` with a protected key |
| Scanner misses a secret | Regex tuned to one shape | Use a maintained scanner and add entropy checks (C21) |
| "I deleted the token in the next commit" | History still contains it | Rotate first; then clean history if needed |

**Debugging approach.** (1) Is the code running as the account you think? `whoami`. (2) Which secret source answered? Temporarily print the *source name*, never the value. (3) Is the module loaded in this edition? `Get-Module Microsoft.PowerShell.Secret* -ListAvailable | Select-Object Name, Version, Path`. (4) Is a prompt being triggered? Run once with `-Verbose` in an interactive session as the same account.

## 10. Best practices

- **Keep the secret's name in code, the value elsewhere.** `Get-Secret -Name BrewOpsToken` is safe to commit.
- **Prefer identities to secrets.** A managed identity or OIDC token has nothing to steal. Use a stored secret only when no identity option exists.
- **One secret per purpose, minimum rights, an owner and an expiry.** Record who owns each secret and when it rotates.
- **Fetch late and drop early.** Ask for plain text immediately before use, keep it in a local variable, never in a script-scope or global variable, never in an object that is exported or logged.
- **Fail closed.** If no source answers, throw. Do not fall back to a default password.
- **Do not put secrets on command lines or in URLs.** Use headers and `-Credential`.
- **Use `Read-Host -AsSecureString` or a vault prompt for first entry**, not literal text in the console.
- **Scan before commit.** Add a pre-commit or CI scan; treat a hit as an incident and rotate.
- **Review transcripts and logs.** `Start-Transcript` records everything typed, including secrets; keep transcripts protected.
- **State your threat model.** "Stops casual copying" is a legitimate goal that `SecureString` and Clixml meet; "stops an attacker running as the user" is not met by any local store.

## 11. Knowledge check

Answers are in `exercises/L11_answers.md`. Try each question before looking.

1. **Multiple choice.** What does `ConvertTo-SecureString 'abc' -AsPlainText -Force` show when the result is displayed in a `PSCredential` with `Format-List`?
   a) The text `abc`  b) An encrypted string  c) The type name `System.Security.SecureString`  d) Nothing, because it throws
2. **Multiple choice.** A colleague exports a credential with `Export-Clixml` on their Windows laptop and e-mails the file to a server administrator, who runs `Import-Clixml` on the server. What happens?
   a) It works on any Windows machine  b) The password cannot be decrypted, because DPAPI ties the file to the user and machine  c) It works because the user name is the same  d) It works only on Linux
3. **Conceptual.** Explain in two or three sentences why `SecureString` is called a display protection rather than strong encryption, and give the one-line expression that reveals the password from a `PSCredential`.
4. **Scenario.** The night-shift job runs as a scheduled task. It uses `Get-Secret` with a default SecretStore. It worked when you tested it from your console, but the task hangs. Give the most likely cause and two ways to fix it, with the trade-off of each.
5. **Scenario.** A pipeline defines a masked secret `BREWOPS_TOKEN`. A teammate adds a line that prints the request headers as JSON for debugging. Describe what the log will contain and why masking may not save you.
6. **Choose.** For each, name the best secret source: (a) you debugging at your desk; (b) a CI job on a hosted runner; (c) a script running on an Azure VM that needs a Key Vault secret; (d) a Windows scheduled task on a utility server.
7. **Practical.** Write a `Get-BrewToken` function that reads `$env:BREWOPS_TOKEN`, then falls back to a vault secret named `BrewOpsToken` if `Get-Secret` exists, and otherwise throws. Never prompt.
8. **Practical.** A token was committed and removed two commits later. Give the ordered list of actions, and the git command that proves the token is still in history.

## 12. Practical assignment

**Remove the secrets from the nightly job.** You are given (by `setup.ps1`) a report script with a hard-coded fake token. Without changing the report output:

1. Produce a version with no secret literal that obtains the token from `$env:BREWOPS_TOKEN` or, if available, a SecretManagement vault, and throws a clear message otherwise.
2. Write a scanner function `Test-BrewSecretLeak -Path <file>` that returns the matches (objects with `Line` and `Match`): at least one for the starting script, none for your fixed script.
3. Write `NOTES.md` (at least 120 words): which source suits the nightly scheduled task and which suits CI, why, the trade-off of `Authentication None`, and what must happen to the old token.

**Acceptance criteria (the first three are tested by `check.ps1`, the rest by a person reading your files):**
- The fixed script contains no match for the scanner patterns.
- With `BREWOPS_TOKEN` set, it prints `PAID 2`, `PENDING 1` and `CANCELLED 1` and does not print the token.
- With no source, it terminates with a message containing `No token`.
- `Test-BrewSecretLeak` returns at least one hit on the starting script and none on the fixed one.

Hints are in `exercises/L11_hints.md`; the reference solution and marking notes are in `exercises/L11_solution.md`.

## 13. Lesson summary

- A secret needs a *source at run time*, not a place in the code. Know the seven leak paths.
- `PSCredential` holds a user name and a `SecureString`; `SecureString` is a display protection that any code in your session can reverse.
- On Windows, DPAPI ties encrypted strings and `Export-Clixml` files to the **user and machine**; on Linux and macOS there is no DPAPI, so use a vault.
- SecretManagement is the interface (`Set-Secret`, `Get-Secret`); SecretStore is a local encrypted vault; other extensions plug in without changing the script.
- Choose the source by scenario: vault for people, per-account store for scheduled tasks, pipeline secret or OIDC for CI, managed identity in Azure.
- Scan for secrets, and if one leaks, **rotate first**, then clean history.

**Next:** C07-L12 packages your functions (including `Get-BrewToken`) into a versioned module and teaches how to install, update and pin modules with PSResourceGet.

## 14. Further learning

- PowerShell documentation (Microsoft): the SecretManagement and SecretStore overview pages and the `about_` help for `Get-Credential`. https://learn.microsoft.com/en-us/powershell/
- PowerShell 101 (free online book, Microsoft learn site): useful for the surrounding PowerShell basics. https://learn.microsoft.com/en-us/powershell/scripting/learn/ps101/00-introduction
- Windows Server documentation (Microsoft): background on DPAPI and service accounts. https://learn.microsoft.com/en-us/windows-server/

These are optional. Pipeline secrets and OIDC continue in C11-L19 and secret scanning tools in C21-L04.
