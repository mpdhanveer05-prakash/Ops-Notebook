---
id: C07-L06
course: C07
module: C07-M2
title: Functions and scripts
level: beginner
type: hands-on
estimated_minutes: 120
prerequisites: [C07-L05]
environment: local
cost: "Free. No accounts and no paid services."
tools: ["Windows PowerShell 5.1 or PowerShell 7 (the lab runs on both)", "A text editor (Visual Studio Code with the PowerShell extension recommended)"]
diagrams: []
labs: [C07-LAB06]
deprecations: []
status: draft
last_reviewed: 2026-11-16
validated_on: null
---

# Functions and scripts

## 1. Lesson introduction

Every operations engineer has a one-liner that lives in a text file called `notes.txt`. It checks whether the Brewbase endpoints respond, it works on the day you wrote it, and six months later nobody, including you, knows which parts to edit. A colleague asks for it, you paste it into chat, they change two paths, and now there are two versions.

The cure is the **function** and the **script file**. A function gives a name to a piece of logic and says what it needs (parameters) and what it gives back (output). A script file stores that logic on disk so anyone can run it, with help text that explains how. This lesson is where PowerShell stops being a command line you type into and becomes a language you build tools with.

You will also meet the feature that surprises almost every newcomer: in PowerShell, a function's output is **everything it does not capture**, not only what follows `return`. Understanding that one rule prevents the most common class of "my function returns garbage" bugs. You will learn the six output streams so that messages for people stay separate from data for other scripts, add comment-based help so `Get-Help` works for your own code, and use splatting to keep long command lines readable.

**The problem this lesson solves:** one-liners are not reusable or shareable. Functions and scripts with parameters, clean output and help turn them into tools a team can trust.

## 2. Prerequisites

- [C07-L05](L05_Control_Flow_And_Iteration.md): `if`, `switch`, `foreach`, `ForEach-Object` and loops. You will use all of them inside functions.
- C07-L04: variables, types, hashtables and arrays. Splatting uses a hashtable.
- A PowerShell prompt. Everything in sections 7 and 8 works in Windows PowerShell 5.1 and in PowerShell 7; where a feature is PowerShell 7 only, the text says so.

**Self-check:** can you answer these without looking? (1) What does `$x = Get-Date` store? (2) How do you get the first element of an array? (3) What does `@{ a = 1 }` create?

## 3. Learning objectives

By the end of this lesson you can:

1. Write functions and script files with `param()` blocks, default values, typed parameters and switch parameters.
2. Explain PowerShell output semantics (everything not captured is output) and choose the right output stream for data, progress notes, warnings and errors.
3. Add comment-based help so `Get-Help` works for your functions and scripts.
4. Use splatting with hashtables to make long command lines readable and to build parameter sets dynamically.

## 4. Conceptual explanation

### 4.1 Function versus script

A **function** is a named block of code held in memory for the current session. A **script** is a file with the extension `.ps1`; running it executes the file's contents once, in a new child scope. Nearly everything you can write in a function you can also put at the top level of a script, and a script with a `param()` block behaves like a function whose name is the file name.

```powershell
function Get-Greeting {
    param([string]$Name = 'world')
    "hello $Name"
}
Get-Greeting -Name Ana
```

PowerShell names functions with an approved **verb-noun** pair (`Get-Greeting`, `Test-Port`, `Restart-Service`). The verb comes from a published list; `Get-Verb` prints it. A verb outside the list works but triggers a warning when you export the function from a module, and it makes tools harder to discover. Use a singular noun, and prefix a noun with your project name (`Get-BrewbaseOrder`) so it cannot collide with a built-in.

### 4.2 Parameters

The `param()` block declares what the caller can supply. Each parameter can have a **type**, a **default value** and, later, attributes (lesson L07).

```powershell
function Get-Greeting {
    param(
        [string]$Name = 'world',
        [int]$Times = 1,
        [switch]$Loud
    )
    $text = "hello $Name"
    if ($Loud) { $text = $text.ToUpper() }
    1..$Times | ForEach-Object { $text }
}
```

- A **typed** parameter converts the argument or fails immediately. `-Times abc` does not run the function; PowerShell reports that it cannot convert `abc` to `System.Int32`. Early failure is good: the error names the parameter, not a line deep inside your code.
- A **default value** applies when the caller omits the parameter. Defaults are evaluated each call, so `[datetime]$When = (Get-Date)` is fresh every time.
- A **switch parameter** is a flag with no value. Present means `$true`, absent means `$false`. The caller writes `-Loud`, not `-Loud $true`. Never give a switch a default of `$true`; a flag that cannot be turned off is confusing.
- **Positional binding**: when the caller omits names, arguments bind left to right (`Get-Greeting Bo`). This is convenient at the prompt and risky in scripts, so scripts should name their parameters.

### 4.3 Output semantics: the rule that surprises everyone

In many languages a function sends one value back with `return`. In PowerShell, **every expression whose result is not assigned, piped or redirected becomes output**, and the function's output is the collection of all of them in order. `return` is only an early exit that also emits its value.

```powershell
function Get-Thing { 'one'; 2; return 3; 'never' }
$r = Get-Thing
$r.Count          # 3: 'one', 2 and 3. The line after return never runs.
```

This design is what makes the pipeline work: each function streams its output objects to the next command, and one function can emit zero, one or many objects. It also creates the classic bug, **leaked output**. Many .NET methods return a value you did not ask for, and if you do not capture it, it joins your function's output.

```powershell
function Add-Leak {
    $list = New-Object System.Collections.ArrayList
    $list.Add('a')      # ArrayList.Add returns the new index, 0, and it leaks
    $list.Add('b')      # leaks 1
    $list
}
```

Calling `Add-Leak` yields four values (`0`, `1`, `a`, `b`), not two. The fix is to discard what you do not want: `[void]$list.Add('a')`, `$null = $list.Add('a')` or `$list.Add('a') | Out-Null`. Of the three, `$null =` and `[void]` are fast; `Out-Null` goes through the pipeline and is much slower inside a large loop.

A second consequence: a function that emits one array element returns that element, not an array. PowerShell **unrolls** collections as it sends them down the pipeline. If the caller needs an array regardless, wrap the call in `@( )`: `$items = @(Get-Things)`. A function that emits nothing returns nothing (not an empty array, but `$null` when assigned).

### 4.4 The six streams

Output that is data and output that is a message for a human must travel on different channels, otherwise a script cannot return objects and also say "working on it". PowerShell has six streams.

| # | Stream | Cmdlet | Shown by default | Use it for |
|---|---|---|---|---|
| 1 | Success (output) | `Write-Output`, or just an expression | yes | the data your function produces |
| 2 | Error | `Write-Error`, `throw` | yes | something failed |
| 3 | Warning | `Write-Warning` | yes | the caller should know, but work continued |
| 4 | Verbose | `Write-Verbose` | no, `-Verbose` shows it | step-by-step narration for troubleshooting |
| 5 | Debug | `Write-Debug` | no, `-Debug` shows it | developer detail, and pauses for input |
| 6 | Information | `Write-Information` | no, unless `-InformationAction Continue` | structured messages that can be captured |

You can redirect a stream by number: `2>&1` merges errors into the success stream, `3>$null` hides warnings, `*>&1` merges all six. **Only stream 1 is data.** If a caller does `$result = Get-Thing`, they capture the success stream and nothing else, while warnings and verbose text still reach the screen.

### 4.5 Write-Host is for display only

`Write-Host` writes straight to the console host. Since Windows PowerShell 5.0 it also writes to the information stream (6) with a `PSHost` tag, but it never becomes part of the function's return value. Run it and capture the result:

```powershell
function Say-Host { Write-Host 'hello' }
$x = Say-Host      # prints hello; $x stays empty
```

Use `Write-Host` for interactive scripts that really are display programs (a menu, a coloured banner). For anything another script might call, prefer `Write-Verbose` for narration, `Write-Warning` for cautions and `Write-Output` (or a bare expression) for data. This keeps your function composable.

### 4.6 Comment-based help

Put a specially formatted comment block at the top of the function or script and `Get-Help` will display it exactly like help for built-in commands. The common keywords are `.SYNOPSIS`, `.DESCRIPTION`, `.PARAMETER <name>`, `.EXAMPLE` and `.NOTES`. Each keyword must start its own line inside a `<# ... #>` block; they are not recognised when squeezed onto one line.

```powershell
<#
.SYNOPSIS
Returns a greeting.
.PARAMETER Name
Who to greet.
.EXAMPLE
Get-Greeting -Name Ana
#>
```

Help is the single cheapest quality feature you can add. The person who runs `Get-Help .\Get-EndpointStatus.ps1 -Examples` in six months is usually you.

### 4.7 Splatting

When a command takes many parameters, one long line is unreadable. A **hashtable** whose keys are parameter names and values are arguments can be passed with `@` instead of `$` in front of its name:

```powershell
$params = @{
    Path        = 'C:\Windows'
    Filter      = 'notepad.exe'
    ErrorAction = 'SilentlyContinue'
}
Get-ChildItem @params
```

Splatting does three useful things: it makes calls readable, it lets you build the argument set conditionally (`if ($Recurse) { $params.Recurse = $true }`), and it lets you pass the same options to several commands. Splat an array to pass positional arguments, and `@PSBoundParameters` to forward whatever your function received to another command.

### 4.8 Scripts: `$PSScriptRoot`, dot-sourcing and running

When a script runs, `$PSScriptRoot` holds the directory of that script file, independent of the caller's current directory. Use it to find files that ship with the script (`Join-Path $PSScriptRoot 'config.json'`) rather than relying on the working directory.

There are two ways to execute a `.ps1` that defines functions:

- **Run it** (`.\lib.ps1` or `& .\lib.ps1`). The file runs in its own scope; when it ends, its functions and variables vanish.
- **Dot-source it** (`. .\lib.ps1`: a dot, a space, then the path). The file runs in your current scope and the functions it defines stay available.

Dot-sourcing is how you load a library of functions into a session or into another script. Modules (lesson L12) are the better long-term answer, but dot-sourcing is the foundation.

## 5. Architecture and working principles

### 5.1 How PowerShell binds and runs a function call

When you call `Get-Greeting -Name Ana -Loud`, PowerShell does the following in order:

1. **Command discovery** finds `Get-Greeting`. Aliases come first, then functions, cmdlets, and external programs and scripts found on `$env:PATH`.
2. **Parameter binding** matches each argument to a parameter by name, then by position, converting types as needed. A conversion failure stops the call before any of your code runs.
3. **Default values** are evaluated for parameters the caller omitted.
4. The function body runs. Each statement that produces a value writes it to the success stream; other streams are written by their own cmdlets.
5. Output flows to the caller object by object. If a pipeline follows, the next command receives each object as soon as it is emitted.

The practical consequence is that a function should do one job and emit objects. Formatting (`Format-Table`, `Out-String`, `Write-Host`) belongs to the last step, chosen by the person at the prompt, never inside the function. A function that emits formatted text cannot be sorted, filtered or exported; a function that emits objects can be all three.

### 5.2 Scope in one page

Each function and script gets its own **scope**. Reading a variable looks outward from the current scope to the parent scopes; assigning creates or changes a variable in the current scope only. That means `$count++` inside a function that only reads `$count` from the caller creates a new local variable and leaves the caller's untouched. The scope modifiers `$script:` and `$global:` change this, but prefer passing values in through parameters and out through output. A function that depends on a global variable cannot be tested or reused without setting up that global first.

### 5.3 Design rules that follow from this

- **Parameters in, objects out.** Input arrives through `param()`; results leave through the success stream as objects with named properties.
- **Narration goes to Verbose.** `Write-Verbose` costs nothing when `-Verbose` is not used, and the caller chooses.
- **Fail early.** Use typed parameters and, from L07, validation attributes, so wrong input fails at the front door.
- **Name things like the built-ins.** Verb-noun, singular noun, project prefix.

## 6. Real-world engineering examples

**Example 1: the shared health check.** The Brewbase platform team keeps a one-liner that pings the `web`, `orders-api` and `payments` health endpoints. After a release, three engineers each run slightly different copies and report different results because one forgot the `-TimeoutSec`. Turning it into `Get-EndpointStatus.ps1` with a default timeout and a documented `-SlowMs` threshold means everyone runs the same check, and the output objects can be fed to a report or a ticket.

**Example 2: the script that returned a number nobody expected.** An engineer writes `Add-ServerToList` that appends to an `ArrayList` and returns the list. A caller sees `0 1 2 name1 name2 name3` and assumes the function is buggy. The cause is the leaked `Add` return value. The fix (`[void]`) is one token, but finding it takes an hour if you have never met output semantics. This is why the lesson teaches the rule before anything else.

**Example 3: a support script that is also a library.** An on-call team keeps `Brewbase-Tools.ps1` with eight small functions. Engineers dot-source it at the start of an incident (`. .\Brewbase-Tools.ps1`) and then call individual functions. Later the team converts the file into a module (L12) with almost no change to the functions, because each one already took parameters and returned objects.

## 7. Technical demonstration

All output below was produced in Windows PowerShell 5.1 (build 5.1.26100) on Windows 11. The same commands work in PowerShell 7 except where noted.

### 7.1 Output semantics

```powershell
function Get-Thing { 'one'; 2; return 3; 'never' }
$r = Get-Thing
$r.Count
$r | ForEach-Object { $_.GetType().Name }
```

Expected output:

```text
3
String
Int32
Int32
```

The string `'never'` is not in the result because `return 3` exits the function. Now the leaked-output bug and its fix:

```powershell
function Add-Leak {
    $list = New-Object System.Collections.ArrayList
    $list.Add('a'); $list.Add('b'); $list
}
function Add-Fixed {
    $list = New-Object System.Collections.ArrayList
    [void]$list.Add('a'); $null = $list.Add('b'); $list
}
(Add-Leak  | Measure-Object).Count
(Add-Fixed | Measure-Object).Count
```

```text
4
2
```

### 7.2 Streams are separate channels

```powershell
function Show-Streams {
    [CmdletBinding()] param()
    Write-Output 'out'
    Write-Warning 'warn'
    Write-Verbose 'verb'
    Write-Information 'info' -InformationAction Continue
    Write-Error 'err'
}
Show-Streams -Verbose 2>&1 3>&1 4>&1 6>&1 |
    ForEach-Object { '{0,-18} {1}' -f $_.GetType().Name, $_ }
```

```text
String             out
WarningRecord      warn
VerboseRecord      verb
InformationRecord  info
ErrorRecord        err
```

Redirecting streams 2, 3, 4 and 6 into stream 1 lets one pipeline see every kind of message, and each keeps its own object type. That is how test frameworks and logging wrappers capture what a script said without parsing text. `[CmdletBinding()]` is what makes `-Verbose` available; lesson L07 explains it fully.

### 7.3 `Write-Host` is not output

```powershell
function Say-Host { Write-Host 'hello' }
$x = Say-Host
"captured: [$x]"
```

```text
hello
captured: []
```

`hello` reached the screen, but `$x` is empty.

### 7.4 Parameters, types and defaults

```powershell
function Get-Greeting {
    param([string]$Name = 'world', [int]$Times = 1, [switch]$Loud)
    $s = "hello $Name"
    if ($Loud) { $s = $s.ToUpper() }
    1..$Times | ForEach-Object { $s }
}
Get-Greeting
Get-Greeting -Name Ana -Times 2 -Loud
Get-Greeting -Times abc
```

```text
hello world
HELLO ANA
HELLO ANA
Get-Greeting : Cannot process argument transformation on parameter 'Times'. Cannot convert value "abc" to type
"System.Int32". Error: "Input string was not in a correct format."
```

The third call fails at parameter binding, before the function body runs.

### 7.5 Dot-sourcing versus running

```powershell
Set-Content lib.ps1 'function Get-Answer { 42 }'
& .\lib.ps1;  [bool](Get-Command Get-Answer -ErrorAction SilentlyContinue)
. .\lib.ps1;  [bool](Get-Command Get-Answer -ErrorAction SilentlyContinue)
Get-Answer
```

```text
False
True
42
```

Running the file defined the function in a child scope that disappeared afterwards. Dot-sourcing defined it in the current scope, where it stays.

### 7.6 Comment-based help only works when the keywords start a line

A single-line help comment is a common first attempt:

```powershell
function Get-Demo { <# .SYNOPSIS Demo. .EXAMPLE Get-Demo #> param($Name) }
Get-Help Get-Demo -Examples
```

```text
NAME
    Get-Demo

ALIASES
    None

REMARKS
    None
```

`Get-Help` found no help at all. Put each keyword on its own line, as in the lab script, and the examples appear.

### 7.7 Splatting

```powershell
$p = @{ Path = $env:windir; Filter = 'notepad.exe'; ErrorAction = 'SilentlyContinue' }
Get-ChildItem @p | Select-Object -ExpandProperty Name
```

```text
notepad.exe
```

### 7.8 A function returns arrays differently from one object

```powershell
function Get-Empty { @() }
$e = Get-Empty
$null -eq $e
(@(Get-Empty)).Count
```

```text
True
0
```

An empty array emitted by a function disappears in the pipeline, so `$e` is `$null`. Wrapping the call in `@()` guarantees an array (count 0) even when nothing comes back.

## 8. Hands-on lab

**C07-LAB06: From one-liner to a reusable script** (local, free, about 60 minutes). The lab folder is `labs/LAB06_From_One_Liner_To_A_Reusable_Script/`.

Setup creates a lab folder, `endpoints.csv` with five endpoints and a small local web server on `127.0.0.1`. The endpoints answer 200 quickly, 200 slowly, 404, 503, and one refuses connections. You receive the one-liner (`oneliner.ps1`) that works but prints strings. You write `Get-EndpointStatus.ps1` with:

- a `param()` block: mandatory `-Path`, `-TimeoutSec` default 5, `-SlowMs` default 500 and a `-FailedOnly` switch;
- objects with `Name`, `Url`, `StatusCode`, `ElapsedMs` and `State` (Healthy, Slow or Failed);
- `Write-Verbose` narration;
- comment-based help with a synopsis, every parameter and at least two examples.

`check.ps1` (plain PowerShell, no extra modules) runs your script and prints one `PASS` or `FAIL` line per check. Read the lab README for the steps, the troubleshooting table and cleanup.

Because the lab scripts are PowerShell rather than Bash, this lab is packaged as `automation: partial`; see `lab.yaml` for the reason.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| The function returns extra numbers or `True`/`False` | A method such as `ArrayList.Add` or `HashSet.Add` leaked its return value | Prefix with `[void]` or assign to `$null` |
| `Get-Help` shows only the name and "REMARKS None" | Help keywords on one line, or the block is not at the top of the function or script | Put each keyword on its own line; keep the block as the first thing or directly above `function` |
| The function's variables are missing after you ran the script | You ran the file instead of dot-sourcing it | Use `. .\file.ps1` |
| `$result` is a single object, not an array, when one item comes back | Pipeline unrolling | Wrap the call: `@(Get-Things)` |
| The script cannot find its data file when run from another folder | Used a relative path (current directory) | Use `Join-Path $PSScriptRoot 'file'` |
| `-Verbose` is not accepted by the function | Plain `param()` without `[CmdletBinding()]` | Add `[CmdletBinding()]` above `param()` (L07 covers it) |
| A script's output contains colours and padding when piped to a file | It used `Write-Host` or `Format-Table` inside | Emit objects; format at the prompt |
| The script is blocked: "running scripts is disabled on this system" | Execution policy on Windows blocks local scripts | See L19; for your own session `Set-ExecutionPolicy -Scope CurrentUser RemoteSigned`. The lab scripts are started with `-ExecutionPolicy Bypass` for that process only |

Debugging approach: when a function's output looks wrong, assign each suspect line to a variable and print its type, or run the function and pipe the result to `Get-Member`. The first extra object is almost always the leak.

## 10. Best practices

- Write functions that take parameters and emit objects; keep formatting out of them.
- Use approved verbs, singular nouns and a project prefix.
- Type your parameters and give sensible defaults; use switches for flags.
- Narrate with `Write-Verbose`, warn with `Write-Warning`, and reserve `Write-Host` for display-only scripts.
- Add comment-based help with at least one working example for every function you share.
- Prefer `$PSScriptRoot` over relative paths in scripts.
- Use splatting once a command has more than three or four parameters.
- Do not rely on globals; pass data through parameters.

## 11. Knowledge check

1. What does this function return, and how many objects?
   ```powershell
   function Test-It { 'a'; 'b'; return 'c'; 'd' }
   ```
   a) one object, `c`  b) three objects  c) four objects  d) nothing, because `return` must come first
2. Which line leaks output from a function, and how do you fix it?
   ```powershell
   $set = New-Object System.Collections.Generic.HashSet[string]
   $set.Add('x')
   ```
3. Which stream should a function use to narrate its steps so that callers can switch the messages on and off, and how do they switch them on?
4. A teammate's function calls `Write-Host $result` at the end. A script that calls it with `$value = Get-Result` gets nothing. Explain why and give the fix.
5. Scenario: your script `Check-Disk.ps1` reads `thresholds.json` from the same folder. It works when you run it from that folder but fails from the scheduler. What is the cause and the fix?
6. Practical: write a call to `Get-ChildItem` using a splatted hashtable that searches `C:\Windows` for `*.log` files recursively and ignores errors.
7. Explain the difference between `.\lib.ps1` and `. .\lib.ps1` and when you would use each.
8. Why should a switch parameter never default to `$true`?

Answers are in `exercises/L06_answers.md`.

## 12. Practical assignment

Write `Get-DiskReport.ps1` for the Brewbase operations team:

- `-Path` (mandatory, a folder), `-Top` (integer, default 5) and `-IncludeHidden` (switch).
- It returns the `Top` largest files under `Path` as objects with `Name`, `FullPath`, `SizeMB` (rounded to 2 decimals) and `LastWrite`, sorted by size descending.
- It narrates with `Write-Verbose`, warns with `Write-Warning` (not `Write-Host`) when `Path` contains no files, and returns nothing in that case.
- It has comment-based help with a synopsis, description, every parameter documented and two examples.
- It must not leak any extra output; `(.\Get-DiskReport.ps1 -Path . | Measure-Object).Count` must not exceed `Top`.

**Acceptance criteria:** objects not text; `Get-Help` shows two examples; `-Verbose` shows narration; `-Top 3` returns at most three objects; calling with an empty folder prints a warning and returns nothing. Hints are in `exercises/L06_hints.md` and a reference solution in `exercises/L06_solution.md`.

## 13. Lesson summary

- A function is a named, reusable block; a script is the same thing stored in a file. Both take parameters through `param()`.
- Everything not captured becomes output, so capture or discard what you do not want to return, especially .NET method results.
- Six streams separate data (success) from messages (error, warning, verbose, debug, information). `Write-Host` is display only.
- Comment-based help makes `Get-Help` work for your code; keywords must start their own lines.
- Splatting passes a hashtable of parameters with `@name`.
- Run a script to execute it once; dot-source it to load its functions into the current scope. `$PSScriptRoot` finds files next to the script.

## 14. Further learning

All optional.

- **PowerShell documentation** (Microsoft): the about_Functions, about_Output_Streams, about_Splatting and about_Comment_Based_Help topics cover this lesson in reference form. https://learn.microsoft.com/en-us/powershell/
- **PowerShell 101** (Microsoft, Mike F. Robbins): a free online book with chapters on scripting and functions. https://learn.microsoft.com/en-us/powershell/scripting/learn/ps101/00-introduction
