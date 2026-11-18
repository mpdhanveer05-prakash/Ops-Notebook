---
id: C07-L07
course: C07
module: C07-M2
title: Advanced functions
level: intermediate
type: hands-on
estimated_minutes: 150
prerequisites: [C07-L06]
environment: local-containers
cost: "Free. No accounts and no paid services."
tools: ["Windows PowerShell 5.1 or PowerShell 7", "Docker Compose v2 for the real Brewbase orders-api (optional: the lab ships a local mock so it runs without Docker)"]
diagrams: []
labs: [C07-LAB07]
deprecations: []
status: draft
last_reviewed: 2026-11-16
validated_on: null
---

# Advanced functions

## 1. Lesson introduction

You wrote a script last lesson that checks endpoints and returns objects. Now the platform team wants it to behave like the tools they already trust. They want to type `'orders-api','payments' | Test-BrewbaseHealth` and get one result per service; they want `-Verbose` to work without any code from you; they want a typo such as `-TimeoutSec 9999` to be refused with a clear message, and they want a function that restarts a service to have a rehearsal mode, `-WhatIf`, so nobody restarts production while "just trying it".

All of that is a single idea: an **advanced function**. Add `[CmdletBinding()]` and PowerShell gives your function the same machinery that compiled cmdlets have: common parameters, parameter attributes, parameter sets, pipeline binding with `begin`, `process` and `end` blocks, validation attributes and `ShouldProcess` support. You write the logic; PowerShell supplies the user experience.

This lesson also introduces **parameter sets** (one function with mutually exclusive ways of being called), **validation** that rejects bad input before your code runs, and the `SupportsShouldProcess` pattern for any function that changes something. Together these are what separate a throwaway script from a function you can safely hand to a colleague on call.

**The problem this lesson solves:** simple functions accept anything, fail deep inside, cannot be piped and change things without a safety net. Advanced functions fix input, pipeline behaviour and safety at the front door.

## 2. Prerequisites

- [C07-L06](L06_Functions_And_Scripts.md): `param()`, output semantics, streams, comment-based help and splatting.
- Pipeline basics from C07-L02: how `ForEach-Object` and `Where-Object` pass objects along.
- Optional: Docker Compose v2 and the Brewbase `orders-api` from C12. The lab ships a local mock of the health endpoints so it runs without Docker.

**Self-check:** (1) What makes `-Verbose` available on a function? (2) What does `$x = Get-Thing` capture? (3) Why should a function not call `Format-Table` internally?

## 3. Learning objectives

By the end of this lesson you can:

1. Write advanced functions with `[CmdletBinding()]`, parameter attributes and parameter sets.
2. Validate input with `ValidateSet`, `ValidatePattern`, `ValidateRange` and `ValidateScript`.
3. Accept pipeline input with `begin`, `process` and `end` blocks.
4. Implement `SupportsShouldProcess` so `-WhatIf` and `-Confirm` work on functions that make changes.

## 4. Conceptual explanation

### 4.1 `[CmdletBinding()]` turns a function into an advanced function

Put the attribute immediately above `param()`:

```powershell
function Get-Example {
    [CmdletBinding()]
    param([string]$Name)
    Write-Verbose "Name is $Name"
}
```

You get, for free, the **common parameters**: `-Verbose`, `-Debug`, `-ErrorAction`, `-WarningAction`, `-InformationAction`, `-ErrorVariable`, `-WarningVariable`, `-InformationVariable`, `-OutVariable`, `-OutBuffer` and `-PipelineVariable`. A parameter whose name does not exist raises an error instead of being silently ignored, and the automatic variable `$PSCmdlet` becomes available inside the function. `$PSCmdlet` exposes the active parameter set (`$PSCmdlet.ParameterSetName`), `ShouldProcess`, `ThrowTerminatingError` and the pipeline state.

A script file gets the same behaviour when it starts with `[CmdletBinding()]` and a `param()` block, as the lab script of L06 did.

### 4.2 The `[Parameter()]` attribute

Each parameter can carry a `[Parameter(...)]` attribute with named arguments:

| Argument | Meaning |
|---|---|
| `Mandatory` | PowerShell prompts if the caller omits it (in a non-interactive session it fails) |
| `Position = n` | Binds the nth unnamed argument to this parameter |
| `ValueFromPipeline` | Accepts the whole incoming object, matched by type |
| `ValueFromPipelineByPropertyName` | Accepts the incoming object's property that has the same name (or an alias) as the parameter |
| `ParameterSetName` | Puts this parameter in a named set |
| `HelpMessage` | Text shown when a mandatory prompt asks for the value |

Since PowerShell 3.0 you can write `Mandatory` instead of `Mandatory = $true`. An `[Alias('Uri')]` attribute lets a caller or a piped property use a different name for the same parameter, which helps `ValueFromPipelineByPropertyName` accept objects from other commands.

### 4.3 Parameter sets

Sometimes a function can be called in two ways that do not mix: by service *name* or by *URL*. A **parameter set** groups the parameters that go together. Each set has a name; a parameter that belongs to no set belongs to all of them, such as `-TimeoutSec` below.

```powershell
[CmdletBinding(DefaultParameterSetName = 'ByName')]
param(
    [Parameter(ParameterSetName = 'ByName', Mandatory, Position = 0)] [string[]]$Name,
    [Parameter(ParameterSetName = 'ByUrl',  Mandatory)]               [string[]]$Url,
    [int]$TimeoutSec = 5
)
```

PowerShell picks the set from the parameters the caller supplied. Supplying `-Name` and `-Url` together makes the call ambiguous and fails with "Parameter set cannot be resolved using the specified named parameters". The `DefaultParameterSetName` is used when the supplied parameters fit more than one set (for example, only a positional argument). `Get-Command <name> -Syntax` shows each set as a separate syntax line, which is how users discover that the choice exists.

### 4.4 Validation attributes

A **validation attribute** checks an argument during parameter binding. If the check fails, PowerShell raises a `ParameterBindingValidationException` and your function body never runs. The error names the parameter and the rule, which is far better than a failure three screens later.

| Attribute | Checks | Example |
|---|---|---|
| `ValidateSet` | Value is one of a list (also gives tab completion) | `[ValidateSet('dev','test','prod')]` |
| `ValidatePattern` | String matches a regular expression | `[ValidatePattern('^[a-z][a-z0-9-]*$')]` |
| `ValidateRange` | Number is within a range | `[ValidateRange(1,30)]` |
| `ValidateScript` | A script block using `$_` returns `$true` | `[ValidateScript({ Test-Path $_ })]` |
| `ValidateNotNullOrEmpty` | Not `$null`, not empty | on every mandatory string you care about |
| `ValidateLength`, `ValidateCount` | Length of a string, number of array elements | |

Prefer these over `if` checks inside the body: they document the rule in the function signature, show up in `Get-Help`, and run before any side effect. Use a `ValidateScript` for rules that need code, but keep it free of side effects and keep it quick: it runs on every call.

An **argument completer** is not validation; it only suggests values. `Register-ArgumentCompleter -CommandName Test-BrewbaseHealth -ParameterName Name -ScriptBlock {...}` offers the known service names when the user presses Tab, without limiting what they may type. PowerShell 5.0 and later support it.

### 4.5 Pipeline input: `begin`, `process`, `end`

When a parameter has `ValueFromPipeline` or `ValueFromPipelineByPropertyName`, structure the function with three blocks:

- `begin` runs **once** before any input arrives. Set up counters, open connections, compile regular expressions.
- `process` runs **once per incoming object**. The pipeline parameter holds the current object. This is where the work is done and where results are emitted, so the next command can start immediately.
- `end` runs **once** after the last object. Emit summaries and clean up.

If you write the function body without any of these blocks while a parameter accepts pipeline input, PowerShell treats the whole body as an `end` block, so only the **last** piped object is seen. That mistake is common enough to deserve its own row in the troubleshooting table.

Streaming matters for large inputs. Because `process` emits one result per input, a function that reads a million-line file piped to it uses constant memory, whereas one that collects everything into an array first does not. Emit inside `process`; collect only when you must sort or group.

### 4.6 `SupportsShouldProcess`: `-WhatIf` and `-Confirm`

Any function that changes state (writes a file, restarts a service, deletes an order) should declare:

```powershell
[CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
```

This adds the `-WhatIf` and `-Confirm` parameters. Inside the function you wrap the dangerous action:

```powershell
if ($PSCmdlet.ShouldProcess($Name, 'Restart Brewbase service')) {
    # the change happens only here
}
```

`ShouldProcess(target, action)` does the right thing in each case: with `-WhatIf` it prints "What if: Performing the operation ... on target ..." and returns `$false`; with `-Confirm` it prompts and returns the answer; otherwise it returns `$true`. A function should do **nothing** observable when `ShouldProcess` returns `$false`.

`ConfirmImpact` (`None`, `Low`, `Medium`, `High`) decides when PowerShell asks automatically. If the function's `ConfirmImpact` is at least the value of the session variable `$ConfirmPreference` (default `High`), the user is prompted without typing `-Confirm`. Mark destructive operations `High`. A script that must run unattended passes `-Confirm:$false` explicitly, and that is a deliberate act you can find in the code.

### 4.7 `[OutputType()]` and consistent output

`[OutputType('Brewbase.HealthResult')]` declares what the function emits. It does not enforce anything, but it feeds `Get-Command ... | Select OutputType`, editors' IntelliSense and `Get-Help`. Make it true: always emit objects of the same shape. Give them a type name with `[pscustomobject]@{ PSTypeName = 'Brewbase.HealthResult'; ... }` so you can attach default formatting later (lesson L12) and so callers can test `$_.PSObject.TypeNames`.

Consistent shape also means **properties are always present**, even when empty. The health function returns `LiveCode = $null` when nothing answered rather than omitting the property, so `Export-Csv` and `Format-Table` see the same columns for every row.

## 5. Architecture and working principles

### 5.1 What PowerShell does when you call an advanced function

1. **Parameter set resolution.** PowerShell looks at which parameters were supplied and eliminates sets that cannot match. One left: use it. Several left: use the default set. None left: error.
2. **Binding and conversion.** Each argument is converted to the parameter's type.
3. **Validation attributes** run on each bound value. A failure ends the call with a binding error before `begin`.
4. **`begin`** runs once.
5. For pipeline input, **`process`** runs once per object, with the pipeline parameter set to the current object. With no pipeline input, `process` runs once.
6. **`end`** runs once.

Because binding and validation come first, your `process` block can assume that its parameters are valid. That is the contract you are buying with the attributes.

### 5.2 A mental model for pipeline binding

When an object arrives at a command, PowerShell tries to match it to a parameter in two passes: first **by value** (a parameter with `ValueFromPipeline` whose type fits the whole object), then **by property name** (a parameter with `ValueFromPipelineByPropertyName` whose name or alias equals a property of the object). A string piped to `-Name` binds by value; an object with a `Url` property piped to the `ByUrl` set binds by property name. This is why `Get-Process | Stop-Process` works: `Stop-Process` accepts the `Id` or `Name` properties by name.

### 5.3 Design of the Brewbase tools

The lab builds two functions that share one idea, a map from service names to base URLs:

- `Test-BrewbaseHealth` calls `<base>/healthz` (liveness: is the process up?) and `<base>/readyz` (readiness: can it take traffic, with its database and queue connected?) and returns one object per service. A service is `Healthy` only when both answer 200. Liveness and readiness are distinct on purpose: a container that is alive but not ready should be kept out of load balancing, not restarted.
- `Restart-BrewbaseService` restarts a service, with `-WhatIf` and `-Confirm`. On a real Compose host it would run `docker compose restart orders-api`; in the lab, to run anywhere, it calls a mock admin endpoint.

Keeping the lookup in a helper (`Get-BrewbaseBaseUrl`) means both functions fail the same way for an unknown name, and the map can later move to a configuration file.

## 6. Real-world engineering examples

**Example 1: the pipeline-friendly health check.** During an incident the on-call engineer wants `Get-Content services.txt | Test-BrewbaseHealth | Where-Object { -not $_.Healthy }`. Because `Test-BrewbaseHealth` accepts names from the pipeline and emits one object per service, the same function serves a single quick check and a hundred-service sweep, and its output goes straight to `Export-Csv` for the incident ticket.

**Example 2: the restart that was not a rehearsal.** A script restarts each node of a cluster in a loop. Someone runs it "just to see what it does" and restarts the production nodes. With `SupportsShouldProcess` and `ConfirmImpact = 'High'`, the first invocation without `-Confirm:$false` asks for confirmation, and `-WhatIf` prints exactly which nodes would be restarted. The cost is five lines; the benefit is that the dangerous action is always opt-in.

**Example 3: validation as documentation.** A function takes an environment name. With `[ValidateSet('dev','test','prod')]`, a typo such as `prd` fails immediately with the list of allowed values, tab completion offers them, and `Get-Help` documents them. Without it, the typo becomes a wrong configuration path, and the script quietly deploys to nothing.

## 7. Technical demonstration

The outputs below come from Windows PowerShell 5.1 (build 5.1.26100) against the lab's local mock services: `orders-api` (ready), `payments` (alive but not ready) and `ghost` (nothing listening). The same code runs in PowerShell 7.

### 7.1 `begin`, `process` and `end`

```powershell
function Show-Blocks {
    [CmdletBinding()]
    param([Parameter(ValueFromPipeline)][int]$N)
    begin   { Write-Output 'begin'; $sum = 0 }
    process { Write-Output "process $N"; $sum += $N }
    end     { Write-Output "end sum=$sum" }
}
1, 2, 3 | Show-Blocks
```

```text
begin
process 1
process 2
process 3
end sum=6
```

Now the common mistake: a pipeline parameter and no blocks.

```powershell
function Bad { param([Parameter(ValueFromPipeline)]$X) "got $X" }
1, 2, 3 | Bad
```

```text
got 3
```

The body ran as an `end` block, so only the last value is visible.

### 7.2 Validation errors name the parameter and the rule

```powershell
function Set-Env  { param([ValidateSet('dev','test','prod')][string]$Env) $Env }
Set-Env -Env stage
```

```text
Cannot validate argument on parameter 'Env'. The argument "stage" does not belong to the set "dev,test,prod" specified by the ValidateSet attribute. Supply an argument that is in the set and then try the command again.
```

```powershell
function Set-Port { param(
    [ValidateRange(1,65535)][int]$Port,
    [ValidatePattern('^[a-z][a-z0-9-]*$')][string]$Svc,
    [ValidateScript({ Test-Path $_ })]$File) }
Set-Port -Port 70000
Set-Port -Svc 'Bad_Name'
Set-Port -File 'C:\nope\x'
```

```text
Cannot validate argument on parameter 'Port'. The 70000 argument is greater than the maximum allowed range of 65535. Supply an argument that is less than or equal to 65535 and then try the command again.
Cannot validate argument on parameter 'Svc'. The argument "Bad_Name" does not match the "^[a-z][a-z0-9-]*$" pattern. Supply an argument that matches "^[a-z][a-z0-9-]*$" and try the command again.
Cannot validate argument on parameter 'File'. The " Test-Path $_ " validation script for the argument with value "C:\nope\x" did not return a result of True. Determine why the validation script failed, and then try the command again.
```

The `ValidateScript` message is the least helpful of the four because it echoes the script text, not your intent. When the reason matters, throw your own message from inside the script block: `{ if (Test-Path $_) { $true } else { throw "File $_ does not exist" } }`.

### 7.3 Parameter sets in action

The lab's `Test-BrewbaseHealth` has two sets. The syntax display shows them:

```powershell
Get-Command Test-BrewbaseHealth -Syntax
```

```text
Test-BrewbaseHealth [-Name] <string[]> [-TimeoutSec <int>] [<CommonParameters>]

Test-BrewbaseHealth -Url <string[]> [-TimeoutSec <int>] [<CommonParameters>]
```

Using both together fails:

```powershell
Test-BrewbaseHealth -Name a -Url http://x
```

```text
Parameter set cannot be resolved using the specified named parameters.
```

`$PSCmdlet.ParameterSetName` tells the function which set was chosen, so the code can branch. A small test confirms it:

```powershell
function Show-Set {
    [CmdletBinding(DefaultParameterSetName = 'A')]
    param([Parameter(ParameterSetName = 'A')]$a, [Parameter(ParameterSetName = 'B')]$b)
    $PSCmdlet.ParameterSetName
}
Show-Set; Show-Set -b 1
```

```text
A
B
```

### 7.4 Pipeline input to `Test-BrewbaseHealth`

After `setup.ps1` and `solution.ps1` of the lab, and dot-sourcing the tools and the lab configuration:

```powershell
'orders-api', 'payments', 'ghost' | Test-BrewbaseHealth | Format-Table Service, LiveCode, ReadyCode, Healthy -AutoSize
```

```text
Service    LiveCode ReadyCode Healthy
-------    -------- --------- -------
orders-api      200       200    True
payments        200       503   False
ghost                           False
```

`payments` is alive but not ready (503), so it is not healthy; `ghost` did not answer at all, so both codes are empty. The properties are present for all three rows. An output property listing confirms the types:

```text
Name      Definition
----      ----------
ElapsedMs int ElapsedMs=79
Healthy   bool Healthy=True
LiveCode  int LiveCode=200
ReadyCode int ReadyCode=200
Service   string Service=orders-api
Url       string Url=http://127.0.0.1:18770
```

### 7.5 `-WhatIf` and `-Confirm:$false`

```powershell
Restart-BrewbaseService -Name orders-api -WhatIf
Restart-BrewbaseService -Name orders-api -Confirm:$false
```

```text
What if: Performing the operation "Restart Brewbase service" on target "orders-api".

Service    : orders-api
StatusCode : 202
Restarted  : True
```

The first call changed nothing and returned no object. The second restarted once; the mock's `/admin/stats` endpoint counts restarts, so you can prove it.

### 7.6 What about the real Compose stack?

With Docker Compose v2 and the Brewbase stack running, you set the service map to the real URL (`Set-BrewbaseServiceUrl -Name orders-api -Url http://localhost:3000`) and replace the restart body with `docker compose restart orders-api`. That variant was **not run** during authoring (no Docker on the authoring machine); the mock stands in for the same HTTP contract (`/healthz`, `/readyz`).

## 8. Hands-on lab

**C07-LAB07: Write Test-BrewbaseHealth** (local-containers tier; runs offline with a mock, free, about 75 minutes). The lab folder is `labs/LAB07_Write_Test_BrewbaseHealth/`.

Setup starts two local mock services and writes a `lab-config.ps1` that points the names `orders-api`, `payments` and `ghost` at them. You receive a starter file with the helpers `Set-BrewbaseServiceUrl` and `Get-BrewbaseBaseUrl` and a list of TODOs. You write:

- `Test-BrewbaseHealth` with two parameter sets (`ByName`, `ByUrl`), pipeline input, `ValidateRange` on `-TimeoutSec`, `ValidatePattern` on `-Url`, `[OutputType()]`, verbose narration and help;
- `Restart-BrewbaseService` with `SupportsShouldProcess` and `ConfirmImpact = 'High'`.

`check.ps1` verifies 22 things, including the parameter-set layout, pipeline binding by value and by property name, validation errors, the result shape, that `-WhatIf` changes nothing (by reading the mock's restart counter) and that `-Confirm:$false` restarts exactly once. The check uses plain PowerShell rather than Pester so it runs on a clean Windows machine; a Pester 5 version is a good stretch goal.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Only the last piped object is processed | Pipeline parameter but no `process` block | Put the work in `process { }` |
| `-Verbose` is "not a valid parameter" | Missing `[CmdletBinding()]` | Add it above `param()` |
| "Parameter set cannot be resolved" | Caller mixed parameters from two sets, or the function lacks a `DefaultParameterSetName` for positional use | Fix the call, or set a default set |
| A mandatory parameter prompts in a scheduled task and hangs or fails | No value supplied non-interactively | Supply it, or avoid `Mandatory` for values the task provides |
| `-WhatIf` still changes things | The change happens outside the `ShouldProcess` `if`, or in a command that does not honour `$WhatIfPreference` | Wrap every change in the `ShouldProcess` `if` |
| `ValidateSet` rejects a valid value with different case | `ValidateSet` ignores case by default but a `ValidateScript` may not | Compare with `-ieq` or normalise first |
| A property is missing from some output rows | Objects built conditionally | Always create all properties, with `$null` when unknown |
| `Register-ArgumentCompleter` appears to do nothing | The completer was registered in another session, or the parameter name is wrong | Register it after loading the functions, and use the exact parameter name |

Debugging approach: call the function with a deliberately bad argument and read the binding error first; then use `Get-Command <fn> -Syntax` and `(Get-Command <fn>).Parameters['Name'].Attributes` to inspect what PowerShell thinks the contract is.

## 10. Best practices

- Start every function you share with `[CmdletBinding()]`.
- Put input rules in validation attributes; keep the function body for logic.
- Make the pipeline the primary way in: `ValueFromPipeline` for primary objects, `ByPropertyName` for objects from other commands, with an alias for common names.
- Emit in `process`, not in `end`, so output streams.
- Return consistent, typed objects with every property present.
- Use `SupportsShouldProcess` for every function that changes something, with an honest `ConfirmImpact`.
- Throw terminating errors for conditions you cannot continue from (unknown service name) and let callers choose with `-ErrorAction`; error handling is the next lesson.
- Document with comment-based help including an example per parameter set.

## 11. Knowledge check

1. What does adding `[CmdletBinding()]` change about a function? Name three things you gain.
2. A function has `-Name` in set `ByName` and `-Url` in set `ByUrl`. Which of these calls fails, and with what kind of error?
   a) `f -Name a`  b) `f -Url http://x`  c) `f -Name a -Url http://x`  d) `f a` (when `ByName` is the default set)
3. Which validation attribute would you use for each: (a) an environment name that must be dev, test or prod; (b) a retry count between 1 and 10; (c) a service name that must start with a lowercase letter; (d) a path that must exist on disk?
4. This function prints only `got 3` for `1,2,3 | Bad`. Why, and what is the fix?
   ```powershell
   function Bad { param([Parameter(ValueFromPipeline)]$X) "got $X" }
   ```
5. Scenario: your `Remove-OldBackup` function deletes files. The reviewer asks for `-WhatIf`. Write the attribute line and show where the call to `Remove-Item` goes.
6. What is the difference between `ValueFromPipeline` and `ValueFromPipelineByPropertyName`? Give an example of an object that binds each way to `-Name`.
7. Why does `ConfirmImpact = 'High'` cause a prompt in an interactive session even when the caller did not type `-Confirm`, and how does a scheduled task avoid the prompt?
8. Why are `begin`, `process` and `end` preferable to collecting all input into an array when a function processes a very large file piped to it?

Answers are in `exercises/L07_answers.md`.

## 12. Practical assignment

Write `Get-BrewbaseOrderFile` and `Remove-BrewbaseOrderFile` in one file, `OrderFiles.ps1`, for a folder of JSON order exports named like `orders-2026-11-14.json`.

- `Get-BrewbaseOrderFile -Path <folder> [-OlderThanDays <int>] [-Environment dev|test|prod]`: `Path` must exist (`ValidateScript` with a helpful message); `OlderThanDays` is 0 to 3650 (default 0); `Environment` uses `ValidateSet`. It returns objects with `Name`, `FullPath`, `AgeDays` and `SizeKB`, one per matching file, type name `Brewbase.OrderFile`.
- `Remove-BrewbaseOrderFile`: accepts `Brewbase.OrderFile` objects from the pipeline (by property name `FullPath`, alias `Path`), supports `-WhatIf` and `-Confirm` with `ConfirmImpact = 'High'`, deletes only when `ShouldProcess` agrees, and emits the name of each deleted file.
- Both have comment-based help with examples; both narrate with `Write-Verbose`.

**Acceptance criteria:** `Get-BrewbaseOrderFile -Path $dir -OlderThanDays 30 | Remove-BrewbaseOrderFile -WhatIf` removes nothing and prints one "What if" line per file; the same without `-WhatIf` and with `-Confirm:$false` deletes them; invalid `-OlderThanDays 9999` fails with a binding error; objects, not text. Hints are in `exercises/L07_hints.md`; a reference solution is in `exercises/L07_solution.md`.

## 13. Lesson summary

- `[CmdletBinding()]` makes a function advanced: common parameters, `$PSCmdlet`, strict parameter checking.
- `[Parameter()]` controls mandatory, position, pipeline binding and parameter set membership; parameter sets give one function several mutually exclusive call shapes.
- Validation attributes reject bad input before your code runs, with clear messages.
- `begin` runs once, `process` once per pipeline object, `end` once; emit results in `process` so output streams.
- `SupportsShouldProcess` plus `$PSCmdlet.ShouldProcess()` gives `-WhatIf` and `-Confirm`; `ConfirmImpact` decides when PowerShell asks automatically.
- `[OutputType()]` and consistent typed objects make a function easy to use and to test.

## 14. Further learning

All optional.

- **PowerShell documentation** (Microsoft): see about_Functions_Advanced, about_Functions_Advanced_Parameters and about_Functions_CmdletBindingAttribute. https://learn.microsoft.com/en-us/powershell/
- **PowerShell 101** (Microsoft, Mike F. Robbins): a free online book with chapters on writing functions and scripts. https://learn.microsoft.com/en-us/powershell/scripting/learn/ps101/00-introduction
