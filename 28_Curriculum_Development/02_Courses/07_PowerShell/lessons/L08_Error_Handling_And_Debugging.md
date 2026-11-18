---
id: C07-L08
course: C07
module: C07-M2
title: Error handling and debugging
level: intermediate
type: hands-on
estimated_minutes: 150
prerequisites: [C07-L07]
environment: local
cost: "Free. No accounts and no paid services."
tools: ["Windows PowerShell 5.1 or PowerShell 7", "Visual Studio Code with the PowerShell extension (for the debugger)", "PSScriptAnalyzer module (optional, from the PowerShell Gallery)"]
diagrams: [C07-D03]
labs: [C07-LAB08]
deprecations: []
status: draft
last_reviewed: 2026-11-16
validated_on: null
---

# Error handling and debugging

## 1. Lesson introduction

A Brewbase provisioning script ran overnight. The log ends with "Provisioning complete." and the job shows green. In the morning the `payments` service has no configuration file, `web` starts with a literal `{{TIER}}` in its settings, and nobody knows why, because the script never said anything went wrong. The script did go wrong, three times. PowerShell reported each problem faithfully, and the script ignored it.

Automation fails in a particular way: not with a crash, but with a quiet success. PowerShell makes this easy for two reasons. First, most cmdlet errors are **non-terminating**: the cmdlet reports a problem with one item, and the script carries on with the next statement. Second, native programs (`robocopy`, `git`, `docker`) do not raise PowerShell errors at all; they set an **exit code** that nobody reads unless the script asks.

This lesson teaches the difference between the two kinds of error, how to turn failures into something your script must handle (`-ErrorAction Stop`, `try`/`catch`/`finally`), how to check native exit codes, and how to find bugs you did not cause by an error at all: typos in variable names, empty pipelines and properties that do not exist. You will use `Set-StrictMode`, breakpoints and a static analyser as tools, and meet the practical habit of making a script fail loudly and early.

**The problem this lesson solves:** scripts that report success while silently failing in the middle. Deliberate error handling and a few defensive settings make failure visible.

## 2. Prerequisites

- [C07-L07](L07_Advanced_Functions.md): advanced functions, `[CmdletBinding()]`, common parameters such as `-ErrorAction`, and validation.
- C07-L05 and C07-L06: loops, output streams and the success/error stream split.
- Optional: Visual Studio Code with the PowerShell extension for the debugging section; the lab can be completed from the console alone.

**Self-check:** (1) What does the error stream (stream 2) carry? (2) What does `[CmdletBinding()]` add to a function? (3) What is an exit code?

## 3. Learning objectives

By the end of this lesson you can:

1. Distinguish terminating and non-terminating errors and control them with `-ErrorAction` and `$ErrorActionPreference`.
2. Handle failures with `try`, `catch` (including typed catches) and `finally`, and raise meaningful errors.
3. Handle native command failures with `$LASTEXITCODE` and `$PSNativeCommandUseErrorActionPreference`.
4. Debug scripts with VS Code breakpoints, `Set-PSBreakpoint`, `Set-StrictMode` and PSScriptAnalyzer.

## 4. Conceptual explanation

### 4.1 Two kinds of error

PowerShell has two error kinds, and the difference decides everything else.

A **terminating error** stops the current statement and unwinds the call stack until something catches it (a `try`/`catch`, or the top level, which ends the script). `throw`, a .NET exception from a method call, a parameter-binding failure and `$PSCmdlet.ThrowTerminatingError()` produce them.

A **non-terminating error** is written to the error stream and the cmdlet moves on to the next input item. `Get-ChildItem C:\nope, C:\Windows` prints an error for the first path and still lists the second. `Write-Error` produces one. Non-terminating errors exist because a command run on a hundred items should not die at item 3, but the cost is that **a script with ten of them can still "succeed"**.

```powershell
Get-ChildItem C:\nope, $env:windir\notepad.exe | Select-Object -ExpandProperty Name
```

The error is printed, `notepad.exe` is listed, and the script continues. A `try`/`catch` around this does nothing, because there was nothing to catch.

### 4.2 `-ErrorAction` and `$ErrorActionPreference`

Every advanced function and cmdlet has the common parameter `-ErrorAction`; the session variable `$ErrorActionPreference` is the default for commands that are not told otherwise. The values:

| Value | Effect on a non-terminating error |
|---|---|
| `Continue` (default) | Print the error, add it to `$Error`, continue |
| `SilentlyContinue` | Add to `$Error`, print nothing, continue |
| `Ignore` | Do not even add it to `$Error`; continue |
| `Stop` | Turn it into a terminating error |
| `Inquire` | Ask the user what to do |
| `Suspend` | Workflows only; not available in modern PowerShell |

For automation, the standard advice is: **use `-ErrorAction Stop` on any command whose failure you intend to handle, or set `$ErrorActionPreference = 'Stop'` near the top of a script** so that every unexpected failure ends the script visibly. Use `SilentlyContinue` or `Ignore` only for a failure that is truly harmless and expected (testing whether a file exists by reading it, for example), and always a narrow, single command, never a whole script.

Note that `-ErrorAction` does not affect terminating errors, and that `$ErrorActionPreference = 'Stop'` does not stop everything: it does not turn a native program's non-zero exit code into an error (section 4.5).

### 4.3 `try`, `catch`, `finally`

```powershell
try {
    $cfg = Get-Content -LiteralPath $path -Raw -ErrorAction Stop | ConvertFrom-Json
}
catch [System.Management.Automation.ItemNotFoundException] {
    Write-Warning "Config $path is missing; using defaults."
    $cfg = $defaults
}
catch {
    throw "Config $path is not valid JSON: $($_.Exception.Message)"
}
finally {
    Write-Verbose 'Config step finished'
}
```

- `try` holds the code whose failure you handle. Keep it small.
- `catch` runs when a terminating error occurs in `try`. Inside it, `$_` (also `$PSItem`) is the **ErrorRecord**. A **typed catch** (`catch [Type]`) handles only exceptions of that type; the first matching `catch` wins, so put the specific ones first and a general `catch` last.
- `finally` always runs, whether or not an error occurred, even after `return`. Use it for cleanup: close connections, delete temporary files.
- If you cannot handle the error, **rethrow** it with `throw` (alone inside `catch`, `throw` rethrows the current error) or wrap it in a clearer message, as above. Swallowing an error with an empty `catch { }` is the most common way to build a script that lies.

### 4.4 What an error record contains

`$_` in a `catch` block is a `System.Management.Automation.ErrorRecord`. The useful properties:

| Property | Content |
|---|---|
| `Exception` | The .NET exception; `.Message` is the human text, the type tells you what kind of failure |
| `FullyQualifiedErrorId` | A stable identifier, such as `PathNotFound,Microsoft.PowerShell.Commands.GetItemCommand`; good for matching in logs |
| `CategoryInfo` | `Category` (for example `ObjectNotFound`), the activity and the target |
| `TargetObject` | The object being processed when it failed (here the path) |
| `InvocationInfo` | Which command, which line, which script |
| `ScriptStackTrace` | The call chain |

The automatic variable `$Error` is a list of recent errors, newest first (`$Error[0]` is the last). `-ErrorVariable ev` collects errors from one command into `$ev` (use `+ev` to append) without touching `$Error`. Both are useful for post-mortem inspection and for collecting several failures to report together.

### 4.4a Raising your own errors

- `throw 'message'` or `throw [Exception]::new('message')` raises a terminating error. Use it when the function cannot continue.
- `Write-Error 'message'` raises a **non-terminating** error: the caller sees it but the function keeps going. Use it in a function that processes many items, where one failure should not stop the rest.
- `$PSCmdlet.ThrowTerminatingError($errorRecord)` from an advanced function raises a terminating error that is reported against *the function call*, not the line inside it, which gives the caller a cleaner message. Build the record with `[System.Management.Automation.ErrorRecord]::new($exception, 'ErrorId', 'InvalidOperation', $target)`.

A good error message says what failed, on what, and what to try: "Template payments.tmpl not found in C:\templates; check the template name in config.json."

### 4.5 Native commands and exit codes

A native program is any executable that is not a PowerShell cmdlet: `git`, `docker`, `robocopy`, `cmd.exe`. When it finishes, it returns an **exit code** (0 conventionally means success). PowerShell stores it in `$LASTEXITCODE`. It does **not** raise an error because of a non-zero code, and `try`/`catch` and `$ErrorActionPreference = 'Stop'` will not see it.

```powershell
cmd /c "exit 3"
$LASTEXITCODE        # 3
```

You must check it yourself right after the command:

```powershell
git pull
if ($LASTEXITCODE -ne 0) { throw "git pull failed with exit code $LASTEXITCODE" }
```

Two pitfalls: any later native command overwrites `$LASTEXITCODE`, so check straight away; and some programs use non-zero codes for success-with-information (`robocopy` returns 1 for "files copied" and treats anything of 8 or above as failure), so read the tool's documentation.

**PowerShell 7.4 and later** adds the preference variable `$PSNativeCommandUseErrorActionPreference`. When set to `$true`, a non-zero exit code from a native command is turned into a **non-terminating error** that obeys `$ErrorActionPreference`; with `$ErrorActionPreference = 'Stop'` it becomes a terminating one that `try`/`catch` can handle. It is off by default in 7.4 and not present in Windows PowerShell 5.1, where you must check `$LASTEXITCODE`. A script that must run on both should check `$LASTEXITCODE` explicitly.

### 4.6 Bugs that produce no error at all

Some of the worst failures raise nothing:

- **A typo in a variable name.** `$failedCout++` creates a new variable; `$failedCount` stays 0. PowerShell treats a variable that was never set as `$null` and carries on.
- **A property that does not exist.** `$svc.prot` on an object that has `Port` returns `$null`.
- **An empty pipeline.** `Get-ChildItem *.conf | ForEach-Object { ... }` where the files are `.cfg` runs the loop zero times and succeeds.

`Set-StrictMode -Version Latest` at the top of a script turns the first two into errors: reading a variable that has not been set, or a property that does not exist, throws. Strict mode does not catch the third; for that, **assert the expected count**: after the pipeline, check that you processed at least one item and `throw` if you expected some. Use `-Version Latest` in scripts you author; avoid it in a script that accepts input from sources with optional properties, or test those properties explicitly (`$obj.PSObject.Properties['x']`).

### 4.7 Debugging tools

- **VS Code debugger.** Open the script, click in the left margin to set a **breakpoint**, press F5. Execution stops at the line; you can step over (F10), into (F11) and out (Shift+F11), inspect variables in the Variables pane, add expressions to Watch, and read the Call Stack pane. A **conditional breakpoint** stops only when an expression is true (right-click the breakpoint).
- **`Set-PSBreakpoint`** sets breakpoints from the console or inside a script: by line (`-Line`), command (`-Command`) or variable access (`-Variable`, with `-Mode Write` to stop when a variable is assigned). With `-Action { ... }` it runs a script block and keeps going instead of pausing, which is a non-interactive "print this at that line".
- **`Wait-Debugger`** placed in code makes the script pause and enter the debugger when it reaches that line (in a console session; in the VS Code integrated console use a breakpoint).
- **`Write-Verbose` and `Write-Debug`** narrate what the script is doing; call with `-Verbose` or `-Debug` to see it. This is the cheapest debugging tool and works in production.
- **PSScriptAnalyzer** is a static analyser (a module installed from the PowerShell Gallery with `Install-Module PSScriptAnalyzer`). `Invoke-ScriptAnalyzer -Path .\script.ps1` reports rule violations such as `PSAvoidUsingWriteHost`, `PSAvoidUsingEmptyCatchBlock`, `PSUseDeclaredVarsMoreThanAssignments` and `PSUseApprovedVerbs`. It finds problems before the script runs; run it in your editor and in CI (lesson L13).

## 5. Architecture and working principles

### 5.1 How errors flow

The diagram shows the three starting points (terminating error, non-terminating error, native exit code) and where each can end up.

```mermaid
%% C07-D03 How errors flow through a PowerShell script
flowchart TD
    A["A command fails"] --> B{"Kind of failure"}
    B -->|"throw, .NET exception, binding error, ThrowTerminatingError"| T["Terminating error"]
    B -->|"cmdlet reports one item failed, Write-Error"| N["Non-terminating error"]
    B -->|"native program exits with a non-zero code"| X["Exit code stored in LASTEXITCODE"]
    N --> P{"ErrorAction or ErrorActionPreference"}
    P -->|"Stop"| T
    P -->|"Continue (default)"| C1["Printed, added to Error, script continues"]
    P -->|"SilentlyContinue"| C2["Added to Error, not printed, script continues"]
    P -->|"Ignore"| C3["Not recorded, script continues"]
    X --> Q{"Does the script check it?"}
    Q -->|"No, or only PowerShell 5.1 and 7.3 defaults"| C4["Failure is invisible, script continues"]
    Q -->|"Yes: if LASTEXITCODE is not 0, throw"| T
    Q -->|"PowerShell 7.4 and later with PSNativeCommandUseErrorActionPreference true"| N
    T --> D{"try and catch around it?"}
    D -->|"Yes, matching catch"| E["Catch block handles it or rethrows"]
    D -->|"No"| F["Script ends with an error and a non-zero exit code"]
    E --> G["Any finally blocks on the way out run"]
    F --> G
    classDef bad fill:#fecaca,stroke:#991b1b,color:#1c1917
    classDef good fill:#bbf7d0,stroke:#166534,color:#1c1917
    class C1,C2,C3,C4 bad
    class E good
```

*Figure C07-D03: how errors flow through a PowerShell script. Source: `diagrams/C07-D03_How_Errors_Flow_Through_A_PowerShell_Script.mmd`.*

1. A command fails in one of three ways: it raises a terminating error, it reports a non-terminating error for one item, or (for a native program) it exits with a non-zero code.
2. A non-terminating error is governed by `-ErrorAction` or `$ErrorActionPreference`. Only `Stop` converts it to a terminating error; the other values let the script continue, quietly or noisily.
3. A native exit code is invisible unless the script checks `$LASTEXITCODE` (and throws), or runs on PowerShell 7.4 or later with `$PSNativeCommandUseErrorActionPreference = $true`, which turns it into a non-terminating error that step 2 then controls.
4. A terminating error is caught by a matching `catch`, which handles or rethrows it, or it ends the script with a non-zero exit code. `finally` blocks run on the way out in both cases.
5. The red boxes are the "quiet success" outcomes this lesson trains you to eliminate.

**Alt text:** a flowchart from a failing command to three kinds of failure; non-terminating errors continue unless ErrorAction is Stop, native exit codes are invisible unless checked, and terminating errors reach a catch block or end the script, with finally blocks running in both cases.

### 5.2 Where to put the defensive settings

Place these at the top of every automation script:

```powershell
[CmdletBinding()]
param(...)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
```

`Stop` as the default means any unexpected failure ends the script at the failing line, with an error message and a non-zero exit code. Then **opt out narrowly**: where a failure is expected, use `-ErrorAction SilentlyContinue` on that one command and test the result. The exit code of the script matters for schedulers and CI: a script that ends by an uncaught terminating error exits with a non-zero code, which is what makes a pipeline job go red.

### 5.3 Handle, wrap or let it go

For each failure, choose one:

- **Handle** it, when you know how to recover (use a default, retry, skip this item). Log what you did.
- **Wrap** it, when you cannot recover but can add context: `throw "Cannot provision $name: $($_.Exception.Message)"`.
- **Let it go**, when nothing at this level can help: no `try` at all. The error propagates to a caller that can.

Never catch an error just to hide it. Catching and then doing nothing is indistinguishable from not noticing.

## 6. Real-world engineering examples

**Example 1: the green job that did nothing.** A nightly script copies reports with `Copy-Item` and then calls `robocopy` to mirror a folder. The share was unavailable; `Copy-Item` printed a red error (which nobody reads in a scheduled task log), `robocopy` returned 16, and the task ended with exit code 0. The fix is three lines: `$ErrorActionPreference = 'Stop'` at the top, and `if ($LASTEXITCODE -ge 8) { throw "robocopy failed: $LASTEXITCODE" }` after the call.

**Example 2: the counter that never counted.** A script processes 200 servers and is meant to exit non-zero if any fail. It increments `$failedCout`, a typo of `$failedCount`, so the check at the end always passes. `Set-StrictMode -Version Latest` would have thrown "The variable '$failedCout' cannot be retrieved" on the first failure, and PSScriptAnalyzer would likely have flagged a variable that is assigned but never read.

**Example 3: the empty report.** A reporting script filters log files with `*.log` but the application switched to `.txt`. The `foreach` loops zero times and the script emails an empty report every morning for three weeks. An assertion after the pipeline (`if ($files.Count -eq 0) { throw 'No log files found' }`) turns three weeks of silence into one failed run.

## 7. Technical demonstration

The outputs below come from Windows PowerShell 5.1 (build 5.1.26100). Behaviour that differs on PowerShell 7 is marked; PowerShell 7 was not available on the authoring machine, so those parts were **not run**.

### 7.1 Non-terminating versus terminating

```powershell
try { Get-Item C:\nope; 'still running' } catch { 'caught' }
```

```text
Get-Item : Cannot find path 'C:\nope' because it does not exist.
At line:1 char:7
    + CategoryInfo          : ObjectNotFound: (C:\nope:String) [Get-Item], ItemNotFoundException
    + FullyQualifiedErrorId : PathNotFound,Microsoft.PowerShell.Commands.GetItemCommand

still running
```

The error was printed, `catch` did not run, and the script continued. With `-ErrorAction Stop`:

```powershell
try { Get-Item C:\nope -ErrorAction Stop; 'still running' } catch { "caught: $($_.Exception.GetType().Name)" }
```

```text
caught: ItemNotFoundException
```

### 7.2 Looking inside an error record

```powershell
try { Get-Item C:\nope -ErrorAction Stop } catch {
    $e = $_
    $e.FullyQualifiedErrorId; $e.CategoryInfo.Category; $e.TargetObject; $e.InvocationInfo.MyCommand.Name; $e.Exception.Message
}
```

```text
PathNotFound,Microsoft.PowerShell.Commands.GetItemCommand
ObjectNotFound
C:\nope
Get-Item
Cannot find path 'C:\nope' because it does not exist.
```

`$Error` and `-ErrorVariable` collect errors without catching them:

```powershell
$Error.Clear()
Get-Item C:\nope1 -ErrorAction SilentlyContinue
Get-Item C:\nope2 -ErrorAction SilentlyContinue
$Error.Count; $Error[0].TargetObject
```

```text
2
C:\nope2
```

`$Error[0]` is the newest error. `-ErrorAction Ignore`, by contrast, leaves `$Error.Count` at 0.

### 7.3 Typed catch and finally

```powershell
foreach ($p in 'C:\nope\a.txt', "$env:windir", 'bad|path?') {
    try { Get-Content -LiteralPath $p -ErrorAction Stop | Out-Null; "ok $p" }
    catch [System.Management.Automation.ItemNotFoundException] { "not found: $p" }
    catch [System.UnauthorizedAccessException]                  { "denied: $p" }
    catch                                                       { "other ($($_.Exception.GetType().Name)): $p" }
    finally                                                     { "finally for $p" }
}
```

```text
not found: C:\nope\a.txt
finally for C:\nope\a.txt
denied: C:\WINDOWS
finally for C:\WINDOWS
other (ArgumentException): bad|path?
finally for bad|path?
```

Three different failures reach three different handlers (reading a directory as if it were a file is reported as access denied in Windows PowerShell 5.1), and `finally` runs every time.

### 7.4 `throw`, `Write-Error` and `ThrowTerminatingError`

```powershell
function A { throw 'boom' }
function B { [CmdletBinding()] param() Write-Error 'soft'; 'B continues' }
try { A } catch { "A: $_" }
try { B; 'after B' } catch { "B caught: $_" }
try { B -ErrorAction Stop; 'after B' } catch { "B stop caught: $_" }
```

```text
A: boom
B : soft
    + CategoryInfo          : NotSpecified: (:) [Write-Error], WriteErrorException
B continues
after B
B stop caught: soft
```

`throw` is always terminating. `Write-Error` is not: `B` printed its error, kept running and the `catch` never fired, until the caller added `-ErrorAction Stop`.

### 7.5 Native commands

```powershell
cmd /c "exit 3"
"LASTEXITCODE=$LASTEXITCODE"
try { cmd /c "exit 3"; 'try continued' } catch { 'caught' }
```

```text
LASTEXITCODE=3
try continued
```

The non-zero exit did not raise anything: `try` ran to the end and `catch` stayed silent. On **PowerShell 7.4 or later**, with `$PSNativeCommandUseErrorActionPreference = $true` and `$ErrorActionPreference = 'Stop'`, the same call would raise a terminating error; that was not run here.

### 7.6 Strict mode finds the typo

```powershell
$name = 'ops'
"typo: [$nam]"
Set-StrictMode -Version Latest
"typo: [$nam]"
```

```text
typo: []
The variable '$nam' cannot be retrieved because it has not been set.
```

Without strict mode the typo silently yields an empty string. Strict mode also reports a mistyped property (`$o.Prot` on an object that has `Port`: "The property 'Prot' cannot be found on this object. Verify that the property exists.") and an increment of an unset variable (`$cnt++`: "The variable '$cnt' cannot be retrieved because it has not been set."). Turn it off again for the session with `Set-StrictMode -Off`.

### 7.7 A non-interactive breakpoint

```powershell
Set-Content dbgdemo.ps1 "`$total = 0`nforeach (`$n in 1..3) {`n    `$total += `$n`n}`n'total=' + `$total"
$bp = Set-PSBreakpoint -Script .\dbgdemo.ps1 -Line 3 -Action { Write-Host "  bp hit: n=$n total=$total" }
.\dbgdemo.ps1
```

```text
  bp hit: n=1 total=0
  bp hit: n=2 total=1
  bp hit: n=3 total=3
total=6
```

With `-Action`, the breakpoint runs a script block each time line 3 executes and lets the script continue. Without `-Action`, the script pauses at the line and drops you into the debugger prompt, where `s` steps, `v` lists, `c` continues and `q` quits. Remove breakpoints with `Get-PSBreakpoint | Remove-PSBreakpoint`.

### 7.8 The broken lab script, in action

The lab's `Provision-Brewbase.ps1` is given three services, one with a missing template (`payments`) and one whose template has an unknown token (`{{TIER}}` in `web`). Run as a child process so the exit code can be read:

```text
OK   orders-api
validate: unreplaced token in demo\out\web.cfg
OK   web
Copy-Item : Cannot find path '...\demo\templates\payments.tmpl' because it does not exist.
...
Provisioning complete.
exit code: 0
```

The output contains three problems and one lie: `web` was reported OK although the validator printed a complaint, the red Copy-Item error is scrolled past, `summary.txt` is 0 bytes, and the script says "Provisioning complete." and exits 0. After the fixes (section 8), the same input produces:

```text
OK   orders-api
validate: unreplaced token in demo\out\web.cfg
WARNING: FAILED web: validator exited with code 3 for demo\out\web.cfg
WARNING: FAILED payments: Cannot find path 'demo\templates\payments.tmpl' because it does not exist.
Provisioning failed for: web, payments
exit=1
```

and `summary.txt` contains only `orders-api`.

### 7.9 Static analysis and the VS Code debugger

PSScriptAnalyzer and the VS Code debugger are interactive tools; neither was run for this lesson (PSScriptAnalyzer is not installed on the authoring machine, and the debugger needs a GUI). Their use is described in sections 4.7 and 8. Install the analyser with `Install-Module PSScriptAnalyzer -Scope CurrentUser`, which needs access to the PowerShell Gallery.

## 8. Hands-on lab

**C07-LAB08: The provisioning script says "done" but nothing happened** (local, free, troubleshooting scenario, about 90 minutes). The lab folder is `labs/LAB08_The_Provisioning_Script_Says_Done_But_Nothing_Happened/`.

`setup.ps1` installs a broken `Provision-Brewbase.ps1` that renders one config file per service from a template. It fails silently in four places, matching the syllabus:

1. a **swallowed non-terminating error** (`Copy-Item` fails inside a `try` that never catches it);
2. an **ignored native exit code** (`validate.cmd` exits 3 for a file with an unreplaced token, and the script never looks);
3. a **typo in a variable name** (a failure counter incremented under a misspelled name, so the final `exit 1` never happens);
4. an **empty pipeline** (the summary step filters `*.conf` but the files are `*.cfg`, so the summary is empty and nothing notices).

You find each one by running the script on prepared inputs, using the debugger or `Set-PSBreakpoint`, `Set-StrictMode`, and (if installed) PSScriptAnalyzer. You fix the script and prove it with `check.ps1`, a set of **failure-injection tests**: it builds scenarios (a good config, a missing template, an unknown token, an empty service list), runs your script as a child process and checks exit codes, messages and the summary file. `check.ps1` **fails after `setup.ps1`** and passes after your fixes or after `solution.ps1`.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `catch` never runs although a red error appeared | The error was non-terminating | Add `-ErrorAction Stop` on that command or set `$ErrorActionPreference = 'Stop'` |
| A script "succeeds" although `git` or `robocopy` failed | Native exit code not checked | `if ($LASTEXITCODE -ne 0) { throw ... }` right after the command (mind `robocopy`'s codes) |
| `$LASTEXITCODE` is not what you expected | A later native command overwrote it, or you read it in a different scope | Check immediately after the command that matters |
| `$ErrorActionPreference = 'Stop'` did not stop a native command failure | Preference does not apply to exit codes (before 7.4 with the new variable) | Check `$LASTEXITCODE`, or on 7.4+ set `$PSNativeCommandUseErrorActionPreference = $true` |
| Script runs but a value is always empty | Misspelled variable or property | `Set-StrictMode -Version Latest` |
| `$PSScriptRoot` is empty in a `param()` default | In Windows PowerShell 5.1 it is not available in default values of a script with `[CmdletBinding()]` (seen in this lab) | Assign the default inside the body |
| Parse error "':' was not followed by a valid variable name character" | `"$name: text"` is read as a drive-qualified variable | Write `"${name}: text"` or `"$($name): text"` |
| An empty `catch {}` block hides a real failure | Swallowed error | Rethrow, or at least `Write-Warning` and record the failure |
| StrictMode breaks a script that reads optional JSON properties | Missing properties now throw | Test with `$obj.PSObject.Properties['name']` before reading |
| Breakpoint never hits | Script path changed, or the line is a comment or blank | Re-set with `Get-PSBreakpoint`; choose an executable line |

Debugging approach: reproduce with the smallest input, turn on `Set-StrictMode -Version Latest` and `$ErrorActionPreference = 'Stop'`, and run again. If it now fails, the message points at the line. If not, put `Write-Verbose` or a breakpoint at the last place you are sure about the state and move forward.

## 10. Best practices

- Start scripts with `Set-StrictMode -Version Latest` and `$ErrorActionPreference = 'Stop'`.
- Use `-ErrorAction SilentlyContinue` only on one command, with a deliberate follow-up check.
- Check `$LASTEXITCODE` after every native command whose failure matters, immediately.
- Catch specific exception types first; rethrow or wrap rather than swallow.
- Keep `try` blocks small, and use `finally` for cleanup.
- Write error messages that say what, where and what to do next.
- Count what you processed and assert that it is not zero when zero would be wrong.
- Finish with a clear exit: the script should either complete and exit 0, or throw and exit non-zero.
- Run PSScriptAnalyzer in the editor and in CI.

## 11. Knowledge check

1. What is the difference between a terminating and a non-terminating error? Name one way to raise each.
2. Why does this `catch` block never run, and how do you fix it?
   ```powershell
   try { Copy-Item C:\missing.txt C:\backup\ } catch { Write-Warning 'copy failed' }
   ```
3. A script runs `robocopy` and then the job ends with exit code 0 even though the share was unreachable. What do you check, and what is special about `robocopy`'s exit codes?
4. What does `$PSNativeCommandUseErrorActionPreference = $true` do, in which versions is it available, and what must you do on versions that lack it?
5. Scenario: a script ends with `if ($failedCount -gt 0) { exit 1 }` but never exits 1, even though servers failed. Searching the code you find `$failedCout++` in the `catch` block. Explain the bug and name two tools that would have caught it.
6. Practical: write a `try`/`catch`/`finally` that reads `config.json`, returns defaults if the file is missing, throws a clear message if the JSON is invalid, and always writes a verbose message saying the config step finished.
7. What are the roles of `$Error`, `-ErrorVariable` and `$_` inside a `catch`? When would you use `-ErrorVariable`?
8. How do you stop at line 20 of a script and inspect `$total` without VS Code? Name two ways.

Answers are in `exercises/L08_answers.md`.

## 12. Practical assignment

Write `Copy-Reports.ps1` twice: first the weak version, then a hardened one. The script reads `servers.csv` (columns `Name`, `Source`; `Source` is a folder path standing in for a remote share), copies `report.txt` from each `Source` to `reports\<Name>.txt`, then runs `cmd /c "type reports\<Name>.txt >nul"` as a stand-in native check, and prints "All reports collected."

Your hardened version must:

- start with strict mode and `$ErrorActionPreference = 'Stop'`;
- handle each server in its own `try`/`catch`, recording failures in a list and continuing with the next server;
- check `$LASTEXITCODE` after the native command;
- fail the run (non-zero exit) at the end if any server failed, with a message that lists the failed servers;
- assert that `servers.csv` contained at least one row;
- never print "All reports collected." unless every server succeeded.

**Acceptance criteria:** with two servers where one source folder does not exist, the script collects the good one, reports the failed one by name, exits non-zero and does not print the success message; with an empty CSV it exits non-zero with a clear message; with all good servers it exits 0. Hints in `exercises/L08_hints.md`; solution in `exercises/L08_solution.md`.

## 13. Lesson summary

- Non-terminating errors let a script continue; terminating errors stop it. `-ErrorAction Stop` or `$ErrorActionPreference = 'Stop'` converts the first into the second.
- `try`/`catch`/`finally` handles terminating errors; typed catches pick by exception type; `finally` always runs. Rethrow or wrap, do not swallow.
- Native programs report failure through `$LASTEXITCODE`, which you must check. PowerShell 7.4 adds `$PSNativeCommandUseErrorActionPreference`.
- Quiet failures (typos, missing properties, empty pipelines) are caught by `Set-StrictMode -Version Latest` and by asserting counts.
- Debug with breakpoints (VS Code, `Set-PSBreakpoint`), `Write-Verbose`, and static analysis with PSScriptAnalyzer.
- A script should end in exactly one of two ways: success with exit 0, or a visible error with non-zero.

## 14. Further learning

All optional.

- **PowerShell documentation** (Microsoft): see about_Try_Catch_Finally, about_Preference_Variables, about_Automatic_Variables, about_Debuggers and about_Redirection. https://learn.microsoft.com/en-us/powershell/
- **PowerShell 101** (Microsoft, Mike F. Robbins): a free online book that includes a chapter on error handling. https://learn.microsoft.com/en-us/powershell/scripting/learn/ps101/00-introduction
