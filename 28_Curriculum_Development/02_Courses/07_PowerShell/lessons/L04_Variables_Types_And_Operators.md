---
id: C07-L04
course: C07
module: C07-M2
title: Variables, types and operators
level: beginner
type: hands-on
estimated_minutes: 150
prerequisites: [C07-L02]
environment: local
cost: "Free. No accounts and no paid services."
tools: ["Windows PowerShell 5.1 (outputs recorded on build 5.1.26100.9711) or PowerShell 7", "Where a feature exists only in PowerShell 7 the text says so and the example was not run on the authoring machine"]
diagrams: []
labs: [C07-LAB04]
deprecations: []
status: draft
last_reviewed: 2026-11-16
validated_on: null
---

# Variables, types and operators

## 1. Lesson introduction

Brewbase has a text dump of its servers: one line per machine, with a name, an address, a PowerShell version, a commissioning date and a role. The dump has typos. One address reads `10.0.6.300`, one date reads `2026-02-30`, one version reads `7.x`. If you keep everything as text, nothing complains: the bad values sit quietly until a script sorts versions as strings, compares dates as strings, or tries to connect to an address that cannot exist. If you convert each value to the right **type** the moment you read it, the bad ones are caught at the door.

This lesson is about the raw material of every script: **variables** that hold values, **types** that say what a value is, and **operators** that compare and combine values. You will meet the data structures you will use constantly (arrays, hashtables and `[pscustomobject]` records), the rules for quoting strings, the comparison operators with their traps, and how variable **scope** and the automatic variables work.

The lab builds the typed server inventory from the dump and finds every problem on every line.

**The problem this lesson solves:** PowerShell is forgiving. It converts types silently and compares text and numbers in surprising ways. If you do not know the rules you get results that look right and are wrong. Knowing the rules lets you make bad data fail early and loudly.

## 2. Prerequisites

- [C07-L02](L02_Discovery_And_The_Object_Pipeline.md): objects, properties, and `Get-Member`. [C07-L03](L03_Providers_Drives_And_The_File_System.md) helps (encodings, `Get-Content`).
- You have seen a variable in some programming or scripting language.

**Self-check:**

1. What is a property of an object? (A named piece of data on it, such as `Length` on a file.)
2. What type is every value returned by `Import-Csv`? (String.)
3. What does `Select-Object -ExpandProperty Name` return? (The value of the property, not an object containing it.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Use strings, numbers, arrays, hashtables, ordered dictionaries and `[pscustomobject]` appropriately.
2. Apply type accelerators and casting (`[int]`, `[datetime]`, `[version]`, `[ipaddress]`) to validate and convert data.
3. Use comparison, pattern and containment operators correctly, including case sensitivity and `$null` placement.
4. Explain variable scopes and automatic variables such as `$_`, `$?`, `$LASTEXITCODE` and `$PSScriptRoot`.

## 4. Conceptual explanation

### 4.1 Variables and types

A **variable** is a name for a value. It starts with `$` and you assign with `=`: `$port = 443`. You do not declare a type; PowerShell infers it from the value, and the type is a property of the value: `(42).GetType().Name` is `Int32`, `'hi'` is `String`, `1.5` is `Double`, `Get-Date` is `DateTime`, `$true` is `Boolean`.

You can also **constrain** a variable's type by putting a type in square brackets before its name. After that, every assignment is converted to that type or fails:

```powershell
[int]$count = 5
$count = '7'              # the text is converted: $count is the number 7
$count.GetType().Name     # Int32
$count = 'abc'            # error
```

```text
Int32
Cannot convert value "abc" to type "System.Int32". Error: "Input string was not in a correct format."
```

A constrained variable is a cheap safety net: `[int]$port` can never silently hold the text `'abc'`. Type names in square brackets are called **type accelerators** (shortcuts for .NET type names): `[int]`, `[string]`, `[double]`, `[bool]`, `[datetime]`, `[version]`, `[ipaddress]`, `[timespan]`, `[regex]`, `[pscustomobject]`, `[ordered]` and many more. `[psobject].Assembly.GetType('System.Management.Automation.TypeAccelerators')::Get` lists them all.

Variable names are case-insensitive: `$Name` and `$name` are the same variable. Curly braces allow unusual names (`${my var}`), and `Get-Variable` and `Remove-Variable` manage them by name.

### 4.2 Casting and conversion rules

A **cast** converts a value to another type: `[int]'42'` gives the number 42. Casting is how you validate input, and PowerShell applies it **automatically** in expressions according to the type of the **left** operand. That is the source of classic surprises:

```powershell
[int]'42' + 1        # 43   (explicit cast, then number addition)
'42' + 1             # 421  (left side is text: the 1 becomes "1", result is text)
1 + '42'             # 43   (left side is a number: "42" becomes 42)
```

Casting to `[int]` rounds rather than truncates, and it rounds halves to the **nearest even** number ("banker's rounding"). Recorded results:

```powershell
[int]'3.7'                                         # 4
[int]3.5                                           # 4
[int]2.5                                           # 2   (nearest even, not 3)
[math]::Round(2.5)                                 # 2   (same rule)
[math]::Round(2.5, [MidpointRounding]::AwayFromZero)   # 3
```

If your report must round halves up, say so explicitly with `MidpointRounding`. The conversions you will use most in operations:

- **`[datetime]`** parses dates. `[datetime]'2026-11-16'` works, and `.AddDays(30)` returns `2026-12-16`. The cast uses the invariant culture, so the `yyyy-MM-dd` form is safe everywhere. Displaying a `DateTime` uses the **machine's culture** (this machine printed `30-06-2024 00:00:00`), so format dates explicitly with `.ToString('yyyy-MM-dd')` or `-f` before writing a report.
- **`[version]`** compares version numbers numerically: `[version]'7.6.10' -gt [version]'7.6.9'` is `True`, while the same comparison of the text values is `False` (because `'1'` sorts before `'9'`). A version needs at least two parts: `[version]'7'` and `[version]'7.x'` both fail.
- **`[ipaddress]`** parses IPv4 and IPv6 addresses and has `AddressFamily`. It rejects `10.0.6.300` with "An invalid IP address was specified", but **accepts the shorthand `10.1` as `10.0.0.1`**. If your data requires four dotted parts, check that yourself.

### 4.3 Validate without exceptions: TryParse

A cast that fails throws an error. Inside a loop over thousands of lines you would rather ask "is this valid?" than catch exceptions. Every .NET type that you can parse has a **TryParse** method that returns `True` or `False` and puts the result in a variable you pass with `[ref]`:

```powershell
$ip = $null
[ipaddress]::TryParse('10.0.6.300', [ref]$ip)    # False
[ipaddress]::TryParse('::1', [ref]$ip)           # True
$ip.AddressFamily                                # InterNetworkV6
[datetime]::TryParseExact('2026-02-30', 'yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture, 'None', [ref][datetime]::MinValue)   # False
```

`TryParseExact` is the right tool for dates when you know the format, because it also checks that the date really exists (February has no 30th). `[version]::TryParse` works the same way. The lab uses all three.

### 4.4 Strings: quotes, expansion and formatting

PowerShell has two quote styles and the difference matters.

- **Single quotes** are literal: nothing inside is interpreted. `'single: $name:$port'` prints exactly that.
- **Double quotes** are **expandable**: `$variable` is replaced by its value, and the backtick `` ` `` escapes the next character. `"double: $name`:$port"` prints `double: web01:443`.

The colon after `$name` needs the backtick because `$name:` would be read as a scope or drive qualifier. Use `$(...)`, a **subexpression**, for anything more than a plain variable (a property, a method call or an expression):

```powershell
"expr: $($name.ToUpper()) has $($port + 1) next"     # expr: WEB01 has 444 next
"prop: $((Get-Item Env:OS).Name)"                    # prop: OS
```

Without `$( )`, `"$srv.Name"` expands `$srv` and then prints the text `.Name`: a very common mistake. To include a quote character, double it inside single quotes (`'it''s'`) or use the backtick in double quotes (``"say `"hi`""``).

A **here-string** is a multi-line string. `@"` ... `"@` expands variables, `@'` ... `'@` does not. The closing marker must be at the start of its line:

```powershell
$here = @"
Server: $name
Port:   $port
"@
```

```text
Server: web01
Port:   443
```

The **format operator `-f`** puts values into numbered placeholders and controls their format. It is the cleanest way to build report lines:

```powershell
'{0,-8}|{1,6}|' -f 'ab', 7                 # ab      |     7|   (left-align 8, right-align 6)
'{0:N2} {1:P0} {2:F1} {3:X}' -f 1234.567, 0.256, 3.14159, 255    # 1,234.57 26% 3.1 FF
'{0:yyyy-MM-dd}' -f [datetime]'2026-11-16' # 2026-11-16
```

`N2` is a number with thousands separators and two decimals, `P0` a percentage, `F1` fixed with one decimal, `X` hexadecimal. Number formats also depend on the culture (a comma or a point for decimals); when exact output matters, use the invariant culture. (A currency format `C2` printed an unexpected symbol on the authoring console: avoid it in logs.)

### 4.5 Arrays, hashtables and records

**Arrays** hold a list of values: `$a = @(1, 2, 3)` or just `$a = 1, 2, 3`. Index from 0; negative indexes count from the end; ranges slice:

```powershell
$a = @(1,2,3)
$a.Length; $a[0]; $a[-1]; $a[1..2] -join ','     # 3  1  3  2,3
```

An array has a **fixed size**. `$a += 4` does not add to it: it builds a **new** array one element longer and copies everything. For large data that is very slow, as a real measurement on the authoring machine shows. Adding 20,000 numbers three ways:

```text
+= : 22891 ms; List: 53 ms; assign: 46 ms
counts: 20000 20000 20000
```

The first is `$x += $i` in a loop, the second is `[System.Collections.Generic.List[int]]` with `.Add($i)`, the third assigns the output of the loop (`$z = foreach (...) { $i }`). The absolute times vary with machine and antivirus, but the ratio, hundreds of times, does not. Use the second or third form. A fixed-size array rejects `.Add`: `Exception calling "Add" with "1" argument(s): "Collection was of a fixed size."`.

**Hashtables** map keys to values and look up by key very quickly: `$h = @{ web01 = 'web'; db01 = 'db' }`. Read with `$h['db01']` or `$h.db01`; test with `$h.ContainsKey('db01')`; add with `$h['new'] = 'x'`; remove with `.Remove('new')`. A plain hashtable does **not keep order**. To keep the order you wrote, create an **ordered dictionary** with `[ordered]@{ ... }`: its type is `System.Collections.Specialized.OrderedDictionary`, and its keys come back as written (`web01,db01,api01` in the test). Looking up a missing key returns `$null`, not an error.

**`[pscustomobject]`** is the standard way to create a record with named properties; you already used it in L02:

```powershell
$srv = [pscustomobject]@{ Name = 'web01'; Port = 443; Tags = @('web','prod') }
$srv.Port                      # 443
$srv | Add-Member -NotePropertyName Owner -NotePropertyValue 'ops'
$srv | ConvertTo-Json -Compress
```

```text
{"Name":"web01","Port":443,"Tags":["web","prod"],"Owner":"ops"}
```

Use `[pscustomobject]` for records you return from functions (they work with `Sort-Object`, `Format-Table`, `Export-Csv` and `ConvertTo-Json`); use hashtables for lookups and for splatting (L06). The `[pscustomobject]@{ ... }` literal keeps the property order you wrote. A plain hashtable stored in a variable does not, so if you build the record step by step, build an `[ordered]` hashtable and cast it with `[pscustomobject]` at the end.

### 4.6 Operators: comparison, pattern, containment and type

PowerShell does not use `==` or `>`; it uses named operators that start with a dash. Because `>` means "redirect output to a file", writing `if ($a > 5)` silently creates a file called `5`. The operators:

| Group | Operators | Notes |
|---|---|---|
| Equality and order | `-eq -ne -gt -ge -lt -le` | Case-insensitive for text by default; the type of the **left** side decides the conversion |
| Case-sensitive | `-ceq -cne -clike -cmatch` | Add `c` for case-sensitive, `i` (`-ieq`) to say "insensitive" explicitly |
| Wildcard | `-like -notlike` | `*` any characters, `?` one character |
| Regular expression | `-match -notmatch` | Fills `$Matches` on success; works on strings |
| Containment | `-contains -notcontains` (collection on the left), `-in -notin` (value on the left) | Membership of a whole element |
| Type | `-is -isnot -as` | Test or convert a type |
| Logic | `-and -or -not -xor`, and `!` | |

Recorded results:

```powershell
'abc' -eq 'ABC'               # True   (case-insensitive)
'abc' -ceq 'ABC'              # False
'abc' -like 'a*'              # True
'abc' -match '^a(b)c$'        # True
$Matches[1]                   # b      (the first capture group)
1,2,3 -contains 2             # True   (collection on the left)
2 -in 1,2,3                   # True   (value on the left)
'x' -in 'a','b'               # False
'a' -is [string]              # True
'5' -as [int]                 # 5
'x' -as [int]                 # nothing ($null): -as never throws
```

Choose the operator by the question you are asking. "Is this value one of these allowed roles?" is `$role -in $roles`, which reads naturally and is what the lab uses. `-contains` has the collection on the left (`$roles -contains $role`) and is the opposite way round; mixing them up is a common bug, and the compare "does the text contain this word?" is neither: use `-like '*word*'`, `-match 'word'`, or the string method `.Contains('word')`.

**Comparing with `$null`: put `$null` on the left.** When the left side of `-eq` is a collection, the operator **filters** it and returns the matching elements instead of `True` or `False`. On the authoring machine:

```powershell
$arr = @(1, $null, 2)
@($arr -eq $null).Count          # 1: the result is the matching element, not a Boolean
if ($arr -eq $null) { ... }      # the result is one $null element, which is falsy: wrong test
if ($null -eq $arr) { ... }      # False, because $arr is not null: right test
$empty = @()
$empty -eq $null                 # nothing: an empty result is falsy, but $empty is not $null
$null -eq $empty                 # False
```

Writing `$null -eq $x` makes the comparison a plain test for "is it null?" whatever `$x` holds, and PSScriptAnalyzer warns when you write it the other way (L13).

**Truthiness.** In `if` and `while`, values convert to Boolean: `$null`, `0`, `''` (empty string) and `@()` (empty array) are false; most other values are true. Two traps recorded on the authoring machine: the string `'0'` is **true** (it is a non-empty string), and an array with a single element takes that element's truth, so `@(0)` is false although `@(0,0)` is true. Test explicitly (`$list.Count -gt 0`, `$text -ne ''`) when it matters.

**Logic operators** short-circuit: in `$a -and $b`, `$b` is not evaluated if `$a` is false. Use that to guard: `$value -and $value.Length -gt 3`.

### 4.7 Scope and automatic variables

A **scope** is the region in which a variable name is visible. There is a **global** scope (your session), a **script** scope (one running script file) and a **local** scope (the current function or script block). Rules: reading looks up from the current scope outward; **assigning creates a new variable in the current scope** and never changes the outer one. That is why assigning inside a function does not change the caller's variable:

```powershell
$v = 'global'
function Show-Scope { $v = 'local'; "inside: $v" }
Show-Scope; "outside: $v"
function Set-Global { $script:v = 'changed' }
Set-Global; "after Set-Global: $v"
```

```text
inside: local
outside: global
after Set-Global: changed
```

The `$script:v` form names the scope explicitly (also `$global:v` and `$local:v`). Prefer returning values from functions to changing outer variables; reach for `$script:` only for configuration shared by one script. A script block that runs on **another** computer, in a job or in a parallel runspace cannot see your variables at all; the `$using:` prefix copies a value in (`"$using:prefix"`). It is needed for remoting (L14, L15), background jobs and `ForEach-Object -Parallel` (L05).

**Automatic variables** are set by PowerShell itself. The ones you must know:

| Variable | Meaning |
|---|---|
| `$_` or `$PSItem` | The current object in a pipeline script block (`Where-Object`, `ForEach-Object`, calculated properties) |
| `$?` | `True` if the last command succeeded, `False` if it failed |
| `$LASTEXITCODE` | The exit code of the last **native** program (`cmd.exe`, `git`, `ping`); not set by cmdlets |
| `$PSScriptRoot` | The folder that contains the running script file (empty at the prompt) |
| `$PSCommandPath` | The full path of the running script |
| `$PID` | The process ID of this PowerShell |
| `$null`, `$true`, `$false` | Constants |
| `$Error` | The list of recent errors, newest first |
| `$args` | Unnamed arguments of a script or function (L06 uses named parameters instead) |
| `$PSVersionTable`, `$HOME`, `$PWD`, `$PROFILE`, `$env:NAME` | Version, home folder, current folder, profile path, environment variables |

`$?` and `$LASTEXITCODE` answer different questions, and the difference is visible:

```powershell
Get-Item .\nonexistent -ErrorAction SilentlyContinue; "? after failed cmdlet: $?"      # False
Get-Item $env:TEMP | Out-Null;                       "? after ok cmdlet: $?"          # True
cmd.exe /c exit 3; "LASTEXITCODE: $LASTEXITCODE; ?: $?"                               # 3; False
cmd.exe /c exit 0; "LASTEXITCODE: $LASTEXITCODE; ?: $?"                               # 0; True
```

Check `$LASTEXITCODE` after native programs, because a failed `git` or `robocopy` does not raise a PowerShell error by itself. L08 covers this in depth. Use `$PSScriptRoot` instead of a hard-coded folder to find files that ship with a script: `Join-Path $PSScriptRoot 'config.json'`.

### 4.8 What changed in PowerShell 7: ternary, null-coalescing, null-conditional and chains

PowerShell 7 adds operators that make short code shorter. **None of these work in Windows PowerShell 5.1**; the parser rejects them. These are real error messages from 5.1:

```text
$x ?? 1              -> Unexpected token '??' in expression or statement.
$true ? 1 : 2        -> Unexpected token '?' in expression or statement.
Get-Date && Get-Date -> The token '&&' is not a valid statement separator in this version.
```

In PowerShell 7 (these were **not run** on the authoring machine; check them on your 7 install):

```powershell
$role = $x ?? 'unknown'               # null-coalescing: use 'unknown' only when $x is $null
$x ??= 'unknown'                      # assign only if $x is currently $null
$label = $count -gt 0 ? 'some' : 'none'    # ternary: condition ? if-true : if-false
${config}?.Name                       # null-conditional: $null instead of an error when $config is $null
git fetch && git pull                 # run the second only if the first succeeded (L05)
```

Why the curly braces in `${config}?.Name`? Because `?` can be part of a variable name, `$config?.Name` would be read as a variable called `config?`. The ternary operator is best kept to short, simple choices; a nested ternary is harder to read than an `if`. If a script must run on both editions, avoid these operators or guard the whole file with `#Requires -Version 7.0` (L01).

## 5. Architecture and working principles

### 5.1 Parse at the boundary, then work with typed objects

Data enters your script from outside: a file, a CSV, an API, a user. At that **boundary** everything is text. The pattern that keeps scripts correct is:

1. **Parse** each field into its proper type, once, where the data enters.
2. **Reject or report** what cannot be parsed, with enough detail for a human to fix the source (line number, field, value).
3. **Work with typed objects** everywhere else. Inside the script you compare versions as versions, dates as dates and addresses as addresses, so none of the text-comparison traps of section 4.2 can occur.

The lab follows exactly this. Each line becomes a `[pscustomobject]` whose properties have real types. After that `$_.Version -lt [version]'7.6'` is a numeric comparison and `Sort-Object Commissioned` is a date sort, with no extra effort.

### 5.2 Cast or TryParse?

| Situation | Use | Why |
|---|---|---|
| The value is trusted and a failure means a bug | A cast: `[int]$x` | A bad value stops the script with a clear error |
| Many untrusted values, bad ones are normal | `TryParse` / `TryParseExact` | No exception per bad value; you decide what to do |
| You need to know the exact format of a date | `TryParseExact` with the format | Rejects dates that exist in another format and dates that do not exist at all |
| Optional conversion where `$null` is an acceptable answer | `-as` | Returns `$null` instead of throwing |

Two rules from the lab data: `[ipaddress]` accepts `10.1`, so validate the number of parts yourself; and **collect all problems of a line before rejecting it**. A line with a bad version *and* a bad date should report both, so that the person who fixes the source fixes it once.

### 5.3 Choosing a data structure

| You have | Use | Reason |
|---|---|---|
| A list of similar values, read mostly | An array, or the output of a pipeline/foreach | Simple, streams with the pipeline |
| A list you build item by item in a loop | `[System.Collections.Generic.List[type]]` | `.Add()` is fast; `+=` copies the whole array every time |
| Lookups by name | A hashtable, or `[ordered]` if the order matters | Constant-time lookup, `ContainsKey` |
| One record with named fields | `[pscustomobject]` | Works with the whole object pipeline and `ConvertTo-Json` |
| A fixed set of allowed values | An array tested with `-in` | `$role -in $roles` is the readable membership test |

## 6. Real-world engineering examples

These are illustrative scenarios, not reports about real companies.

**Example 1: the version that sorted wrong.** A report lists servers by PowerShell version. Sorted as text, `7.6.10` appears before `7.6.9` and the newest server looks like the oldest. After converting the field to `[version]` the order is correct. The same conversion lets the script find everything below a minimum version with one `-lt`.

**Example 2: the date that did not exist.** An import accepted `2026-02-30` as text for months. When a report later cast it to `[datetime]`, the entire job failed. Validating with `TryParseExact` at the boundary would have rejected the one bad line on the day it arrived.

**Example 3: the loop that took an hour.** A script collected 200,000 results with `$results += $item`. Each iteration copied the growing array, and the job took far longer than the work itself. Replacing the array with a `List` (or assigning the loop's output) cut it to seconds. The measurement in section 4.5 shows the same pattern at a small scale.

**Example 4: the silent default.** A deployment script took `$env:TARGET` and used `if ($env:TARGET -eq 'prod')`. On a machine where the variable was unset the comparison was false, and the script treated the machine as non-production. The fix: test for `$null` explicitly (`if ($null -eq $env:TARGET) { throw ... }`) and compare against an allowed list with `-in`.

## 7. Technical demonstration

The task: turn one line of the dump into a typed record, then see how each bad line fails. Work interactively in a terminal.

**Step 1: split and trim.**

```powershell
$line = 'web01     | 10.0.4.11  | 7.6.10          | 2026-03-02 | web'
$f = @($line -split '\|' | ForEach-Object { $_.Trim() })
$f.Count
$f -join ' / '
```

The text is split at the vertical bar (`\|` because `|` is special in a regular expression), and `.Trim()` removes the padding. There are 5 fields: `web01 / 10.0.4.11 / 7.6.10 / 2026-03-02 / web`.

**Step 2: convert.**

```powershell
$rec = [pscustomobject]@{
    Name         = $f[0]
    Address      = [ipaddress]$f[1]
    Version      = [version]$f[2]
    Commissioned = [datetime]$f[3]
    Role         = $f[4]
}
$rec | Get-Member -MemberType NoteProperty | Select-Object Name, @{ n = 'Type'; e = { $_.Definition.Split(' ')[0] } }
```

`Get-Member` lists the properties alphabetically with their types: `Address ipaddress`, `Commissioned datetime`, `Name string`, `Role string`, `Version version`. Now use them:

```powershell
$rec.Version -gt [version]'7.6'                 # True
$rec.Commissioned.AddDays(30).ToString('yyyy-MM-dd')    # 2026-04-01
$rec.Address.AddressFamily                      # InterNetwork
```

**Step 3: see the bad lines fail.** Each of these was run on the authoring machine:

```powershell
try { [ipaddress]'10.0.6.300' } catch { $_.Exception.Message }
try { [datetime]'2026-02-30' } catch { 'datetime: failed' }
try { [version]'7.x' } catch { 'version: failed' }
[ipaddress]'10.1' | Select-Object -ExpandProperty IPAddressToString
```

```text
Cannot convert value "10.0.6.300" to type "System.Net.IPAddress". Error: "An invalid IP address was specified."
datetime: failed
version: failed
10.0.0.1
```

The last line is the trap: `10.1` passed. Add the rule "four dotted parts or a colon" and use `TryParse`:

```powershell
$ip = $null
$ok = ($address.Contains(':') -or $address.Split('.').Count -eq 4) -and [ipaddress]::TryParse($address, [ref]$ip)
```

**Step 4: the result of the whole file.** With the lab's reference solution the seven valid servers print, sorted by commissioning date then name (dates shown in the machine's culture; the lab formats them with `ToString('yyyy-MM-dd')`), and the invalid lines are explained:

```text
Name      Address   Version        Commissioned        Role
----      -------   -------        ------------        ----
db01      10.0.6.31 5.1.26100.9711 30-06-2024 00:00:00 db
build01   10.0.8.61 7.6.10         09-09-2025 00:00:00 build
api01     10.0.5.21 7.4.22         15-11-2025 00:00:00 api
api02     10.0.5.22 7.4.22         15-11-2025 00:00:00 api
web01     10.0.4.11 7.6.10         02-03-2026 00:00:00 web
web02     10.0.4.12 7.6.10         02-03-2026 00:00:00 web
monitor01 ::1       7.6.10         05-05-2026 00:00:00 monitor

LineNumber Name     Reason
---------- ----     ------
         7 cache01  address '10.0.6.300' is not a full IPv4 or IPv6 address
         9 queue01  version '7.x' is not major.minor[.build[.revision]]; commissioned '2026-02-30' is not a real date in yyyy-MM-dd
        10 worker01 commissioned '2026-13-01' is not a real date in yyyy-MM-dd
        13 edge01   address '10.1' is not a full IPv4 or IPv6 address
        14 rogue01  role 'toaster' is not one of the allowed roles
        15          fields: expected 5 fields separated by |, found 1
```

Check the counts by hand: the file has 13 non-comment lines after removing the one blank line, namely 12 with separators and 1 without. Seven are valid and six are not, and 7 + 6 = 13. Line numbers include the comment (line 1) and the blank line (line 8). `queue01` appears once with **two** problems, which is why "collect all problems first" matters.

## 8. Hands-on lab

**C07-LAB04: Build a server inventory object model** (tier: local, free, about 60 to 90 minutes). Full instructions: `labs/LAB04_Build_A_Server_Inventory_Object_Model/README.md`.

Summary: you receive `servers.txt` and a starter `inventory.ps1`. You write `Import-ServerInventory -Path` so that it returns typed servers (sorted), every rejected line with its reasons, and an `[ordered]` index by name. `check.ps1` runs your function and verifies the counts, the property types, the order, the index and the explanations.

Quick start (any PowerShell):

```powershell
cd labs\LAB04_Build_A_Server_Inventory_Object_Model
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\setup.ps1
# edit inventory.ps1 in the temp folder, then
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\check.ps1
```

Automation level: **partial**. The scripts are PowerShell, not Bash. On Windows PowerShell 5.1 the empty starter fails and the reference solution passes all 18 checks. They have not been run on PowerShell 7 or Linux.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `if ($a > 5)` creates a file named `5` | `>` is output redirection | Use `-gt` |
| `'42' + 1` gives `421` | The left operand is text, so `+` joins strings | Cast: `[int]'42' + 1`, or put a number on the left |
| `"$srv.Name"` prints `@{...}.Name` | Only the variable expands, not the property | `"$($srv.Name)"` |
| `"$name:$port"` fails or prints nothing | `$name:` is read as a scope or drive qualifier | ``"$name`:$port"`` or `"${name}:$port"` |
| `7.6.10` sorts before `7.6.9` | Version compared or sorted as text | Cast to `[version]` |
| `[int]2.5` gives 2 | Banker's rounding to the nearest even number | `[math]::Round($x, [MidpointRounding]::AwayFromZero)` |
| `[ipaddress]'10.1'` is accepted | .NET accepts the shorthand | Require four dotted parts (or a colon) and use `TryParse` |
| Date shows `30-06-2024 00:00:00` on one machine and another format elsewhere | Display uses the machine culture | Format with `.ToString('yyyy-MM-dd')` or `-f` |
| `$arr -eq $null` does not test for null | With a collection on the left, `-eq` filters | `$null -eq $arr` |
| `if ($list)` is false for a list holding `0` | One-element arrays take the element's truth | `if ($list.Count -gt 0)` |
| Function changes nothing outside | Assignment creates a local variable | Return the value; or use `$script:` deliberately |
| `$using:x` error at the prompt | `$using:` is valid only in remote, job and parallel script blocks | Use plain `$x` elsewhere |
| `Exception calling "Add" ... "Collection was of a fixed size."` | Arrays cannot grow | Use a `List`, or build with `@(foreach ...)` |
| `$x ?? 1` error "Unexpected token '??'" | You are running Windows PowerShell 5.1 | Use PowerShell 7 or write an `if` |
| A hashtable prints in a different order each run | Plain hashtables are unordered | Use `[ordered]@{}` |

**Debugging the lab check.** A line such as `FAIL servers sorted by Commissioned then Name got [...]` shows your order; compare with `db01, build01, api01, api02, web01, web02, monitor01`. If `every server has typed properties` fails, run `$inv.Servers[0] | Get-Member` and look at each property's type. `Import-ServerInventory threw: ...` shows the exception text; reproduce it on one line of the data.

## 10. Best practices

- **Parse at the boundary** into the right types, report bad data with line, field and value, and keep typed objects inside the script.
- **Constrain variables** that must hold one type (`[int]$port`).
- **Use `TryParse` for untrusted data**, `TryParseExact` for dates with a known format.
- **Put `$null` on the left** of comparisons, and test collections with `.Count`.
- **Use `-in` and `-notin`** for allowed-value lists; `-like` or `-match` for text patterns.
- **Single quotes by default;** double quotes only when you need expansion, and `$( )` for anything but a plain variable.
- **Build reports with `-f`** and explicit formats, not with culture-dependent default output.
- **Grow collections with a `List` or by assigning loop output,** never with `+=` in a big loop.
- **Return values from functions;** avoid changing outer variables.
- **Check `$LASTEXITCODE`** after native programs.
- **Do not use 7-only operators** in scripts that must also run on 5.1, or require 7 explicitly.

## 11. Knowledge check

Answers are in `exercises/L04_answers.md`.

1. **(Multiple choice)** What does `'5' + 3` return?
   a) `8`  b) `53`  c) an error  d) `$null`

2. **(Multiple choice)** Which expression is the correct test that `$role` is one of the allowed roles in `$roles`?
   a) `$roles -contains $role` and `$role -in $roles` are both correct  b) only `-contains`  c) only `-in`  d) `$role -eq $roles`

3. **(Predict the output)** What does each line print, and why?
   ```powershell
   [int]2.5
   [math]::Round(3.5)
   '7.6.10' -gt '7.6.9'
   [version]'7.6.10' -gt [version]'7.6.9'
   ```

4. **(Predict the output)** Given `$arr = @(1, $null, 2)`, explain what `$arr -eq $null` returns and why `$null -eq $arr` is the right test. What does `@(0)` do in an `if`?

5. **(Scenario)** `Import-Csv servers.csv` has a `Version` column and you must list servers older than 7.6. A colleague writes `Where-Object { $_.Version -lt '7.6' }`. Explain what goes wrong (give an example that fails) and write a correct version.

6. **(Scenario)** The line `queue01 | 10.0.7.41 | 7.x | 2026-02-30 | queue` is read into a typed record. Which fields are invalid and why? Write the checks that would report **both** problems at once, using `TryParse`.

7. **(Practical)** Write a function `Add-One` that tries to increase an outer variable `$counter` by one by assigning to it inside the function. Explain why `$counter` does not change, then show two correct approaches.

8. **(Calculation)** Format the number 1234.567 with thousands separators and two decimals, and the value 0.256 as a percentage with no decimals, in one `-f` expression. What are the two results?

9. **(Practical)** Without running it, predict the result of `$h = [ordered]@{ web01 = 'web'; db01 = 'db' }; $h[1]; $h.Keys -join ','`. Then say what is different with a plain `@{}`.

## 12. Practical assignment

**Scenario.** The Brewbase platform team keeps a text dump of its servers that other scripts read. You are asked to make it reliable: every record typed, every problem reported precisely. Complete **C07-LAB04** and add a short note.

**Requirements.**

1. `Import-ServerInventory -Path` returns one object with `Servers`, `Invalid` and `Index`.
2. Every valid server has typed properties: `Name` and `Role` strings, `Address` `[ipaddress]`, `Version` `[version]`, `Commissioned` `[datetime]`.
3. Servers are sorted by `Commissioned` (oldest first) then `Name`, and `Index` is an `[ordered]` dictionary in the same order.
4. Every invalid line appears once in `Invalid` with its line number, its name when it has one, the original text and **all** its problems in `Reason`.
5. Addresses are validated as full IPv4 (four parts) or IPv6; versions and dates with `TryParse`/`TryParseExact`; roles with `-in`.
6. No `+=` is used to grow an array, and `$null` is never on the right of a comparison.
7. `check.ps1` prints PASS for all 18 checks.
8. A note (`notes.md`, 100 to 150 words) explains one conversion that would have succeeded with a plain cast but is wrong for this data (the `10.1` address is the example), and one place where culture could change what your script prints.

Acceptance: all checks pass and the note shows you understand why casts alone are not validation. Hints: `exercises/L04_hints.md`. Reference solution: `exercises/L04_solution.md`.

## 13. Lesson summary

- Variables hold typed values; constrain with `[int]$x`. Type accelerators and casts convert and validate; `TryParse` validates without exceptions, `TryParseExact` checks real dates and formats.
- Casts round to the nearest even number; the left operand's type decides conversions (`'42' + 1` is `421`); compare versions as `[version]`, not text.
- Single quotes are literal, double quotes expand variables, `$( )` evaluates expressions, here-strings span lines, `-f` formats values.
- Arrays are fixed size (`+=` copies; use a `List`), hashtables look up by key, `[ordered]` keeps order, `[pscustomobject]` is the record type.
- Operators are named (`-eq`, `-like`, `-match`, `-in`, `-contains`, `-is`, `-as`); text comparison ignores case unless you add `c`; put `$null` on the left; `-eq` filters collections.
- Assignment creates a variable in the current scope; `$script:` and `$global:` name scopes; `$using:` passes values to remote, job and parallel blocks. `$?` is the last command's success, `$LASTEXITCODE` a native program's exit code, `$PSScriptRoot` the script's folder.
- `??`, `??=`, `?:`, `?.`, `&&` and `||` exist only in PowerShell 7.

**Next:** C07-L05 uses these building blocks in control flow: `if`, `switch`, loops, `ForEach-Object -Parallel` and the `&&`/`||` chain operators, to health-check twenty endpoints quickly.

## 14. Further learning

All optional.

- **PowerShell documentation** (Microsoft Learn): the `about_` topics on operators, comparison operators, quoting rules, hash tables, scopes and automatic variables. https://learn.microsoft.com/en-us/powershell/
- **PowerShell 101** (Microsoft, Mike F. Robbins): a free online book covering variables, types, arrays and hash tables with exercises. https://learn.microsoft.com/en-us/powershell/scripting/learn/ps101/00-introduction
- **Learn X in Y minutes: PowerShell** (community): a compact syntax tour that is useful for quick reference. https://learnxinyminutes.com/
