---
id: C07-L13
course: C07
module: C07-M4
title: Testing with Pester and static analysis
level: intermediate
type: hands-on
estimated_minutes: 180
prerequisites: [C07-L12]
environment: local-vm
cost: "Free. No accounts and no paid services."
tools: ["Pester 5.x (5.9.1 is the last 5.x release; Pester 6 exists and keeps the same core syntax)", "PSScriptAnalyzer 1.2x", "Windows PowerShell 5.1 (build 5.1.26100.9711, in-box Pester 3.4.0 only on the authoring machine)", "PowerShell 7 on the Ubuntu Server 24.04 VM (not available on the authoring machine)"]
diagrams: []
labs: [C07-LAB13]
deprecations: []
status: draft
last_reviewed: 2026-11-16
validated_on: null
---

# Testing with Pester and static analysis

## 1. Lesson introduction

You packaged `BrewOps` in the last lesson. It works on your Windows laptop, you install it on the Ubuntu VM, and the first call fails with an error you have never seen. Or worse: it runs and returns nothing. A function that listed log files with `ls`, read them with `cat`, built a path with a hard-coded backslash and asked WMI for the operating system all worked perfectly where it was written, and every one of those habits breaks somewhere else.

Testing is how you find that out *before* the server does. **Pester** is the test framework for PowerShell; **PSScriptAnalyzer** is a static checker that reads your code without running it and flags risky or non-portable constructs. Together they give you a fast feedback loop: write a small test that states what a function must do, run it in seconds, and fail loudly when someone breaks it.

This lesson teaches Pester 5 (the structure of a test file, why code must live in `BeforeAll`, the `Should` assertions), mocking so that tests never call real web services or touch real servers, `TestDrive` for safe temporary files, coverage and CI-friendly output, then PSScriptAnalyzer with a settings file, and finally the cross-platform pitfalls behind a module that "works only on Windows". CI itself is C11's subject; here you only learn to run the same commands on a Windows and a Linux runner.

**The problem this lesson solves:** without tests you discover a broken function, or a function that only works on one operating system, in production; with tests and a static check you discover it in seconds on a developer machine.

## 2. Prerequisites

- C07-L12: the `BrewOps` module layout (`Public`/`Private`, manifest). The lab gives you a module to test, so any working module is enough.
- C07-L06 to C07-L09: advanced functions, error handling.
- An Ubuntu Server 24.04 VM with PowerShell 7 (C07-L01) for the second half of the lab. If you have only Windows, you can still do the static parts and the Windows tests.

**Self-check:**
1. What does `Join-Path 'logs' 'a.log'` return on Windows, and what should it return on Linux?
2. What is `$IsWindows`, and does it exist in Windows PowerShell 5.1?
3. What does a function's `[CmdletBinding()]` add?

## 3. Learning objectives

After this lesson you will be able to:

1. **Write** Pester 5 tests with `Describe`, `Context`, `It`, `BeforeAll` and `Should` assertions.
2. **Isolate** code under test with `Mock`, `Should -Invoke` and `TestDrive`.
3. **Enforce** style and safety rules with PSScriptAnalyzer settings.
4. **Diagnose and fix** cross-platform failures in a module that works only on Windows.

## 4. Conceptual explanation

### 4.1 Which Pester you actually have

Windows PowerShell 5.1 ships with **Pester 3.4.0** in the box. On the authoring machine `Get-Module -ListAvailable Pester` showed exactly that version. Pester 3 uses different syntax (`Should Be` without a dash, no discovery phase) and `Invoke-Pester` will quietly use it unless you install Pester 5 and import it. Always check:

```powershell
Get-Module -ListAvailable Pester | Sort-Object Version -Descending | Select-Object Name, Version
```

To install Pester 5 over the signed in-box copy on Windows PowerShell 5.1, the usual command (not run here) is:

```powershell
Install-Module Pester -MinimumVersion 5.0 -Scope CurrentUser -Force -SkipPublisherCheck
```

`-SkipPublisherCheck` is needed because the in-box module is signed by Microsoft and the Gallery copy by a different publisher. On PowerShell 7 and Linux there is no in-box Pester and a normal install is enough. All examples below use **Pester 5 syntax** and were not executed on the authoring machine (only Pester 3.4.0 was available there); see the report notes in the lab. Pester 6 has been released as well, and the syntax in this lesson works there too, but check its release notes for changed defaults.

### 4.2 The shape of a test file

By convention, tests live in `Name.Tests.ps1`. Pester finds files with that suffix.

```powershell
BeforeAll {
    Import-Module (Join-Path $PSScriptRoot 'BrewOps.psd1') -Force
}

Describe 'Test-BrewPort' {
    It 'accepts 3000' {
        (Test-BrewPort -Port 3000).Valid | Should -BeTrue
    }
    It 'rejects 70000' {
        (Test-BrewPort -Port 70000).Valid | Should -BeFalse
    }
}
```

| Block | Meaning |
|---|---|
| `Describe` | The thing under test (a function, a module). Can nest. |
| `Context` | A scenario or condition inside a `Describe` ("when the log is empty"). Optional. |
| `It` | One test: a sentence stating one behaviour. |
| `BeforeAll` / `AfterAll` | Run once for the block (setup and teardown). |
| `BeforeEach` / `AfterEach` | Run before and after every `It`. |

Rule of thumb: an `It` fails for exactly one reason and its name says which.

### 4.3 Why code belongs in `BeforeAll`: discovery and run

Pester 5 runs every test file in **two phases**:

1. **Discovery.** Pester executes the file to *find* the `Describe`, `Context` and `It` blocks. Code **outside** the blocks runs now, and `It` bodies do not run.
2. **Run.** Pester executes `BeforeAll`, then each `It` in order.

The consequence that surprises everybody: a variable you define at the top of the file or inside a `Describe` (outside `BeforeAll`) exists during discovery but is **gone** in the run phase.

```powershell
# Wrong in Pester 5
$path = 'C:\temp\x.log'
Describe 'bad' {
    It 'sees $path' { $path | Should -Not -BeNullOrEmpty }     # fails: $path is empty at run time
}

# Right
BeforeAll { $path = 'C:\temp\x.log' }
Describe 'good' {
    It 'sees $path' { $path | Should -Not -BeNullOrEmpty }
}
```

Put anything an `It` needs, such as imports, paths and helper functions, in `BeforeAll`. The exception is data that *generates* tests, such as `-ForEach` arrays, which must exist in discovery. Pester 5 removed the reliance on file-level setup, which is why many Pester 3 tests need rewriting.

### 4.4 `Should` and the operators you will use

`Should` takes the value from the pipeline and compares:

| Operator | Checks | Example |
|---|---|---|
| `-Be` | Equal (case-insensitive for strings) | `1 + 1 \| Should -Be 2` |
| `-BeExactly` | Equal, case-sensitive for strings | `'Brew' \| Should -BeExactly 'Brew'` |
| `-BeTrue`, `-BeFalse`, `-BeNullOrEmpty` | Truthiness | `$r \| Should -Not -BeNullOrEmpty` |
| `-Contain` | Collection contains an item | `$names \| Should -Contain 'a.log'` |
| `-HaveCount` | Collection size | `$names \| Should -HaveCount 2` |
| `-Match` | Regex match | `$text \| Should -Match 'ERROR'` |
| `-Throw` | A script block throws | `{ Get-BrewDefault 'x' } \| Should -Throw` |
| `-Not` | Negates the next operator | `Should -Not -Be 3` |

Two traps: `-Throw` needs a **script block** (`{ ... }`), otherwise the code runs before `Should` and the error escapes. And a collection piped to `Should -Be` is compared as a whole: `1,2 | Should -Be 1,2` works, but check `-HaveCount` first when you care about size.

### 4.5 Mocking: `Mock`, `Should -Invoke`, `-ModuleName`

A **mock** replaces a command inside the test so that the test controls what it returns and nothing real happens. This is what keeps tests offline and fast.

```powershell
Describe 'Get-BrewHealthStatus' {
    BeforeAll {
        Mock Invoke-RestMethod { [pscustomobject]@{ status = 'ok' } }
    }
    It 'reports Healthy when the API says ok' {
        Get-BrewHealthStatus | Should -Be 'Healthy'
        Should -Invoke Invoke-RestMethod -Times 1 -Exactly
    }
}
```

`Mock Invoke-RestMethod {...}` replaces the command for the scope of the block. `Should -Invoke` asserts that the mock **was called**, how often and optionally with which parameters (`-ParameterFilter { $Uri -like '*/healthz' }`). Use it for effects you cannot see in the output: "did it send the DELETE once, and only for order 1002?"

**Modules need `-ModuleName`.** A function inside a module resolves commands in the *module's* scope, so a mock created in the test scope is invisible to it. Tell Pester where the call is made:

```powershell
Mock Invoke-RestMethod { ... } -ModuleName BrewOps
Should -Invoke Invoke-RestMethod -ModuleName BrewOps -Times 1 -Exactly
```

To test a private function you can run test code inside the module with `InModuleScope BrewOps { ... }`; use it sparingly, because tests that reach into internals break when you refactor. Prefer testing public behaviour.

You can only mock what exists as a command. Native executables can be mocked once you call them through a thin wrapper function you own. Do not mock what you are testing.

### 4.6 `TestDrive` and `TestRegistry`

`TestDrive:` is a temporary folder that Pester creates for each `Describe` or `Context` and deletes afterwards. Use `$TestDrive` (a path string) or the `TestDrive:\` PSDrive to create files without touching real folders:

```powershell
It 'counts ERROR lines' {
    $log = Join-Path $TestDrive 'orders.log'
    Set-Content $log @('INFO a', 'ERROR b', 'ERROR c')
    Get-BrewLogErrorCount -Path $log | Should -Be 2
}
```

Build paths with `Join-Path $TestDrive ...`: the literal `TestDrive:\x` PSDrive form works only inside PowerShell, while external programs and .NET APIs need the real path. `TestRegistry:` does the same for the Windows registry (a temporary key, removed afterwards) and is Windows-only.

### 4.7 Running, configuration, coverage and CI output

Run everything under a folder:

```powershell
Invoke-Pester -Path .\tests -Output Detailed
```

Real automation uses the **configuration object**, which is also what a CI job runs:

```powershell
$config = New-PesterConfiguration
$config.Run.Path                    = '.\tests'
$config.Run.PassThru                = $true
$config.Output.Verbosity            = 'Normal'
$config.CodeCoverage.Enabled        = $true
$config.CodeCoverage.Path           = '.\BrewOps\Public', '.\BrewOps\Private'
$config.TestResult.Enabled          = $true
$config.TestResult.OutputFormat     = 'JUnitXml'
$config.TestResult.OutputPath       = '.\testResults.xml'
$result = Invoke-Pester -Configuration $config
exit $result.FailedCount
```

- **Code coverage** reports which lines of your functions ran during the tests. It shows what you did *not* test; it does not show that what ran is correct. Pester writes a coverage file (JaCoCo format by default) and prints a percentage; set a floor in CI (for example `CodeCoverage.CoveragePercentTarget = 70`).
- **Result files**: `NUnitXml` (the default) and `JUnitXml` are understood by most CI systems, which show failed tests in their UI.
- **Exit code**: `Invoke-Pester` does not set the process exit code by default in all configurations; `$config.Run.Exit = $true` (or exiting with `$result.FailedCount` as shown) makes a failing test fail the job.

### 4.8 PSScriptAnalyzer

**PSScriptAnalyzer** parses scripts and applies rules. Run it on a folder:

```powershell
Invoke-ScriptAnalyzer -Path .\BrewOps -Recurse -Severity Warning, Error
```

Each finding has a rule name, severity (`Information`, `Warning`, `Error`), line and message. Useful default rules for this course:

| Rule | Catches |
|---|---|
| `PSAvoidUsingCmdletAliases` | `ls`, `gci`, `%`, `?` in scripts (aliases differ between platforms and hurt readability) |
| `PSAvoidUsingWriteHost` | `Write-Host` for data (cannot be captured or redirected) |
| `PSUseApprovedVerbs` | Functions named with unapproved verbs |
| `PSUseShouldProcessForStateChangingFunctions` | `Remove-`, `Set-`, `Stop-` functions without `-WhatIf` support |
| `PSAvoidUsingPlainTextForPassword`, `PSAvoidUsingConvertToSecureStringWithPlainText` | Secrets handled carelessly (C07-L11) |
| `PSUseDeclaredVarsMoreThanAssignments` | Variables assigned and never used |
| `PSUseCompatibleCommands`, `PSUseCompatibleSyntax`, `PSUseCompatibleTypes` | Commands, syntax or types missing from target PowerShell versions or platforms you name |

A **settings file** (a `.psd1`) pins the rules so everyone and CI use the same:

```powershell
# PSScriptAnalyzerSettings.psd1
@{
    Severity     = @('Error', 'Warning')
    IncludeRules = @('PSAvoidUsingCmdletAliases', 'PSAvoidUsingWriteHost', 'PSUseApprovedVerbs',
                     'PSUseShouldProcessForStateChangingFunctions', 'PSUseCompatibleSyntax')
    ExcludeRules = @()
    Rules        = @{
        PSUseCompatibleSyntax = @{ Enable = $true; TargetVersions = @('5.1', '7.2') }
    }
}
```

```powershell
Invoke-ScriptAnalyzer -Path .\BrewOps -Recurse -Settings .\PSScriptAnalyzerSettings.psd1
```

**Suppression** is for a justified exception, with the reason written down, applied narrowly to one function:

```powershell
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '', Justification = 'Interactive progress banner, not data')]
param()
```

A suppression with no justification is a code-review finding. Static analysis cannot tell that `ls` will fail on Linux with a clear message, but `PSAvoidUsingCmdletAliases` flags it, and that one rule would have prevented two of the lab's failures. (PSScriptAnalyzer was not run on the authoring machine: the module could not be installed there.)

## 5. Architecture and working principles

### 5.1 Where the checks sit

A healthy module has three layers of checking, ordered from fastest and cheapest to slowest and most realistic:

1. **Static analysis** (PSScriptAnalyzer, `Test-ModuleManifest`): reads code, runs nothing, takes seconds, catches style, safety and many portability problems.
2. **Unit tests** (Pester with mocks and `TestDrive`): run your functions with controlled inputs, no network, no real servers.
3. **Integration tests** (a real VM, a real API): slow, need an environment, catch what mocks hide. In this course these are the labs.

The *same* tests run on a developer laptop and on a CI runner; only the platform differs. A matrix of "Windows PowerShell 5.1, PowerShell 7 on Windows, PowerShell 7 on Linux" is the minimum for a module that claims `CompatiblePSEditions = Desktop, Core`. (Writing that CI workflow is C11-L02 and the final project; here you just run the commands by hand on two machines.)

### 5.2 The cross-platform pitfalls

Most "works on Windows only" failures come from a short list. Each can be found statically or by a test on a second platform.

| Pitfall | Why it breaks | Portable form |
|---|---|---|
| **Hard-coded `\` separators** (`"$Root\config\x.json"`, `.Split('\')`) | Linux separator is `/`; a backslash is an ordinary character in a Linux file name | `Join-Path`, `Split-Path`, `[IO.Path]::Combine` |
| **Case sensitivity** | Windows (NTFS) file names are case-insensitive; Linux file systems are case-sensitive | Use the exact name, and enable a test that checks it on Linux. Recorded on Windows: `Test-Path` for `casetest.TXT` returned `True` for a file created as `CaseTest.txt` |
| **Aliases** | Windows PowerShell defines `ls`, `cat`, `sleep`, `curl`, `ps` and others as aliases for cmdlets. Recorded: `ls -> Get-ChildItem`, `cat -> Get-Content`, `sleep -> Start-Sleep`, `curl -> Invoke-WebRequest`. On Linux, PowerShell 7 does not define the ones that collide with native programs, so `ls` runs `/bin/ls` and `-Filter` is not a parameter | Use full cmdlet names in scripts |
| **Windows-only cmdlets** | `Get-WmiObject` (Windows PowerShell only; recorded as version 3.1.0.0 on 5.1), `Get-CimInstance Win32_*` classes, `Get-EventLog`, registry providers, `Get-Service` on Linux has different behaviour | Branch on platform, or use a .NET API such as `[System.Runtime.InteropServices.RuntimeInformation]::OSDescription` |
| **`$IsWindows` and friends** | They exist only in PowerShell 6 and later. In Windows PowerShell 5.1 the variable is **undefined**: recorded `$IsWindows` expands to nothing and `$null -eq $IsWindows` is `True` | `$IsWindows -or $PSVersionTable.PSEdition -eq 'Desktop'` |
| **Environment variables** | `$env:COMPUTERNAME`, `$env:USERPROFILE`, `$env:TEMP` do not exist on Linux (it has `HOSTNAME`, `HOME`, `TMPDIR`) | `[Environment]::MachineName`, `[IO.Path]::GetTempPath()`, `$HOME` |
| **Line endings and encoding** | Files with CRLF line endings or a UTF-8 BOM can break shebangs, here-strings and byte-exact comparisons on Linux; Windows PowerShell 5.1 writes UTF-16 with `>` and ANSI with `Set-Content` unless told | Normalise to LF in the repository (`.gitattributes`), pass `-Encoding utf8` |
| **Paths in tests** | `C:\temp` literals | `$TestDrive`, `[IO.Path]::GetTempPath()` |
| **Execution policy, `Get-ExecutionPolicy`** | Windows only; on Linux it is always `Unrestricted` | Do not rely on it for logic |

The recorded evidence is from Windows PowerShell 5.1; the statements about PowerShell 7 on Linux (which aliases are absent, `ls` running the native program) describe documented behaviour and were **not executed** here because PowerShell 7 and a Linux machine were not available.

### 5.3 A principle for failing tests

When a test fails on one platform and passes on another, ask three questions in order: *Is it the path?* (separator or case), *Is it a command?* (alias, Windows-only cmdlet, missing native tool) *Is it the data?* (line endings, encoding, locale, time zone). Those three cover nearly everything, and the error text usually names the culprit: "A parameter cannot be found that matches parameter name 'Filter'" points at a native `ls`; "Cannot find path '/.../data/defaults.json'" with a file that exists points at case; "The term 'Get-WmiObject' is not recognized" is self-explanatory.

## 6. Real-world engineering examples

**Scenario A: the mock saves the weekend.** `Get-BrewHealthStatus` calls the API. The test mocks `Invoke-RestMethod` three ways: returns `ok`, throws a 503, returns slow. The function's retry logic is tested in milliseconds without an API. When the API team changes the health response format, the test on the real contract (a separate, small integration test) fails, not 40 unit tests.

**Scenario B: the cleanup that must not delete.** A function removes log files older than 14 days. The test creates files in `TestDrive:` with `LastWriteTime` set 3 days and 20 days back, runs the function with `-WhatIf`, asserts that both files remain, runs it for real and asserts that only the old one is gone. That one test prevents the incident every operations team fears.

**Scenario C: the analyser as a gatekeeper.** The team adds PSScriptAnalyzer with a settings file to the pull-request check. In the first week it flags 40 uses of `Write-Host` and 12 aliases. The team fixes the aliases (a mechanical change) and suppresses `Write-Host` in two interactive scripts with a written justification. The rule set grows slowly; they never turn a rule off because it is inconvenient.

**Scenario D: the Linux build agent.** A module is tested only on Windows for a year. The first Linux pipeline fails five tests: a hard-coded backslash, `ls`, `cat`, `Get-WmiObject` and a file called `Defaults.json` loaded as `defaults.json`. Four of the five are found by PSScriptAnalyzer rules or a platform-compatibility check; the case mismatch is found only by running on Linux. This is exactly the shape of the lab.

## 7. Technical demonstration

Run where stated. Pester 5 and PSScriptAnalyzer blocks were **not executed** (not installable on the authoring machine); the static checker in 7.3 and all behaviours on Windows PowerShell 5.1 were run.

### 7.1 A first Pester 5 file

`BrewOps.Tests.ps1` next to the module folder `BrewOpsPorts`:

```powershell
BeforeAll {
    $moduleDir = Join-Path $PSScriptRoot 'BrewOpsPorts'
    Import-Module (Join-Path $moduleDir 'BrewOpsPorts.psd1') -Force
}

Describe 'Get-BrewLogErrorCount' {
    It 'counts lines containing ERROR' {
        $log = Join-Path $TestDrive 'orders.log'
        Set-Content -Path $log -Value @('INFO start', 'ERROR db timeout', 'INFO ok', 'ERROR queue full')
        Get-BrewLogErrorCount -Path $log | Should -Be 2
    }
    It 'returns 0 for a clean log' {
        $log = Join-Path $TestDrive 'clean.log'
        Set-Content -Path $log -Value @('INFO start', 'INFO ok')
        Get-BrewLogErrorCount -Path $log | Should -Be 0
    }
}
```

Run it:

```powershell
Invoke-Pester -Path .\BrewOps.Tests.ps1 -Output Detailed
```

Expected shape of the output (illustrative, not recorded):

```text
Starting discovery in 1 files.
Discovery found 2 tests in 150ms.
Running tests.
Describing Get-BrewLogErrorCount
  [+] counts lines containing ERROR 18ms (14ms|4ms)
  [+] returns 0 for a clean log 6ms (5ms|1ms)
Tests completed in 400ms
Tests Passed: 2, Failed: 0, Skipped: 0, Inconclusive: 0, NotRun: 0
```

### 7.2 The functions that fail on Linux, run on Windows

The lab's `BrewOpsPorts` module is written the "Windows way". On Windows PowerShell 5.1 every function works; after the fixes of the lab solution they still work, and these are the real results:

```text
OS   : Microsoft Windows 10.0.26200
Name : <computer name>

root\config\brewops.json     # Get-BrewConfigPath -Root root
3000                         # Get-BrewDefault -Name ApiPort
brew-orders                  # Get-BrewFileLabel -Path 'logs\Brew Orders.log'
2                            # Get-BrewLogErrorCount on a log with two ERROR lines
o.log                        # Get-BrewLogFiles on a folder with o.log
```

Notice that `root\config\brewops.json` is the *correct Windows result of the fixed code*: the fix is `Join-Path`, which would print `root/config/brewops.json` on Linux. A test must therefore compute its expectation with `Join-Path` too, not write the string.

### 7.3 A static portability check that runs anywhere

The lab's `check.ps1` does not need Pester or PSScriptAnalyzer. It parses each `.ps1` with PowerShell's own parser and looks for the faults. The core of it:

```powershell
$ast = [System.Management.Automation.Language.Parser]::ParseFile($file, [ref]$tokens, [ref]$errs)
$ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] }, $true) |
    ForEach-Object { $_.GetCommandName() } | Where-Object { $_ -in 'ls', 'cat', 'Get-WmiObject' }
```

Run against the starting module on Windows PowerShell 5.1 it printed:

```text
FAIL no Windows-only aliases (Get-BrewLogErrorCount.ps1:cat, Get-BrewLogFiles.ps1:ls)
FAIL no Windows-only cmdlets (Get-BrewHostInfo.ps1:Get-WmiObject)
FAIL no hard-coded backslash separators (Get-BrewConfigPath.ps1:$Root\config\brewops.json)
FAIL file and folder names in Get-BrewDefault match the real case
FAIL tests file has at least 7 It blocks (found 0)
SKIP Pester 5 is not installed here; install it (Install-Module Pester -MinimumVersion 5.0 -Scope CurrentUser) to run the suite
5 check(s) failed
```

and after the reference solution, `All checks passed` with the same SKIP line. This is a teaching version of what PSScriptAnalyzer does with its many rules: using the parser's tree instead of text search.

### 7.4 Running on the Linux VM (not run)

On the Ubuntu VM in `pwsh`, with Pester 5 installed (`Install-Module Pester -Scope CurrentUser`), run the same `Invoke-Pester` against the *starting* module. Expected: five failing tests, one for each fault, with messages like these (illustrative):

```text
[-] lists only .log files   A parameter cannot be found that matches parameter name 'Filter'.
[-] counts lines containing ERROR   ... cat: invalid option -- 'R'
[-] returns an OS description   The term 'Get-WmiObject' is not recognized ...
[-] builds the path with the platform separator   Expected 'root/config/brewops.json', but got 'root\config\brewops.json'.
[-] reads a value from the data file   Cannot find path '.../data/defaults.json' because it does not exist.
```

## 8. Hands-on lab

**C07-LAB13: BrewOps passes on Windows and fails on Linux.** Tier `local-vm`, free, about 150 minutes. This is a **broken-start** lab.

1. Run `setup.ps1` on Windows: you get a provided module `BrewOpsPorts` with six public functions and an empty `tests` folder.
2. Write Pester 5 tests (at least seven `It` blocks) covering all six functions, using `TestDrive` and one `Mock`.
3. Run the tests on Windows: they pass. Copy the lab folder to the Ubuntu VM and run `pwsh -File check.ps1` and `Invoke-Pester` there: five tests fail.
4. Diagnose each failure from the error text using the three questions of 5.3, fix the module, and rerun on both platforms.
5. Run `check.ps1` on both platforms.

**Automation level: partial.** `check.ps1` runs the static portability checks and the Pester suite wherever Pester 5 is present; the Ubuntu half needs a VM and a person. Verified on Windows PowerShell 5.1: after `setup.ps1`, `check.ps1` fails five checks; after `solution.ps1` it passes (the Pester run was skipped there because only Pester 3.4.0 exists). The Pester 5 reference tests and the Linux failures were **not executed**. See [LAB13](../labs/LAB13_BrewOps_Passes_On_Windows_And_Fails_On_Linux/README.md).

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Variables are empty inside `It` | Defined outside `BeforeAll` (Pester 5 discovery/run split) | Move setup into `BeforeAll`/`BeforeEach` |
| Tests written for Pester 3 fail with parameter errors (`Should Be`) | Old syntax | Use `Should -Be`; check `Get-Module Pester` version |
| `Invoke-Pester` seems to use the old Pester | In-box 3.4.0 is loaded first | `Import-Module Pester -MinimumVersion 5.0 -Force` before running |
| `Install-Module Pester` fails with a publisher/catalog error on 5.1 | The in-box copy is signed by a different publisher | Add `-SkipPublisherCheck` (and `-Force`) |
| The mock is never called | Function lives in a module, mock is in test scope | `-ModuleName BrewOps` on both `Mock` and `Should -Invoke` |
| `Should -Throw` test fails with the real error | Passed the call directly instead of a script block | Wrap in `{ ... }` |
| Test passes alone and fails in the suite (or reverse) | Shared state: a module loaded with an old version, a leftover file | `Import-Module -Force` in `BeforeAll`; use `TestDrive`; reset in `AfterAll` |
| `TestDrive:\file` path rejected by .NET or a native tool | PSDrive path is PowerShell-only | Use `$TestDrive` (the real path) with `Join-Path` |
| PSScriptAnalyzer reports the same rule for 20 files | A style that is deliberate everywhere | Fix it, or exclude the rule in the settings file with a comment, not 20 suppressions |
| Passes on Windows, fails on Linux | See 5.2 | Ask: path, command, or data? |
| Everything passes on Linux but a Windows-only function was never exercised | Test was skipped or mocked away | Use `-Skip:(-not $IsWindows)` deliberately, and keep a Windows test job |

**Debugging approach.** Run a single file and test by name (`Invoke-Pester -Path .\x.Tests.ps1 -FullNameFilter '*Config*' -Output Detailed`). Read the first error, not the last. Print what the function actually returned (`$r | Format-List *`) before changing the assertion. Reproduce Linux failures in a clean `pwsh -NoProfile` session on the VM, not in your Windows profile.

## 10. Best practices

- **One behaviour per `It`, a name that reads as a sentence.**
- **Arrange, act, assert**, with setup in `BeforeAll`/`BeforeEach` and nothing the test needs defined outside them.
- **Keep unit tests offline and deterministic.** Mock network, time and other machines; use `TestDrive`.
- **Test public behaviour.** Use `InModuleScope` only when you must.
- **Compute expectations the way the code does** (`Join-Path`), never hard-code separators in tests.
- **Name the platform when a test is platform-specific**, and skip it explicitly: `It 'reads the registry' -Skip:(-not ($IsWindows -or $PSVersionTable.PSEdition -eq 'Desktop')) { ... }`.
- **Run PSScriptAnalyzer in CI with a settings file** and treat errors and warnings as failures. Suppress narrowly with a justification.
- **Use coverage to find blind spots**, not as a target to game. A threshold such as 70% is a floor that keeps new code tested.
- **Emit JUnit or NUnit XML in CI** and fail the job on a non-zero exit code.
- **Test on every platform you declare in the manifest** (`CompatiblePSEditions`).

## 11. Knowledge check

Answers are in `exercises/L13_answers.md`.

1. **Multiple choice.** In a Pester 5 file you define `$path = 'x.log'` at the top and use `$path` inside an `It`. What happens?
   a) Works  b) `$path` is empty in the `It` because the run phase does not keep file-level variables  c) Pester throws at parse time  d) Works only on Linux
2. **Multiple choice.** Which assertion fails when the string is `'Brew'` and the expected text is `'brew'`?
   a) `Should -Be`  b) `Should -BeExactly`  c) `Should -Match`  d) `Should -Contain`
3. **Conceptual.** Explain the difference between Pester's discovery phase and run phase, and say where `Import-Module` of the module under test belongs.
4. **Scenario.** `Get-BrewHealthStatus` lives in the `BrewOps` module and calls `Invoke-RestMethod`. Your test has `Mock Invoke-RestMethod { ... }` but the real command is still called. Why, and what is the fix? How do you assert it was called once?
5. **Scenario.** A function deletes files older than 14 days. Describe a test using `TestDrive` that proves it deletes only old files and that `-WhatIf` deletes nothing.
6. **Conceptual.** List four things that make a PowerShell module fail on Linux although it works on Windows, and the portable alternative for each.
7. **Practical.** Write a PSScriptAnalyzer settings file that enables alias, `Write-Host` and approved-verb rules and checks syntax compatibility with PowerShell 5.1 and 7.2, and the command to run it recursively on `.\BrewOps`.
8. **Practical.** The CI job must fail on a failing test, publish JUnit XML to `results.xml` and report coverage for `.\BrewOps\Public`. Write the configuration code.

## 12. Practical assignment

**Make BrewOpsPorts portable.** Using the module and empty tests folder from `setup.ps1`:

1. Write `tests\BrewOpsPorts.Tests.ps1` with at least seven `It` blocks covering all six public functions, using `TestDrive` for files and one `Mock` with `Should -Invoke -ModuleName`.
2. Run the suite on Windows (all pass) and then on the Ubuntu VM (five fail). Record the five error messages in `FAILURES.md` with, for each, the cause and the category (path, command, data).
3. Fix the module so the suite passes on both platforms, without deleting or weakening tests.
4. Add `PSScriptAnalyzerSettings.psd1` enabling the rules in 4.8 and make `Invoke-ScriptAnalyzer` report no warnings or errors.

**Acceptance criteria:** `check.ps1` passes on Windows and on the VM (no alias, no Windows-only cmdlet, no hard-coded separator, case-correct names, at least seven `It` blocks, and the Pester run reports zero failures); `FAILURES.md` lists five faults with correct causes; the analyser is clean. Hints: `exercises/L13_hints.md`. Solution: `exercises/L13_solution.md`.

## 13. Lesson summary

- Check which Pester you have: Windows PowerShell 5.1 ships Pester 3.4.0; this course uses Pester 5 syntax.
- Pester 5 has **discovery** and **run** phases; put everything a test needs in `BeforeAll`.
- `Should` operators (`-Be`, `-BeExactly`, `-Throw`, `-HaveCount`) assert; `Mock` and `Should -Invoke` isolate and verify calls; `-ModuleName` reaches into a module; `TestDrive` gives safe temporary files.
- The configuration object controls coverage, result files and exit codes for CI.
- PSScriptAnalyzer checks code statically; keep rules in a settings file and suppress with a justification.
- Cross-platform failures come from paths, commands and data: separators and case, aliases and Windows-only cmdlets, line endings and encoding. `$IsWindows` does not exist in Windows PowerShell 5.1.

**Next:** C07-L14 leaves single machines behind and runs commands remotely over WinRM, then restricts what remote users may do with Just Enough Administration.

## 14. Further learning

- PowerShell documentation (Microsoft): about topics on cross-platform behaviour and the PSScriptAnalyzer overview. https://learn.microsoft.com/en-us/powershell/
- PowerShell 101 (free online book): fundamentals for the scripts you are testing. https://learn.microsoft.com/en-us/powershell/scripting/learn/ps101/00-introduction
- Exercism (free coding exercises with mentoring; has a PowerShell track): practise writing small tested functions. https://exercism.org/

Pester's own documentation site and the PSScriptAnalyzer repository are the reference for rule lists and the Pester 5 migration guide (the course resource list has no entry for them yet; see the syllabus open questions).
