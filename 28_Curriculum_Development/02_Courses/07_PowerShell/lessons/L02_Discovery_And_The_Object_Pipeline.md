---
id: C07-L02
course: C07
module: C07-M1
title: Discovery and the object pipeline
level: beginner
type: hands-on
estimated_minutes: 150
prerequisites: [C07-L01]
environment: local
cost: "Free. No accounts and no paid services."
tools: ["Windows PowerShell 5.1 (outputs recorded on build 5.1.26100.9711) or PowerShell 7", "Git Bash or any Bash (only for the text-versus-objects comparison)"]
diagrams: [C07-D02]
labs: [C07-LAB02]
deprecations: []
status: draft
last_reviewed: 2026-11-16
validated_on: null
---

# Discovery and the object pipeline

## 1. Lesson introduction

At 02:10 the Brewbase on-call engineer is asked two questions: "Which log files are the biggest?" and "Which service writes the most files?" In a Bash shell the usual answer is a chain of text tools: list the files, cut out the size column, sort the numbers, take the top three. It works until the column moves, a file name contains a space, or the tool prints sizes as `64K` instead of `65536`. Every step in that chain has to guess where the data is inside a line of text.

PowerShell takes a different approach. A command does not print lines of text for the next command to parse; it hands over **objects**: structured things with named properties such as `Name`, `Length` and `LastWriteTime`. The next command asks for the property it needs by name. This one idea is why a PowerShell one-liner can answer the questions above without any text parsing, and it is the reason the rest of this course is possible.

In this lesson you will learn how to find a command you have never used (with `Get-Command` and `Get-Help`), how to find out what an object contains (with `Get-Member`), and how to build pipelines that filter, shape, sort, group and measure objects. You will also learn when to stop the pipeline and format the output for people, and why you must never format data you still want to process. The lab asks ten operational questions that you answer with pipelines, and a checker that has computed the answers independently marks your work.

**The problem this lesson solves:** a beginner can run commands but cannot yet *find* the right command, *see* what it returns or *combine* commands. Discovery and the pipeline remove all three obstacles.

## 2. Prerequisites

- [C07-L01](L01_Two_PowerShells_And_A_Cross_Platform_Setup.md): you can start Windows PowerShell 5.1 or PowerShell 7, and you know which one you are in.
- You can navigate folders in a terminal and know what a file, a folder and a process are.
- For the Bash comparison only: Git Bash (comes with Git for Windows), Linux, macOS or WSL2.

**Self-check:**

1. How do you tell which PowerShell edition you are in? (`$PSVersionTable.PSEdition`: `Desktop` for Windows PowerShell 5.1, `Core` for PowerShell 7.)
2. What is a process? (A running program with its own memory and an ID.)
3. What does a pipe `|` do in a Bash shell? (It sends the text output of one command to the input of the next.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Find commands and their usage with `Get-Command`, `Get-Help` and `Get-Member`.
2. Explain how the pipeline passes objects and binds them ByValue and ByPropertyName.
3. Build pipelines with `Where-Object`, `Select-Object` (including calculated properties), `Sort-Object`, `Group-Object` and `Measure-Object`.
4. Explain why `Format-*` cmdlets go last and when to use `Out-File`, `Export-Csv` or `ConvertTo-Json` instead.

## 4. Conceptual explanation

### 4.1 Verb-Noun names and approved verbs

Every PowerShell command (a **cmdlet**, pronounced "command-let", or a function that behaves like one) is named **Verb-Noun**: `Get-Process`, `Stop-Service`, `Remove-Item`. The verb says what it does, the noun says what it does it to. Because the pattern is regular you can often guess a name: if `Get-Service` lists services, `Stop-Service` stops one.

Microsoft maintains a list of **approved verbs** so that different authors use the same word for the same action (`Get`, not `Fetch` or `Retrieve`; `Remove`, not `Delete`). `Get-Verb` shows the list. On Windows PowerShell 5.1 it holds 98 verbs, grouped like this (the count can differ in other versions):

```powershell
Get-Verb | Group-Object Group | Sort-Object Name | ForEach-Object { '{0,-16}{1}' -f $_.Name, $_.Count }
```

```text
Common          34
Communications  6
Data            24
Diagnostic      7
Lifecycle       20
Other           1
Security        6
```

The `-f` operator (L04) pads each name to 16 characters so the counts line up. The practical rule: when you write your own commands, use an approved verb or PowerShell warns you when you import the module. When you read someone else's script, the verb tells you whether the command changes anything: `Get`, `Find`, `Test` and `Measure` only look; `Set`, `New`, `Remove`, `Stop`, `Restart` change things.

### 4.2 Finding commands, reading help, and finding out what a command returns

There are three discovery commands. Learn them before any other command, because they teach you all the others.

**`Get-Command`** finds commands. You can search by noun, by verb, by module or by a wildcard name:

```powershell
Get-Command -Noun Process | Format-Table CommandType, Name, Version -AutoSize
Get-Command -Verb Stop -Module Microsoft.PowerShell.Management | Select-Object -ExpandProperty Name
(Get-Command *-Service -CommandType Cmdlet).Count
```

```text
CommandType Name          Version
----------- ----          -------
     Cmdlet Debug-Process 3.1.0.0
     Cmdlet Get-Process   3.1.0.0
     Cmdlet Start-Process 3.1.0.0
     Cmdlet Stop-Process  3.1.0.0
     Cmdlet Wait-Process  3.1.0.0

Stop-Computer
Stop-Process
Stop-Service
8
```

So "what can I do with processes?" is answered by `Get-Command -Noun Process`. `-Verb` and `-Module` narrow the search, and `-Syntax` prints the parameter sets, which is the shortest summary of how to call it:

```powershell
Get-Command Get-Service -Syntax
```

```text
Get-Service [[-Name] <string[]>] [-ComputerName <string[]>] [-DependentServices] [-RequiredServices] [-Include <string[]>] [-Exclude <string[]>] [<CommonParameters>]

Get-Service -DisplayName <string[]> [-ComputerName <string[]>] [-DependentServices] [-RequiredServices] [-Include <string[]>] [-Exclude <string[]>] [<CommonParameters>]

Get-Service [-ComputerName <string[]>] [-DependentServices] [-RequiredServices] [-Include <string[]>] [-Exclude <string[]>] [-InputObject <ServiceController[]>] [<CommonParameters>]
```

How to read syntax: square brackets mean optional, angle brackets show the type, `[[-Name] <string[]>]` means the parameter `-Name` is optional **and** may be given by position without typing its name, and `string[]` means it accepts several strings. Each line is one **parameter set**, a combination of parameters that may be used together (you cannot mix `-Name` with `-DisplayName`, because they are in different sets). This output is from Windows PowerShell 5.1; PowerShell 7's `Get-Service` has more parameters.

**`Get-Help`** shows the documentation. Useful switches: `-Examples` (the examples only, the fastest way to learn a command), `-Full` (everything), `-Parameter <name>` (one parameter) and `-Online` (opens the web page). Help is **not installed with PowerShell 7** and is not fully installed in Windows PowerShell on a fresh machine; the authoring machine printed this notice:

```text
REMARKS
    Get-Help cannot find the Help files for this cmdlet on this computer. It is displaying only partial help.
        -- To download and install Help files for the module that includes this cmdlet, use Update-Help.
        -- To view the Help topic for this cmdlet online, type: "Get-Help Get-ChildItem -Online" or
           go to https://go.microsoft.com/fwlink/?LinkID=113308.
```

The fix is `Update-Help`. On Windows it must usually run from an elevated (administrator) session because the help files go into system folders; newer PowerShell 7 releases also support `Update-Help -Scope CurrentUser` to avoid that (check `Get-Help Update-Help -Parameter Scope` in your version). It needs Internet access once. Without it, `Get-Help` still gives you syntax and parameter details, as the `-Parameter` example later in this section shows. `Get-Help about_Pipelines` and the other `about_*` topics are conceptual help articles.

**`Get-Member`** answers the question that matters most in this lesson: "what does this command **return**?" You pipe the output to it and it lists the type and members of the objects. Here it is on a file:

```powershell
Get-Item .\inventory.csv | Get-Member -MemberType Property | Select-Object -First 8 | Format-Table Name, MemberType, Definition -AutoSize
(Get-Item .\inventory.csv).GetType().FullName
(Get-Item .\inventory.csv).Length
```

```text
Name            MemberType Definition
----            ---------- ----------
Attributes        Property System.IO.FileAttributes Attributes {get;set;}
CreationTime      Property datetime CreationTime {get;set;}
CreationTimeUtc   Property datetime CreationTimeUtc {get;set;}
Directory         Property System.IO.DirectoryInfo Directory {get;}
DirectoryName     Property string DirectoryName {get;}
Exists            Property bool Exists {get;}
Extension         Property string Extension {get;}
FullName          Property string FullName {get;}

System.IO.FileInfo
458
```

Three things to take from this output. The object is of type `System.IO.FileInfo` (a .NET class). It has **properties** (data about the file: `Length`, `FullName`, `LastWriteTime`), and `{get;set;}` or `{get;}` says whether you can change the property. And the file size is a **number** (458), not text. The next section explains why that matters.

### 4.3 Objects, properties and methods

An **object** is a bundle of data and abilities that represents one thing: one file, one process, one service. Its data are **properties** and its abilities are **methods**. You read a property with a dot: `$file.Length`. You call a method with a dot and parentheses: `$file.Delete()`. Every object has a **type** (its class), which you read with `.GetType()`, and the type decides which properties and methods exist.

```powershell
(Get-Item .\inventory.csv) | Get-Member -MemberType Method | Select-Object -First 6 Name | Format-Table -HideTableHeaders
```

```text
AppendText
CopyTo
Create
CreateObjRef
CreateText
Decrypt
```

Methods such as `CopyTo` and `Decrypt` do things. In everyday PowerShell you rarely call methods directly, because there are cmdlets for the common actions (`Copy-Item`, `Remove-Item`), but you will meet methods when no cmdlet exists, and L04 introduces them with .NET types.

Why do objects beat text? Compare the two ways to ask "which file is the biggest?".

- With text, the program prints `65536 logs/web/access-2026-11-01.log` and the next program must find the size by position or by splitting on spaces. If the file name contains a space, the split breaks.
- With objects, the file has a property called `Length`. `Sort-Object -Property Length` sorts the files by that property and does not care what the names look like.

Because the property is a typed number, sorting is numeric (9 comes before 10), whereas sorting text puts `"10"` before `"9"`. Section 4.6 shows a real case where this bites.

### 4.4 The pipeline: one object at a time

The **pipeline** is the `|` character. Everything to its left runs first and each object it emits is handed to the command on its right. Unlike a Bash pipe, what travels is not text but .NET objects, with all their properties intact. The pipeline also **streams**: the first object can reach the last command before the first command has finished producing the rest, so a pipeline over a million files does not have to hold them all in memory.

A typical pipeline has four kinds of stage:

| Stage | Job | Typical commands |
|---|---|---|
| Source | Produce objects | `Get-Process`, `Get-ChildItem`, `Import-Csv`, `Get-Service` |
| Filter | Keep only some objects | `Where-Object`, `Select-Object -First` |
| Shape | Change which properties travel | `Select-Object`, `ForEach-Object` |
| Sink | Consume the result | `Format-Table` (display), `Export-Csv`, `ConvertTo-Json`, `Out-File`, `Measure-Object` |

```mermaid
%% C07-D02 Objects flowing through the pipeline
%% Used in: C07-L02. Alt text: A left-to-right pipeline of four stages. Get-Process emits process objects, Where-Object keeps those with a working set above 100 MB, Sort-Object orders them by working set, and Select-Object -First 3 keeps three objects that are formatted into a table only at the very end. A side note shows binding by value and by property name, and that Format-Table output is not an object stream for later commands.
flowchart LR
    A["Get-Process<br/>emits Process objects"] -->|"objects"| B["Where-Object WS -gt 100MB<br/>keeps matching objects"]
    B -->|"objects"| C["Sort-Object WS -Descending<br/>reorders objects"]
    C -->|"objects"| D["Select-Object -First 3<br/>passes first 3 objects"]
    D -->|"objects"| E["Out-Default then Format-Table<br/>formatting objects, display text only"]
    E --> F["Terminal text"]
    B -.-> N1["Parameter binding: a command receives each object<br/>ByValue (by type) or ByPropertyName (by name)"]
    E -.-> N2["Never pipe Format-* output to another command:<br/>it emits formatting objects, not your data"]
    classDef note fill:#e5e7eb,stroke:#4b5563,color:#1c1917
    class N1,N2 note
```

*Figure C07-D02. A pipeline passes objects between stages; only the last stage turns them into display text.*

How to read it:

1. `Get-Process` is the source: it emits one process object for every running process.
2. `Where-Object` receives each object and passes on only those whose working set (memory in use) is above 100 MB; the objects themselves are unchanged.
3. `Sort-Object` orders the surviving objects by that property, and `Select-Object -First 3` lets only the first three go on.
4. The last stage turns objects into display text. After this point you hold text-shaped formatting data, not processes.
5. The grey notes mark two rules covered next: how each command decides which of its parameters receives the incoming object (binding), and why nothing should follow a `Format-*` command.

**Alt text:** a left-to-right chain of four object-passing stages ending in a table display, with notes about parameter binding and not piping formatting output.

### 4.5 How a command receives piped objects: ByValue and ByPropertyName

When an object arrives, the receiving command must decide **which parameter** gets it. PowerShell uses two rules, tried in this order.

1. **ByValue.** If the command has a parameter that accepts pipeline input *by value* and whose type matches the incoming object's type, the whole object goes there. `Get-Process | Stop-Process` works this way: `Stop-Process` has an `-InputObject` parameter of type `Process[]`, and each process object is bound to it.
2. **ByPropertyName.** Otherwise, if the command has parameters that accept input *by property name*, each parameter takes the value of the incoming object's property **with the same name** (or an alias of the parameter). This is why you can pipe any object that has a `Name` property into `Get-Service`.

You can see which rules a parameter supports in the help:

```powershell
Get-Help Get-Service -Parameter Name
```

```text
-Name <string[]>

    Required?                    false
    Position?                    0
    Accept pipeline input?       true (ByValue, ByPropertyName)
    Parameter set name           Default
    Aliases                      ServiceName
    Dynamic?                     false
```

`Get-Service -Name` accepts both: a plain string like `'Spooler'` binds ByValue, and an object with a `Name` property binds ByPropertyName. Proof with a hand-made object:

```powershell
[pscustomobject]@{ Name = 'Spooler' } | Get-Service | Select-Object Name, Status
```

```text
Name     Status
----     ------
Spooler Running
```

`[pscustomobject]@{ ... }` creates an object with one property called `Name` (L04 covers it fully). It is not a string and not a service, so ByValue cannot work; ByPropertyName finds `Name` and binds `Spooler`. For curiosity, `Trace-Command -Name ParameterBinding -PSHost -Expression { ... }` prints the decisions. The key lines from the real trace (trimmed) show PowerShell first trying the whole object against `-Name` and skipping it, then binding the property value:

```text
BIND PIPELINE object to parameters: [Get-Service]
    PIPELINE object TYPE = [System.Management.Automation.PSCustomObject]
    Parameter [Name] PIPELINE INPUT ValueFromPipeline NO COERCION
    BIND arg [@{Name=Spooler}] to param [Name] SKIPPED
    Parameter [Name] PIPELINE INPUT ValueFromPipelineByPropertyName NO COERCION
    BIND arg [Spooler] to parameter [Name]
    BIND arg [System.String[]] to param [Name] SUCCESSFUL
```

When a pipeline "does nothing" or throws "The input object cannot be bound to any parameters for the command", this is the tool: the object has neither a matching type nor a matching property name. Fix it by selecting or renaming a property so that the names match, as section 5 shows.

### 4.6 Filtering, shaping, sorting, grouping and measuring

The five commands below do most of the work in operations scripts. The examples use the Brewbase log fixture that the lab creates (nine `.log` files under four service folders). Sizes are in bytes.

**`Where-Object` filters.** The simplified syntax compares one property; the script-block syntax allows any condition, with `$_` meaning "the current object":

```powershell
Get-ChildItem logs -Recurse -File -Filter *.log | Where-Object Length -gt 10KB
Get-ChildItem logs -Recurse -File -Filter *.log | Where-Object { $_.Length -gt 10KB -and $_.Directory.Name -ne 'web' }
```

`10KB` is a PowerShell number suffix: 10240. `-gt` is "greater than" (L04 lists the operators). The `-Filter *.log` argument is applied by the file system provider **before** objects are created and is much faster than `Where-Object` for names; use `-Filter` or `-Include` for names and `Where-Object` for everything else.

**`Select-Object` chooses properties, or items.** `Select-Object Name, Length` keeps only those two properties. `-First 3` and `-Last 3` keep items. `-ExpandProperty Name` returns the **value** of the property instead of an object that contains it. The difference is important:

```powershell
(Get-Process -Id $PID | Select-Object Name).GetType().Name
(Get-Process -Id $PID | Select-Object -ExpandProperty Name).GetType().Name
```

```text
PSCustomObject
String
```

With `-ExpandProperty` you get a plain string, ready to pass to a command that expects a name. Without it you get an object with a `Name` property, which still works with ByPropertyName commands but cannot be compared directly with a string.

A **calculated property** is a hashtable with a name and an expression, and it adds a property that does not exist yet:

```powershell
Get-ChildItem logs -Recurse -File -Filter *.log |
    Select-Object @{ Name = 'Service'; Expression = { $_.Directory.Name } }, Name,
                  @{ Name = 'KB'; Expression = { [math]::Round($_.Length / 1KB, 1) } } |
    Sort-Object KB -Descending | Select-Object -First 4 | Format-Table -AutoSize
```

```text
Service       Name                  KB
-------       ----                  --
web           access-2026-11-01.log 64
web           access-2026-11-02.log 40
worker        worker-2026-11-02.log 30
inventory-api app-2026-11-02.log    16
```

`@{ Name = ...; Expression = { ... } }` can be shortened to `@{ n = ...; e = { ... } }` in a one-liner, but write the long form in scripts. `$_.Directory.Name` follows properties through objects: a file has a `Directory` (an object) that has a `Name`.

**`Sort-Object`** orders by one or more properties (`-Descending`, `-Unique`). **`Group-Object`** collects objects that share a value and returns one group object per value, with `Name`, `Count` and `Group` (the members):

```powershell
Get-ChildItem logs -Recurse -File -Filter *.log | Group-Object { $_.Directory.Name } | Sort-Object Count -Descending | Format-Table Name, Count -AutoSize
```

```text
Name          Count
----          -----
orders-api        3
worker            2
web               2
inventory-api     2
```

The braces after `Group-Object` are a script block that computes the key, so you can group by something that is not a property. **`Measure-Object`** calculates:

```powershell
Get-ChildItem logs -Recurse -File -Filter *.log | Measure-Object Length -Sum -Average -Maximum -Minimum | Format-List Count, Sum, Average, Maximum, Minimum
```

```text
Count   : 9
Sum     : 169472
Average : 18830.2222222222
Maximum : 65536
Minimum : 512
```

Always check the numbers against something you know: 169472 bytes is 165.5 KB, the figure the lab expects for question 3.

### 4.7 Why `Format-*` goes last, and what to use instead

`Format-Table` and `Format-List` do not return your data. They return special **formatting objects** that tell the host how to draw columns. The host draws them and that is the end of the road. Pipe a formatted result into another command and you get nonsense. Proof on the real machine: `Get-Process -Id $PID | Format-Table Name, Id | Get-Member` reports the type `Microsoft.PowerShell.Commands.Internal.Format.FormatStartData`, not `System.Diagnostics.Process`. Converting such output to CSV is just as wrong:

```powershell
Get-ChildItem logs -Directory | Format-Table Name | ConvertTo-Csv -NoTypeInformation | Select-Object -First 3
```

```text
"ClassId2e4f51ef21dd47e99d3c952918aff9cd","pageHeaderEntry","pageFooterEntry","autosizeInfo","shapeInfo","groupingEntry"
"033ecb2bc07a4d43b5ef94ed5a35d280",,,,"Microsoft.PowerShell.Commands.Internal.Format.TableHeaderInfo",
"9e210fe47d09416682b841769c78b8a3",,,,,
```

The correct habit is: **select first, format never, convert instead.** Keep the objects until the last step and pick the output that matches the purpose:

| Purpose | Command | Notes |
|---|---|---|
| Read it on screen | `Format-Table` or `Format-List` (last stage only) | Display text; not for further processing |
| A file for people or other tools | `Out-File`, or `Set-Content` for plain strings | Text; mind the encoding (L03) |
| Rows and columns | `Export-Csv -NoTypeInformation` (or `ConvertTo-Csv` for a string) | Flat data; every value becomes text. In PowerShell 7 `-NoTypeInformation` is the default |
| Structured, nested data | `ConvertTo-Json` | The standard exchange format for APIs and logs (L09) |

```powershell
Get-ChildItem logs -Directory | Select-Object Name | ConvertTo-Csv -NoTypeInformation
Get-ChildItem logs -Directory | Select-Object Name, LastWriteTime -First 2 | ConvertTo-Json -Compress
```

```text
"Name"
"inventory-api"
"orders-api"
"web"
"worker"
[{"Name":"inventory-api","LastWriteTime":"\/Date(1794833311271)\/"},{"Name":"orders-api","LastWriteTime":"\/Date(1794833311257)\/"}]
```

Note the date: Windows PowerShell 5.1 writes a `/Date(milliseconds)/` form that many tools do not read. PowerShell 7 writes ISO 8601 text such as `2026-11-16T12:30:00.000+05:30`, which is what other tools expect (expected behaviour, not recorded here). This is one more reason to run production automation on 7.

Finally, one trap that bites everyone who imports CSV: **`Import-Csv` returns every value as a string.** The inventory file has a numeric `Qty` column, yet:

```powershell
$csv = Import-Csv inventory.csv
$csv[0].Qty.GetType().Name
($csv | Sort-Object Qty | Select-Object -First 4 -ExpandProperty Qty) -join ', '
($csv | Sort-Object { [int]$_.Qty } | Select-Object -First 4 -ExpandProperty Qty) -join ', '
```

```text
String
10, 12, 15, 30
4, 5, 6, 8
```

Sorted as text, the "smallest" four quantities are 10, 12, 15 and 30 (because `"10"` comes before `"4"` character by character). Sorted as numbers, after casting with `[int]`, they are the real smallest: 4, 5, 6 and 8. The cast `[int]$_.Qty` converts each text to a number inside the script block. Lab questions 4, 5 and 6 depend on this.

## 5. Architecture and working principles

### 5.1 The discovery loop

You will never memorise every command, so learn a loop that finds any of them. It has five steps and takes about a minute.

1. **Say what you want as verb and noun.** "Stop a service" is `Stop` and `Service`.
2. **Find the command.** `Get-Command -Verb Stop -Noun Service`, or with a wildcard if you are unsure: `Get-Command *service*`.
3. **Read the examples first.** `Get-Help Stop-Service -Examples`. If help is missing, run `Update-Help` or use `-Online`.
4. **Try it safely.** Commands that change things accept `-WhatIf` (show what would happen) and `-Confirm` (ask first). For example `Get-Process -Id $PID | Stop-Process -WhatIf` prints `What if: Performing the operation "Stop-Process" on target "powershell (61136)".` and stops nothing. L03 uses these on files.
5. **Look at the result.** Pipe the output to `Get-Member` to see its properties, then use them in `Where-Object`, `Select-Object` and `Sort-Object`.

Aliases help you type but hide the real name. `Get-Alias -Definition Where-Object` returns `?` and `where`, and `Get-Alias -Definition Get-ChildItem` returns `dir`, `gci` and `ls`. Use aliases at the keyboard; in saved scripts use full names, because aliases differ between machines (L03).

### 5.2 How a pipeline really runs

Each command in a pipeline processes objects as they arrive. A cmdlet may run three phases: **begin** (once, before the first object), **process** (once per object) and **end** (once, after the last object). Because `process` runs per object, objects flow through the pipeline one at a time, and the first object can be fully processed before the second one has even been created. This can be seen directly:

```powershell
1..3 | ForEach-Object { Write-Host "producing $_"; $_ } | ForEach-Object { Write-Host "consuming $_" }
```

```text
producing 1
consuming 1
producing 2
consuming 2
producing 3
consuming 3
```

The producer and consumer take turns. Compare this with storing everything first (`$all = 1..3 | ...` then looping), where all producing would happen before any consuming. Two consequences matter in practice:

- **Memory use stays low** with large inputs because only the current object is in flight. But `Sort-Object` and `Group-Object` must see **all** objects before they can emit anything, so they hold the full set in memory.
- **Place the filter as early as possible.** `Get-ChildItem -Filter *.log | Where-Object Length -gt 10KB` throws away unwanted objects early; `Get-ChildItem | Sort-Object Length | Where-Object ...` sorts everything first and is slower and hungrier. Filter left, sort after.

### 5.3 Making the names match: binding repairs

Piping fails in two typical ways, and both can be fixed on the spot.

**The property has the wrong name.** `Get-Service -Name` has the alias `ServiceName`, so an object with a `ServiceName` property binds. An object with a property called `Svc` does not. The failure message shows what happened: PowerShell converted the whole object to text and used that as a service name.

```powershell
[pscustomobject]@{ Svc = 'Spooler' } | Get-Service
```

```text
Get-Service : Cannot find any service with service name '@{Svc=Spooler}'.
    + CategoryInfo          : ObjectNotFound: (@{Svc=Spooler}:String) [Get-Service], ServiceCommandException
    + FullyQualifiedErrorId : NoServiceFoundForGivenName,Microsoft.PowerShell.Commands.GetServiceCommand
```

The text `@{Svc=Spooler}` is how an object with one property is displayed as a string, a hint that you passed an object where a name was expected. The repair is a calculated property that renames `Svc` to `Name`:

```powershell
[pscustomobject]@{ Svc = 'Spooler' } | Select-Object @{ Name = 'Name'; Expression = { $_.Svc } } | Get-Service | Select-Object Name, Status
```

```text
Spooler Running
```

**The value has the wrong type.** A command expects a number or date and receives text (the CSV case in section 4.7). Cast with `[int]`, `[double]` or `[datetime]` inside a script block or calculated property.

### 5.4 Text tools versus objects: the same task in Bash and PowerShell

Take the opening question: the three biggest `.log` files under `logs`. Bash (Git Bash on the authoring machine) needs three programs and depends on the layout of `wc` output:

```bash
find logs -name '*.log' -exec wc -c {} + | sort -rn | sed -n '2,4p'
```

```text
 65536 logs/web/access-2026-11-01.log
 40960 logs/web/access-2026-11-02.log
 30720 logs/worker/worker-2026-11-02.log
```

`sed -n '2,4p'` skips line 1 because `wc` prints a **total** line first, which sorts to the top; that detail is easy to get wrong. The same task as objects:

```powershell
Get-ChildItem logs -Recurse -File -Filter *.log | Sort-Object Length -Descending | Select-Object -First 3 Name, Length
```

There is no line to skip and no column to find: `Length` is a property. The result is still a set of objects, so you can pass it on to `Export-Csv` or a function. Text tools are not worse; they are excellent for text. Their weakness is that every command re-parses the previous one's output. Use objects when the data has structure, which operations data almost always does. (When you must call a native program that prints text, convert its lines to objects once, with `ConvertFrom-Csv`, `ConvertFrom-Json` or a regular expression; L09 covers this.)

## 6. Real-world engineering examples

These are illustrative scenarios, not reports about real companies.

**Example 1: the disk is filling up.** An alert says the Brewbase log volume is 90 percent full. The engineer runs `Get-ChildItem D:\logs -Recurse -File | Group-Object Extension | Sort-Object Count -Descending`, sees that thousands of `.tmp` files dominate, then re-runs with `Measure-Object Length -Sum` per group to see which extension holds the **bytes**, not just the count. Three short pipelines, no spreadsheet.

**Example 2: who is using the memory.** A server is slow. `Get-Process | Sort-Object WorkingSet64 -Descending | Select-Object -First 5 Name, Id, @{ n = 'MB'; e = { [math]::Round($_.WorkingSet64 / 1MB) } }` ranks processes and shows memory in megabytes. Because the calculated property is an extra column on the same objects, the engineer can add `Where-Object Name -eq 'node'` without changing anything else.

**Example 3: an inventory report for the owner.** The inventory CSV from the stock system is imported with `Import-Csv`, quantities cast to numbers, and items below the reorder level are sorted and exported with `Export-Csv`. The owner opens the file in a spreadsheet. The hand-off format (CSV) was chosen at the last step; nothing in the middle parsed text.

**Example 4: finding the command.** A new engineer needs the number of established connections but does not know the command. `Get-Command *tcp*` leads to `Get-NetTCPConnection` on Windows; `Get-Help Get-NetTCPConnection -Examples` shows the usage; `| Get-Member` reveals the `State` property. This is the whole discovery loop, with no web search.

## 7. Technical demonstration

The task: from the Brewbase log fixture produce a short report per service with the number of files and total kilobytes, largest service first. Build it **one stage at a time**, checking the objects after each stage. That is how experienced people build pipelines.

Set up the fixture (this is exactly what the lab's `setup.ps1` does, so you can run the lab's setup instead of typing this):

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File labs\LAB02_Ten_Operational_Questions_Ten_Pipelines\setup.ps1
Set-Location (Join-Path $env:TEMP 'c07-lab02\data')
```

Stage 1: the source. How many objects, and what are they?

```powershell
$files = Get-ChildItem logs -Recurse -File -Filter *.log
$files.Count
$files[0].GetType().FullName
```

```text
9
System.IO.FileInfo
```

Stage 2: group by service. The group key is the name of the parent folder.

```powershell
$files | Group-Object { $_.Directory.Name } | Select-Object Name, Count | Format-Table -AutoSize
```

```text
Name          Count
----          -----
inventory-api     2
orders-api        3
web               2
worker            2
```

Stage 3: add the total size of each group. `Measure-Object` runs on the group members, which are in the `Group` property, and the sum is divided by `1KB` (1024) and rounded:

```powershell
$files | Group-Object { $_.Directory.Name } |
    Select-Object @{ n = 'Service'; e = { $_.Name } },
                  @{ n = 'Files'; e = { $_.Count } },
                  @{ n = 'KB'; e = { [math]::Round(($_.Group | Measure-Object Length -Sum).Sum / 1KB, 1) } } |
    Sort-Object KB -Descending | Format-Table -AutoSize
```

```text
Service       Files   KB
-------       -----   --
web               2  104
worker            2 30.5
inventory-api     2   18
orders-api        3   13
```

Check the numbers by hand before you trust them. The fixture's web files are 65536 and 40960 bytes: 106496 bytes, which is 104 KB. Worker is 512 + 30720 = 31232 bytes, which is 30.5 KB. Inventory-api is 2048 + 16384 = 18432 bytes (18 KB). Orders-api is 4096 + 8192 + 1024 = 13312 bytes (13 KB). The four rows add up to 165.5 KB, which equals the earlier `Measure-Object` total of 169472 bytes (169472 / 1024 = 165.5). Two independent calculations agree. The `readme.txt` in the web folder (100 bytes) is not counted, because `-Filter *.log` excluded it before the objects were created.

Final stage: the sink. Display for people, or keep for tools:

```powershell
$report = $files | Group-Object { $_.Directory.Name } | Select-Object ... # the stage 3 pipeline without Format-Table
$report | Export-Csv -Path .\service-report.csv -NoTypeInformation
$report | ConvertTo-Json
```

Notice that `Format-Table` was only ever the very last stage, and the `$report` variable holds real objects, which is why both `Export-Csv` and `ConvertTo-Json` work.

## 8. Hands-on lab

**C07-LAB02: Ten operational questions, ten pipelines** (tier: local, free, about 60 to 90 minutes). Full instructions: `labs/LAB02_Ten_Operational_Questions_Ten_Pipelines/README.md`.

Summary: `setup.ps1` builds a fixed Brewbase fixture (log folders and `inventory.csv`) and gives you a starter `answers.ps1` with ten empty functions. Seven questions use the fixture (largest files, files per service, total size, low-stock items, most valuable category, average price per category, service folder names) and three use your own machine (the process using most memory, the number of distinct process names, the longest environment variables). You answer each with a pipeline. `check.ps1` computes every answer a second time with plain loops and compares.

Quick start (any PowerShell, Windows or Linux):

```powershell
cd labs\LAB02_Ten_Operational_Questions_Ten_Pipelines
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\setup.ps1     # use pwsh -File ./setup.ps1 on Linux
# edit the working copy of answers.ps1 (path printed by setup)
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\check.ps1
```

Automation level: **partial**. The scripts are PowerShell, not Bash. They were run on Windows PowerShell 5.1: the unsolved start state fails every check, and the reference solution passes all 12. They have not been run on PowerShell 7 or on Linux, and the Windows-only questions were avoided on purpose so the lab can run on Linux.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `Get-Help` prints "cannot find the Help files for this cmdlet on this computer" | Help is not installed (always true for a fresh PowerShell 7) | Run `Update-Help` (elevated on Windows, or `-Scope CurrentUser` where supported); meanwhile use `-Online` or `Get-Command -Syntax` |
| `Get-Member` says "You must specify an object for the Get-Member cmdlet" | The command returned nothing | Check the first stage alone; the filter may be too strict or the path wrong |
| Output has no property you expected | You piped to `Format-Table` or `Select-Object` earlier and dropped it | Inspect with `Get-Member` after each stage; select properties only at the end |
| `The input object cannot be bound to any parameters for the command` | The piped object has no parameter that accepts it by type or by property name | Select or rename a property so the name matches (section 5.3), or pass the value with a parameter instead of the pipeline |
| `Cannot find any service with service name '@{Svc=Spooler}'` | The whole object was converted to text and used as the value | Use `Select-Object -ExpandProperty` to pass the value, or a calculated property with the parameter's name |
| Sorting numbers gives 10, 12, 15, 30 before 4 | Values imported from CSV are strings | Cast: `Sort-Object { [int]$_.Qty }` |
| CSV output contains `ClassId...`, `pageHeaderEntry` | `Format-Table` or `Format-List` came before `Export-Csv` or `ConvertTo-Csv` | Remove the `Format-*`; use `Select-Object` to choose columns |
| `Where-Object` returns everything, or nothing | A comparison against the wrong type, or `-eq` against a collection | Print one object, check the property type with `Get-Member`, cast the value |
| The pipeline is slow on a big folder | The filter comes after the sort, or `Where-Object` is used for names | Filter early, use `-Filter` on `Get-ChildItem` |
| `$_` is empty or wrong | `$_` is only defined inside the script block of a pipeline command | Use it only in `Where-Object`, `ForEach-Object`, calculated properties and similar |
| Lab check prints `FAIL Q5 ... got  want Beans` | The pipeline returned objects or nothing, not the category name | Add `Select-Object -First 1 -ExpandProperty Name` so the answer is a plain string |

**Debugging the lab check.** Each `FAIL` line shows `got [...]` and `want [...]`. Run the pipeline for that question by itself and print the result with `| Get-Member`. If the lab check reports `(Get-Q4 threw: ...)` the function raised an error: run it directly with `Get-Q4 -Data "$env:TEMP\c07-lab02\data"` to see the full message.

## 10. Best practices

- **Discover before you search the web:** `Get-Command`, `Get-Help -Examples`, then `Get-Member`.
- **Build pipelines one stage at a time** and look at the objects after each stage.
- **Filter left, format right.** Filter as early as possible; use `Format-*` only as the last stage of a display pipeline, and never in a script that returns data.
- **Select properties late.** Dropping properties early removes the data later stages may need.
- **Use `-ExpandProperty`** when you need the value, not an object that holds it.
- **Cast imported text** to numbers and dates before comparing or sorting.
- **Use full cmdlet and parameter names in saved scripts;** keep aliases for the keyboard.
- **Verify counts and totals with an independent calculation** (a hand sum, a second pipeline) before you report them.
- **Try `-WhatIf` on anything that changes state** while you are learning a command.

## 11. Knowledge check

Answers are in `exercises/L02_answers.md`.

1. **(Multiple choice)** Which command lists the properties and methods of the objects a command returns?
   a) `Get-Help`  b) `Get-Member`  c) `Get-Command`  d) `Get-Verb`

2. **(Multiple choice)** In `Get-Process -Name notepad | Stop-Process`, how does the process object reach `Stop-Process`?
   a) ByPropertyName to `-Name`  b) ByValue to `-InputObject`  c) As text parsed from a table  d) It does not; you must use `-Id`

3. **(Conceptual)** Why does `Get-Process | Format-Table Name, Id | Export-Csv p.csv` produce a useless file? What would you write instead?

4. **(Predict the output)** What do the two lines print, and why do they differ?
   ```powershell
   $rows = 'a,9', 'b,10', 'c,100' | ConvertFrom-Csv -Header Name, Qty
   ($rows | Sort-Object Qty).Name -join ''
   ($rows | Sort-Object { [int]$_.Qty }).Name -join ''
   ```

5. **(Scenario)** A CSV has the column `Svc` with service names. `Import-Csv services.csv | Get-Service` fails with "Cannot find any service with service name '@{Svc=Spooler}'". Explain the message and give two fixes.

6. **(Practical)** Write a pipeline that returns only the **names** (plain strings) of the three largest files, any extension, anywhere under `logs`. Then write one that adds a column `MB` rounded to one decimal.

7. **(Calculation)** Using the lab inventory fixture, the Beans rows are 42 at 18.50, 6 at 19.00 and 15 at 14.25. What is the total stock value of the Beans category? Which pipeline pieces would you use to compute it?

8. **(Conceptual)** Explain why `Get-ChildItem logs -Recurse -Filter *.log | Where-Object Length -gt 10KB` is better than `Get-ChildItem logs -Recurse | Sort-Object Length | Where-Object { $_.Name -like '*.log' -and $_.Length -gt 10KB }`. Mention which stages must hold all objects in memory.

9. **(Practical)** You must stop the Windows service `Spooler` but you do not remember the command. Show the discovery steps you would use and the safe first run.

## 12. Practical assignment

**Scenario.** The Brewbase owner asks three questions about the log folder and the stock list: which files are biggest, which service writes the most, and what to reorder. Complete **C07-LAB02**, then write a short note that answers the three questions.

**Requirements.**

1. `answers.ps1` has a pipeline answer for every one of the ten functions; `check.ps1` prints PASS for every check (12 lines).
2. Questions 1 to 7 use only the object pipeline: no `Where-Object` on text lines, no string splitting.
3. No function uses `Format-Table`, `Format-List`, `Write-Host` or `Out-String`.
4. Each CSV-derived number is cast before it is compared, sorted or summed.
5. Add a file `notes.md` that names the three largest log files, the service with the most files, and the items to reorder (those below 10), each with the pipeline you used and a one-line explanation of why the result is trustworthy.
6. In `notes.md`, state one place where you could have used an alias but used the full name, and why.

Acceptance: all checks pass, and the note answers the three questions with numbers that match the fixture. Hints: `exercises/L02_hints.md`. Reference solution: `exercises/L02_solution.md`.

## 13. Lesson summary

- Commands are named Verb-Noun with approved verbs; `Get-Verb` lists them. The verb tells you whether the command only reads or also changes things.
- Discover with `Get-Command` (by noun, verb or module), learn with `Get-Help -Examples`, and inspect results with `Get-Member`. `Update-Help` installs help once.
- A command returns objects: typed things with properties and methods. Properties are typed values such as `Length` (a number), not text.
- The pipeline passes objects one at a time. A command binds an incoming object ByValue (matching type) or ByPropertyName (matching property name); when binding fails, make the names match.
- `Where-Object` filters, `Select-Object` chooses properties or items (`-ExpandProperty` returns the value; calculated properties add columns), `Sort-Object` orders, `Group-Object` groups and `Measure-Object` calculates.
- `Import-Csv` returns strings: cast to numbers or dates before comparing or sorting.
- `Format-*` produces display-only formatting objects and goes last. Use `Export-Csv`, `ConvertTo-Json` or `Out-File` to keep data.
- Verify totals with an independent calculation.

**Next:** C07-L03 moves from commands to places: providers and drives let the same `Get-ChildItem` and `Get-Item` navigate files, the registry, environment variables and certificates, and you will rotate and archive logs safely with `-WhatIf`.

## 14. Further learning

All optional.

- **PowerShell documentation** (Microsoft Learn): the reference for every cmdlet and the `about_` topics such as `about_Pipelines` and `about_Calculated_Properties`. https://learn.microsoft.com/en-us/powershell/
- **PowerShell 101** (Microsoft, Mike F. Robbins): a free online book whose early chapters cover discovery, the pipeline and formatting with many exercises. https://learn.microsoft.com/en-us/powershell/scripting/learn/ps101/00-introduction
- **Under The Wire** (community): free command-line wargames that reward exactly the discovery loop taught here. https://underthewire.tech/ (service availability can vary).
