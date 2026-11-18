---
id: C07-L20
course: C07
module: C07-M7
title: Building a production-grade automation toolkit
level: intermediate
type: hands-on
estimated_minutes: 240
prerequisites: [C07-L13, C07-L16, C07-L19]
environment: local
cost: "Free. Everything runs on your machine; the CI workflow is provided as an example and needs a GitHub repository only if you choose to try it."
tools: ["Windows PowerShell 5.1 (the lab was run on 5.1.26100.9711 with Pester 3.4.0) or PowerShell 7 current LTS with Pester 5", "Pester 5 (current) for the tests as written; PSScriptAnalyzer", "A GitHub account only for the optional CI run (CI is owned by C11)"]
diagrams: [C07-D10]
labs: [C07-LAB20]
deprecations: []
status: draft
last_reviewed: 2026-11-16
validated_on: null
---

# Building a production-grade automation toolkit

## 1. Lesson introduction

Over this course you wrote many useful things: a health check, a log rotator, a report generator, a user onboarding script. Each works. Now picture the Brewbase operations team in six months. Five scripts live in three folders and two chat threads. Nobody knows which copy is on the build server. The report script logs in one format and the cleanup script in another. A cleanup run deleted the wrong folder because nobody had passed `-WhatIf` first. A new colleague cannot tell which scripts are safe to run twice. When the nightly job fails at 3 a.m., the on-call engineer cannot connect the log lines of that run, because they share nothing.

None of those problems is a coding problem. They are **engineering** problems: structure, safety, observability, testing and release. A **toolkit** is what you get when you apply them to a collection of scripts: one versioned module, thin entry scripts, a configuration file, consistent logs, tests that run automatically on every platform you support, and a release process that produces something a server can install by version.

In this capstone lesson you take `BrewOps` from a 0.9.0 prototype (two commands, three tests) to a 1.0 release: five commands, a configuration file, structured logging with a correlation ID, retries on external calls, `-WhatIf` on everything that changes state, a Pester suite with a coverage gate, a CI workflow that runs on Windows and Ubuntu, a checksummed package published to a local repository, and a review of someone else's toolkit against a checklist.

**The problem this lesson solves:** a pile of working scripts is not a product; structure, safety, observability, tests and a release process are what let a team trust and maintain automation they did not write.

## 2. Prerequisites

- Pester and static analysis from [C07-L13](L13_Testing_With_Pester_And_Static_Analysis.md): `Describe`, `It`, `Should`, `Mock`, `TestDrive`, and what PSScriptAnalyzer reports.
- Scheduling and unattended running from [C07-L16](L16_Scheduling_And_Running_Unattended.md): exit codes, logging to files, locks, and why unattended scripts must never prompt.
- Execution policy and signing from [C07-L19](L19_Execution_Policy_Signing_And_PowerShell_Security.md): what a signature proves and how `AllSigned` consumes it.
- Modules from C07-L12: Public/Private layout, the manifest, `$PSModulePath`.
- Advanced functions with `SupportsShouldProcess` (C07-L07) and error handling (C07-L08).
- Continuous integration is **owned by C11**; here you only read and use a minimal workflow file.

**Self-check:**
1. Which two things does `SupportsShouldProcess` give a function, and what must the function do with `$PSCmdlet.ShouldProcess`?
2. What does it mean for an operation to be idempotent, and why does it matter for retries?
3. What does a semantic version number `2.4.1` tell you about a change from `2.4.0`?

## 3. Learning objectives

After this lesson you will be able to:

1. **Structure** an automation project with a module, entry scripts, configuration files and documentation.
2. **Combine** logging, error handling, retries, `-WhatIf`, secrets handling and tests into one coherent toolkit.
3. **Run** the test suite on Windows and Linux in a CI workflow and **publish** a versioned artefact.
4. **Review** another learner's automation against a quality checklist and justify each finding.

## 4. Conceptual explanation

### 4.1 Repository layout: where things live and why

A good layout answers "where do I put this?" before anyone asks. The BrewOps repository looks like this:

```text
BrewOps/
  src/BrewOps/              the module (this is what gets released)
    BrewOps.psd1            manifest: version, exports, requirements
    BrewOps.psm1            loads Private then Public, exports Public
    Public/                 one file per exported command
    Private/                helpers (logging, retry, disk access)
    Config/brewops.psd1     defaults; no secrets
  bin/                      entry scripts: thin, for schedulers
  tests/                    Pester tests
  build.ps1                 builds a versioned, checksummed package
  .github/workflows/ci.yml  the CI workflow
  README.md  CHANGELOG.md   how to use it; what changed
  PSScriptAnalyzerSettings.psd1
```

Three rules sit behind it. **Only `src/BrewOps` ships.** Tests, the build script and CI files are for developers; a server should not receive them. **Logic lives in the module, not in the entry scripts.** An entry script such as `Invoke-BrewOpsNightly.ps1` parses parameters, calls module commands, and turns the result into an exit code. It contains no business logic, so everything interesting is testable by Pester without launching a script. **One command per file**, named exactly like the function, so a reviewer finds `Get-BrewHealth` in `Public/Get-BrewHealth.ps1` and `git blame` shows history per command.

### 4.2 README, CHANGELOG and semantic versioning

The **README** answers what an operator needs on day one: what each command does, which ones are safe to repeat, how to run and test it. A table with columns *Safe to repeat* and *-WhatIf* is more useful than a paragraph of prose.

The **CHANGELOG** answers "what is different in this version?". Keep one heading per released version (`## [1.0.0] - date`) with *Added*, *Changed*, *Fixed*, *Removed* lists. The lab's build script refuses to build a version that has no heading, which turns a habit into a rule.

**Semantic versioning** (SemVer) gives the three numbers meaning: `MAJOR.MINOR.PATCH`. Increase **MAJOR** when you break callers (rename a command, remove a parameter, change output properties); **MINOR** when you add commands or parameters in a backward-compatible way; **PATCH** for bug fixes that change no interface. Version `0.x` says "the interface may still change". Callers can then pin sensibly: *any 1.x at least 1.2* is safe, *any 2.x* is not. In PowerShell the version lives in the manifest (`ModuleVersion`) and the build script stamps it, so the number in the package, the changelog and the zip file name cannot disagree.

### 4.3 Configuration files versus parameters

Some values change between environments (a free-space threshold, how many days of logs to keep); some change between runs (which folder to clean today). Put the first kind in a **configuration file** and the second kind in **parameters**, and define a precedence that you document and test: **an explicit parameter beats the configuration file, which beats the built-in default.**

For PowerShell the best configuration format is usually a **`.psd1` data file** read with `Import-PowerShellDataFile`: it is PowerShell syntax (comments allowed), it can contain only data (no code runs when it is read), and it needs no extra module. JSON is the right choice when other tools must read the same file. Neither format is a place for secrets (C07-L11): a configuration file is committed, copied and backed up, so it holds only *names* of secrets, if anything, never values.

In BrewOps the pattern is one line per command: `if (-not $PSBoundParameters.ContainsKey('MinFreePercent')) { $MinFreePercent = (Get-BrewConfig).MinFreePercent }`. `PSBoundParameters` tells you whether the caller actually supplied the parameter, which a default value in the `param` block cannot.

### 4.4 Structured logging and correlation IDs

Free-text log lines (`Write-Host "Checking disk..."`) are readable by one person at one moment. A **structured** log line is a JSON object with the same fields every time: timestamp, level, message and data. Tools can then filter it (`level = ERROR`), count it, and join it with other systems.

A **correlation ID** is a short identifier generated once per run (the module generates it when it loads) and written on every line that run produces. When the nightly job fails, you search for the ID and see only that run's lines, even if two runs overlap or several machines write to one file. If one run calls another service, pass the same ID along (for example as an HTTP header) so the service's logs join up too. BrewOps writes one JSON line per event to the file named by `BREWOPS_LOG`, and to the verbose stream when no file is set. The log never contains secrets or whole objects: pass small facts (`freePercent`, `url`) as data.

### 4.5 Retries and idempotence for every external call

Networks fail briefly and often. A call that fails once may succeed a second later, so **retry transient failures with a growing delay** (exponential back-off: 200 ms, 400 ms, 800 ms) and a **maximum number of attempts**, then rethrow so the failure is not hidden. Two rules keep retries safe:

1. **Only retry idempotent operations.** Reading a health endpoint is idempotent. Creating a user is only safe to retry if creating it twice has the same effect as once, which is why `New-BrewUser` first looks for the user and reports `AlreadyExists`. Retrying "charge the customer" without an idempotency key charges twice.
2. **Retry the narrow call, not the whole script.** Wrap the single web request, not the loop that already wrote half a report.

The retry helper is private (`Invoke-BrewRetry`): callers of the module do not need it, and keeping it private lets you change it without a major version bump. Tests mock `Start-Sleep` so they run instantly.

### 4.6 Safety: `-WhatIf`, `-Confirm` and refusing dangerous input

Every command that changes state declares `SupportsShouldProcess` and asks `$PSCmdlet.ShouldProcess(target, action)` immediately before each change. Under `-WhatIf` the call returns false and PowerShell prints *What if: Performing the operation ... on target ...*; nothing changes. `ConfirmImpact` decides whether the command asks for confirmation by default: `High` prompts unless `-Confirm:$false` is given (use it for deletions that are hard to undo); `Medium` and `Low` do not.

Safety also means **refusing** inputs that are almost certainly mistakes: `Remove-BrewTempData` throws if the path is a drive root or does not exist, because "delete everything older than 14 days in `C:\`" is never what the caller wanted. Validation attributes (`ValidatePattern`, `ValidateSet`, `ValidateRange`) reject bad input before any code runs and appear in tab completion and help.

### 4.7 Tests as a gate, and what coverage means

A test suite that nobody runs protects nothing. In a toolkit the tests run **automatically** and **block** a release when they fail. **Code coverage** reports which commands (statements) the tests executed. A threshold such as 70 percent is a *floor* that catches "someone added a function and no test" and nothing more: 100 percent coverage can still miss every important assertion, and 70 percent that exercises the risky branches (failure paths, `-WhatIf`, boundary values) is worth more than 95 percent that only calls functions. Write tests for behaviour that matters: Warning and Critical thresholds, an endpoint that never answers, a second run that changes nothing, a `-WhatIf` run that deletes nothing, a refusal of a drive root.

**Mock the edges, not the middle.** Mock the things that touch the outside world (disk size, web requests, sleeping) so tests are fast and deterministic; keep your own logic real. Wrapping the outside call in a private function (`Get-BrewDiskInfo`) gives you a clean place to mock.

### 4.8 CI on Windows and Ubuntu

A **CI workflow** is a file in the repository that tells a service (here GitHub Actions) to run commands on a clean machine whenever the code changes. Running on **both a Windows and an Ubuntu runner** is the only honest way to know a "cross-platform" toolkit is cross-platform: path separators, case-sensitive file names and missing Windows-only cmdlets show up as red tests. BrewOps' workflow lints with PSScriptAnalyzer, runs Pester with a coverage target, and, when a version tag such as `v1.0.0` is pushed, builds the package and attaches it as an artefact. C11 teaches CI/CD properly; here the workflow is something you read, run and adapt.

### 4.9 Release: build, sign, publish

A **release** is a repeatable procedure that turns a commit into an installable, versioned thing:

1. **Gate:** tests green; the changelog describes this version.
2. **Build:** copy `src/BrewOps` to a clean versioned folder and stamp the version in the manifest. Never ship your working directory.
3. **Sign** (when policy requires it, see C07-L19): sign every `.ps1`, `.psm1`, `.psd1` in the build folder, with a timestamp, from a protected key.
4. **Package and checksum:** a zip plus a **SHA-256** file so a consumer can verify that the file is the one you built.
5. **Publish** to a **private repository** (a feed or a share). Versions are **immutable**: once `1.0.0` exists, a fix is `1.0.1`, never an overwrite, otherwise two servers can run different code under the same version number.
6. Servers **install a pinned version** and run it under their execution policy.

In the lab the "private repository" is a folder; a real one is an internal NuGet-compatible feed or file share used with `Publish-PSResource` and `Install-PSResource` (PSResourceGet) or `Publish-Module`. The steps are identical.

### 4.10 The review checklist

Reviewing someone else's automation is a skill: the point is to make the *next* failure less likely, not to prove cleverness. A good finding has four parts: **where** (file and line), **what** (the observation), **why it matters** (the failure it can cause) and **a suggested fix**. The lab's checklist has twelve headings: structure, safety, errors, secrets, external calls, logging, output, configuration, portability, tests, help and release. Review against them in order and write only findings you can justify.

## 5. Architecture and working principles

```mermaid
%% C07-D10 BrewOps toolkit structure and release flow
%% Used in: C07-L20. Alt text: An architecture diagram. A repository holds a BrewOps module with Public and Private functions and a manifest, entry scripts that call the module, configuration files, tests and a CHANGELOG. A CI workflow runs on a Windows runner and an Ubuntu runner, executing PSScriptAnalyzer and Pester. When both pass and a version tag is pushed, a release job builds the module folder, signs it, and publishes the versioned package and a checksum to a private repository where servers install a pinned version.
flowchart LR
    subgraph REPO["Repository"]
        direction TB
        SRC["src/BrewOps<br/>BrewOps.psd1 manifest<br/>Public/ and Private/ functions"]
        ENT["bin/ entry scripts<br/>thin: parameters in,<br/>exit code out"]
        CFG["config/<br/>brewops.psd1 defaults<br/>(no secrets)"]
        TST["tests/<br/>Pester + coverage gate"]
        DOC["README.md, CHANGELOG.md<br/>semantic version"]
        ENT --> SRC
        CFG --> SRC
        TST --> SRC
    end
    REPO --> PR["Pull request or push"]
    PR --> CI
    subgraph CI["CI workflow (owned by C11)"]
        direction TB
        W["windows-latest<br/>PSScriptAnalyzer + Pester"]
        U["ubuntu-latest<br/>PSScriptAnalyzer + Pester"]
    end
    CI -- "both green + tag v1.0.0" --> REL
    subgraph REL["Release job"]
        direction TB
        B["Build: copy src to a<br/>versioned folder, set manifest version"]
        SG["Sign scripts with<br/>the code-signing certificate"]
        PUB["Publish package + SHA256<br/>to private repository"]
        B --> SG --> PUB
    end
    REL --> RP[("Private repository<br/>BrewOps 1.0.0")]
    RP --> SRV["Servers: Install a pinned version<br/>AllSigned verifies the signature"]
```

*Figure C07-D10: BrewOps as a toolkit. Code, config and tests sit in one repository; CI proves it on two platforms; a release job turns a tag into a signed, checksummed, immutable package.*

How to read it:

1. The **repository** holds everything, but only `src/BrewOps` is released. Entry scripts, configuration and tests all point at the module.
2. A pull request or a push starts the **CI workflow**, which runs the same lint and test steps on a Windows runner and an Ubuntu runner.
3. Only when **both are green** and a version tag is pushed does the **release job** run.
4. The release job **builds** a clean versioned folder, **signs** its scripts and **publishes** the package with its checksum.
5. Servers **install a pinned version** from the private repository; under `AllSigned` they verify the signature before running anything.

*Alt text: a left-to-right architecture diagram from repository contents through a two-platform CI workflow and a release job to a private repository and the servers that install from it.*

**How a command is put together.** Look at what `New-BrewUser` does, in order, because it shows every principle at once:

1. **Validate** input before any code runs: `ValidatePattern` rejects a bad user name, `ValidateSet` limits the role.
2. **Read configuration** only if the caller did not pass a value (precedence).
3. **Look before you act:** read the directory file and return `AlreadyExists` if the user is there. This is idempotence.
4. **Ask permission:** `ShouldProcess` immediately before the change, so `-WhatIf` is honest.
5. **Change state** and **log** one structured line with the correlation ID.
6. **Return an object** (`UserName`, `Role`, `Status`), not text, so callers can pipe it, filter it or export it.

**Module loading.** `BrewOps.psm1` dot-sources every file in `Private` and `Public`, then exports only the file names in `Public`. A module-scope variable `$script:CorrelationId` is set once at import; every function in the module sees the same value, so a whole run shares one ID. `$script:ModuleRoot` lets `Get-BrewConfig` find the shipped config file regardless of where the module is installed.

**A Windows PowerShell 5.1 detail worth knowing.** While building the lab, two behaviours of 5.1 broke tests until they were understood. A JSON array read with `ConvertFrom-Json` comes back as *one* object that holds the array, so `@(... | ConvertFrom-Json).Count` was `1` for a two-user file; piping the result through `ForEach-Object { $_ }` enumerates it (PowerShell 7 enumerates by itself). And putting `@($list)`, where `$list` is a `System.Collections.Generic.List[object]`, inside an `[ordered]@{ }` literal raised *Argument types do not match*; calling `$list.ToArray()` fixed it. Both are the kind of platform difference that two-platform CI exists to catch.

## 6. Real-world engineering examples

Illustrative scenarios.

- **Fifty scripts, one module.** An operations team kept 50 `.ps1` files on a share. After a rename broke three of them silently, they moved the shared functions into one module with a manifest and a test suite. The rename became a MAJOR version bump with a changelog entry, and the callers that pinned `1.x` kept working.
- **The cleanup that deleted a share.** A script took `-Path` and deleted files older than 30 days. Someone passed the root of a file share. Adding a refusal for roots, `-WhatIf` in every runbook, and `ConfirmImpact = 'High'` for deletions turned the same mistake into an error message.
- **One ID across three machines.** A nightly report ran on three servers writing to one central log. Without a run identifier the lines interleaved and nobody could tell which failure belonged to which server. A correlation ID per run, plus the host name in each line, made the log searchable in one query.
- **The retry that doubled the bill.** A script retried a "create order" call three times when the first one timed out, although the server had processed it. Retries are for idempotent operations, or for calls that carry an idempotency key.
- **Green on Windows, red on Ubuntu.** A toolkit passed all tests on the developers' laptops. The Linux CI runner failed on a hard-coded backslash and a Windows-only cmdlet in two helper functions. The failure cost five minutes in CI instead of a night of broken jobs in production.
- **Immutable versions saved a rollback.** A bad `2.3.0` shipped. Because versions in the repository could not be overwritten, rolling back was `Install ... -RequiredVersion 2.2.4` on every server, with the exact previous bits and the same checksum.

## 7. Technical demonstration

### 7.1 Module structure and manifest

```powershell
# BrewOps.psm1 - module root; loads Private then Public, sets correlation ID once
$script:CorrelationId = [System.Guid]::NewGuid().ToString('N').Substring(0, 8)
$script:ModuleRoot = $PSScriptRoot

Get-ChildItem -Path "$PSScriptRoot\Private\*.ps1" | ForEach-Object { . $_.FullName }
Get-ChildItem -Path "$PSScriptRoot\Public\*.ps1"  | ForEach-Object { . $_.FullName }

Export-ModuleMember -Function (
    Get-ChildItem -Path "$PSScriptRoot\Public\*.ps1" |
    Select-Object -ExpandProperty BaseName
)
```
```text
# When imported: no output. The module sets $script:CorrelationId to an 8-char hex string.
```

### 7.2 A command with every principle

```powershell
# Public\New-BrewUser.ps1
function New-BrewUser {
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact='Medium')]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][ValidatePattern('^[a-z][a-z0-9-]{2,30}$')]
        [string] $UserName,

        [ValidateSet('barista','manager','admin')]
        [string] $Role = 'barista'
    )

    # Idempotence: check before creating
    $existing = Get-BrewDirectoryUser -UserName $UserName
    if ($existing) {
        Write-BrewLog -Level Info -Message 'User already exists; no change' -Data @{ userName = $UserName }
        return [pscustomobject]@{ UserName = $UserName; Role = $existing.Role; Status = 'AlreadyExists' }
    }

    if (-not $PSCmdlet.ShouldProcess($UserName, "Create user with role $Role")) { return }

    $entry = Add-BrewDirectoryUser -UserName $UserName -Role $Role
    Write-BrewLog -Level Info -Message 'User created' -Data @{ userName = $UserName; role = $Role }
    [pscustomobject]@{ UserName = $entry.UserName; Role = $entry.Role; Status = 'Created' }
}
```
```text
# -WhatIf run:
# What if: Performing the operation "Create user with role barista" on target "brewops-dev".

# Normal run:
# UserName    Role    Status
# --------    ----    ------
# brewops-dev barista Created
```

### 7.3 Structured logger

```powershell
# Private\Write-BrewLog.ps1
function Write-BrewLog {
    param(
        [ValidateSet('Debug','Info','Warning','Error')][string]$Level = 'Info',
        [Parameter(Mandatory)][string]$Message,
        [hashtable]$Data = @{}
    )
    $entry = [ordered]@{
        ts      = [DateTimeOffset]::UtcNow.ToString('o')
        level   = $Level
        corrId  = $script:CorrelationId
        msg     = $Message
    }
    foreach ($k in $Data.Keys) { $entry[$k] = $Data[$k] }
    $json = [System.Text.Json.JsonSerializer]::Serialize([hashtable]$entry)
    if ($env:BREWOPS_LOG) {
        $json | Out-File -FilePath $env:BREWOPS_LOG -Append -Encoding utf8
    } else {
        Write-Verbose $json
    }
}
```
```text
# Example line in $env:BREWOPS_LOG:
# {"ts":"2026-11-18T10:00:00.000Z","level":"Info","corrId":"a3f7e1b2","msg":"User created","userName":"brewops-dev","role":"barista"}
```

### 7.4 Retry helper

```powershell
# Private\Invoke-BrewRetry.ps1
function Invoke-BrewRetry {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][scriptblock]$Action,
        [int]$MaxAttempts = 3,
        [int]$BaseDelayMs = 200
    )
    $attempt = 0
    do {
        $attempt++
        try { return & $Action }
        catch {
            if ($attempt -ge $MaxAttempts) { throw }
            $delay = $BaseDelayMs * [math]::Pow(2, $attempt - 1)
            Write-Verbose "Attempt $attempt failed; retrying in ${delay}ms"
            Start-Sleep -Milliseconds $delay
        }
    } while ($true)
}
```
```text
# Tests mock Start-Sleep so they run instantly:
# Mock Start-Sleep { }
```

### 7.5 Build script

```powershell
# build.ps1
param([string]$Version = '1.0.0')

$out = "dist\BrewOps-$Version"
if (Test-Path $out) { Remove-Item $out -Recurse -Force }
Copy-Item src\BrewOps $out -Recurse

# Stamp the version into the manifest
Update-ModuleManifest -Path "$out\BrewOps.psd1" -ModuleVersion $Version

# Verify the changelog has this version
if (-not (Select-String -Path CHANGELOG.md -Pattern "## \[$Version\]")) {
    throw "CHANGELOG.md has no entry for [$Version]"
}

# Checksum
$hash = (Get-FileHash "$out\BrewOps.psd1" -Algorithm SHA256).Hash
"BrewOps-$Version SHA256: $hash" | Out-File "dist\BrewOps-$Version.sha256"
Compress-Archive -Path $out -DestinationPath "dist\BrewOps-$Version.zip" -Force
Write-Host "Built dist\BrewOps-$Version.zip  SHA256: $hash"
```
```text
# Output:
# Built dist\BrewOps-1.0.0.zip  SHA256: 3A7F...
```

## 8. Hands-on lab

See the full lab guide: [C07-LAB20 Ship BrewOps 1.0](../labs/LAB20_Ship_BrewOps_1.0/README.md)

**Objective:** Bring the BrewOps module from 0.9.0 to a 1.0 release: five commands, structured logging with a correlation ID, retries, `-WhatIf` on every command, Pester tests above 70 % coverage, a CI workflow that passes on Windows and Ubuntu, and a checksummed package published to a local repository.

**Environment and cost:** Local Windows machine with PowerShell 7 (or 5.1) and Pester 5. Free. A GitHub account is needed only for the optional CI run.

**Prerequisites and tools:** C07-L13 (Pester and PSScriptAnalyzer), C07-L16 (scheduling and unattended scripts), C07-L19 (execution policy and signing). Pester 5.6 or later; PSScriptAnalyzer 1.22 or later.

**Validation:** Run `Invoke-Pester -CI -CodeCoverage`; coverage must be at or above 70 %. Run `build.ps1 -Version 1.0.0`; the zip and checksum file must appear in `dist/`.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `ShouldProcess` runs but `-WhatIf` does not suppress the change | `ShouldProcess` is called but its return value is not used as a gate | Wrap the change in `if (-not $PSCmdlet.ShouldProcess(...)) { return }` |
| Pester reports 100 % coverage but you get a production regression | Tests call functions but assert only return values, not side-effects | Add tests for Warning/Critical thresholds, `-WhatIf`, failure paths, and second-run idempotence |
| `Start-Sleep` takes real time in tests | Real `Start-Sleep` is not mocked | `Mock Start-Sleep { }` before the retry tests |
| JSON log line is a nested object | A `List[object]` or complex type was passed as a data value | Call `.ToArray()` on lists; pass scalar values in the `$Data` hashtable |
| `ConvertFrom-Json` count is `1` on a two-element array in PS 5.1 | PS 5.1 returns a wrapper object; `.Count` sees one object | Pipe through `ForEach-Object { $_ }` to enumerate, or use `@(... | ConvertFrom-Json)` after enumerating |
| The release job fails with "CHANGELOG.md has no entry" | The version was bumped in the manifest without updating CHANGELOG | Add a `## [1.0.0] - date` heading to CHANGELOG before running `build.ps1` |
| PSScriptAnalyzer reports `PSUseApprovedVerbs` on a private helper | Private function uses an unapproved verb | Rename with an approved verb (use `Get-Verb` to list them) or add a justified `[Diagnostics.CodeAnalysis.SuppressMessageAttribute]` |
| Signing: `NotDigitallySigned` after re-signing | Old signature block still present; file edited after the original signing | Ensure the file is clean before re-signing; `Set-AuthenticodeSignature` replaces the whole block |

## 10. Best practices

- **One command per file, named after the function.** Reviewers find code in seconds; `git blame` shows history per command.
- **Never put secrets in configuration files.** Configuration files are committed and copied; store only key names, never values (C07-L11).
- **Gate every release on green tests and a changelog entry.** Automate the check in `build.ps1`; a human cannot be expected to remember.
- **Use `SupportsShouldProcess` with `ConfirmImpact = 'High'` for deletions.** A prompt before an irreversible action saves a production incident.
- **Mock the edges, not the middle.** Mock disk reads, web calls and sleep; keep your own logic real so tests prove behaviour, not wiring.
- **Idempotent commands first, then retry.** Retrying a non-idempotent call without an idempotency key is a correctness bug, not a reliability improvement.
- **Version artefacts are immutable.** A fixed `1.0.0` that worked is safer than a rebuilt one; a bug fix is `1.0.1`.
- **Run CI on both Windows and Ubuntu.** Path separators and missing cmdlets are only visible under test.

## 11. Knowledge check

1. A script declares `SupportsShouldProcess` and calls `$PSCmdlet.ShouldProcess` but always makes the change whether or not `-WhatIf` is passed. What is the bug?
   - a) `SupportsShouldProcess` is false
   - b) The return value of `ShouldProcess` is not used as a gate
   - c) `ConfirmImpact` is set too low
   - d) The script is not in a module

2. You add a new parameter `-LogPath` to `Get-BrewHealth`. Which SemVer component should increase?
   - a) MAJOR – it breaks callers
   - b) MINOR – it adds a backward-compatible capability
   - c) PATCH – it is a bug fix
   - d) No change needed

3. `New-BrewUser` runs twice with the same `-UserName`. The second call returns `Status = 'AlreadyExists'` and writes nothing. What property makes this safe to retry?

4. A test has 100 % coverage but the production command deletes the wrong folder when given a drive root. What type of test is missing?

5. Write the one-line PowerShell command that checks whether a configuration value was explicitly passed by the caller (not just set by a default).

6. The nightly job fails at 3 a.m. The log file has 2,000 lines from three overlapping runs. What field lets you filter to only the failing run's lines?

7. A release zip for version `1.0.0` already exists in the private repository. You find a minor bug and want to fix it. What is the correct version for the new release?

8. CI passes on Windows but fails on Ubuntu with `The term 'Get-ACL' is not recognised`. What is the root cause and what is the correct fix?

Answers: [exercises/L20_answers.md](../exercises/L20_answers.md)

## 12. Practical assignment

**Context:** The Brewbase operations team has asked for a `Remove-BrewTempData` command that deletes files in a configurable temp directory older than a configurable number of days.

**Requirements:**
1. The command is in the BrewOps module under `Public/Remove-BrewTempData.ps1`.
2. It supports `SupportsShouldProcess` with `ConfirmImpact = 'High'`.
3. It refuses any path that is a drive root or does not exist and throws a descriptive error.
4. It reads the default temp path and retention days from the BrewOps configuration file; an explicit parameter beats the config.
5. It logs one structured line per deleted file (level Info) and one summary line.
6. Pester tests cover: `-WhatIf` leaves no files deleted; a drive-root path is refused; a second run with no old files logs zero deletions; the correlation ID appears in the log.
7. Update the manifest `FunctionsToExport`, the README command table, and CHANGELOG.

**Acceptance criteria:** `Invoke-Pester -CI` exits 0 with the new tests; `build.ps1` builds without errors; `-WhatIf` on a directory with 10 old files prints 10 "What if" lines and deletes nothing.

Hints: [exercises/L20_hints.md](../exercises/L20_hints.md)
Reference solution: [exercises/L20_solution.md](../exercises/L20_solution.md)

## 13. Lesson summary

- A **toolkit** is a module, entry scripts, a configuration file, tests and a release process — not a pile of scripts.
- Semantic versioning communicates the impact of a change: MAJOR breaks callers, MINOR adds backwards-compatibly, PATCH fixes bugs.
- **Never put secrets in configuration files.** Configuration files are committed; they hold key names, not values.
- **Structured logging with a correlation ID** turns an unreadable log file into a searchable incident record.
- **Retries are only safe on idempotent operations.** Retrying a create without an idempotency key may duplicate the action.
- `-WhatIf` and `ConfirmImpact = 'High'` on destructive commands convert most human errors from incidents into warnings.
- **Mock the edges** (disk, network, sleep) to keep tests fast and deterministic; test behaviour, not wiring.
- **Green CI on both Windows and Ubuntu** is the only honest proof that a cross-platform toolkit is cross-platform.
- Versions in the repository are **immutable**: a bug fix gets a new version, never an overwrite.

## 14. Further learning

- PowerShell documentation: [about_Module_Manifests](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_module_manifests) · [about_Functions_CmdletBindingAttribute](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_functions_cmdletbindingattribute) · [about_Functions_Advanced_Parameters](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_functions_advanced_parameters)
- Pester documentation: [pester.dev](https://pester.dev) — specifically the Code Coverage guide and the Mock documentation
- Semantic Versioning: [semver.org](https://semver.org) — the specification and FAQ
- PSResourceGet (Install-PSResource): [PowerShell Gallery documentation](https://www.powershellgallery.com/packages/Microsoft.PowerShell.PSResourceGet)
- Research key SWE-PATTERNS-01 covers immutability and versioning patterns used here
