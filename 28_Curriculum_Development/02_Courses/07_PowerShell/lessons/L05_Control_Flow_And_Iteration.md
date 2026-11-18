---
id: C07-L05
course: C07
module: C07-M2
title: Control flow and iteration
level: beginner
type: hands-on
estimated_minutes: 120
prerequisites: [C07-L04]
environment: local
cost: "Free. No accounts and no paid services."
tools: ["Windows PowerShell 5.1 (outputs recorded on build 5.1.26100.9711)", "PowerShell 7 for ForEach-Object -Parallel and the && / || operators: those examples are marked and were NOT run on the authoring machine"]
diagrams: []
labs: [C07-LAB05]
deprecations: []
status: draft
last_reviewed: 2026-11-16
validated_on: null
---

# Control flow and iteration

## 1. Lesson introduction

Every Brewbase service exposes a health endpoint: a URL that answers `200` when the service is fine. The operations team has a list of twenty of them. Checking them one after another with a loop works, but the loop has a hidden cost: if five endpoints answer slowly (1.5 seconds each) and four more do not answer at all (about 2 seconds each in the lab, while Windows retries the connection), the whole run takes over twelve seconds, and almost all of that time is spent **waiting**, not working. A person watching the screen thinks the script has hung. With forty endpoints it would be half a minute.

This lesson teaches the statements that decide **which** code runs (`if`, `switch`) and **how many times** it runs (`foreach`, `for`, `while`, `do`), and then the technique that fixes the waiting problem: running independent work at the same time with `ForEach-Object -Parallel`, and measuring whether it helped with `Measure-Command`. You will also learn the `&&` and `||` operators that run a second command only if the first one succeeded or failed.

In the lab you classify the twenty endpoints as *healthy*, *slow* or *failed* with a `switch`, time the run, and compare the sequential loop with the parallel one.

**The problem this lesson solves:** a script that handles one item correctly is easy. A script that handles a hundred items, treats each kind of item differently, stops at the right moment and finishes in reasonable time needs control flow. Choosing the wrong loop, or using one that behaves differently from what you expect (a `break` that silently ends your whole script, a `switch` that matches twice), is one of the most common causes of scripts that "almost work".

## 2. Prerequisites

- [C07-L04](L04_Variables_Types_And_Operators.md): variables, arrays, `[pscustomobject]`, comparison operators (`-eq`, `-like`, `-match`, `-in`), `$null` on the left, scopes and `$using:`.
- [C07-L02](L02_Discovery_And_The_Object_Pipeline.md): the pipeline, `Where-Object` and `ForEach-Object` at a basic level, and `$_`.
- A PowerShell prompt: Windows PowerShell 5.1 is enough for everything except the parallel sections (PowerShell 7 is needed for those).

**Self-check:**

1. What does `$null -eq $x` do that `$x -eq $null` might not? (It always gives a true/false answer; with an array on the left `-eq` filters instead.)
2. What does `$_` mean inside the script block of `ForEach-Object`? (The current pipeline object.)
3. Why is `$list += $item` inside a big loop slow? (It builds a new array every time.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Write conditional logic with `if`, `elseif`, `else` and `switch` (including `-Regex` and `-Wildcard`).
2. Choose between the `foreach` statement, `ForEach-Object`, `for`, `while` and `do` loops for a task.
3. Run independent work in parallel with `ForEach-Object -Parallel` and measure the effect.
4. Chain native and PowerShell commands with `&&` and `||` based on success.

**Where these appear in the lab.** Objective 1 is the `switch` that classifies each endpoint. Objective 2 is the loop that visits all twenty rows. Objective 3 is the `-Parallel` rewrite and the runtime comparison. Objective 4 is in the knowledge check and the assignment.

## 4. Conceptual explanation

### 4.1 Conditions: what counts as true

Every control-flow statement asks a question and acts on the answer. The question is an expression, and PowerShell converts the result to true or false. Learn these rules, because they cause real bugs.

| Value | Treated as | Note |
|---|---|---|
| `$true`, any non-zero number, any non-empty string | true | even the text `'false'` is true |
| `$false`, `0`, `''` (empty string), `$null` | false | |
| an empty array `@()` | false | |
| an array with one element | the truth of that element | `@(0)` is false |
| an array with two or more elements | true | even `@(0, 0)` |

Running the rules (Windows PowerShell 5.1):

```powershell
$n = 0
if ($n) { 'truthy' } else { 'falsy: 0' }
if ('false') { 'non-empty string is truthy' }
if (@()) { 'x' } else { 'empty array is falsy' }
if (@(0)) { 'x' } else { 'one-element array takes the element: falsy' }
```

```text
falsy: 0
non-empty string is truthy
empty array is falsy
one-element array takes the element: falsy
```

The lesson from the last line: to ask "does this collection have items?", write `if ($list.Count -gt 0)`, never `if ($list)`.

### 4.2 `if`, `elseif` and `else`

```powershell
$cpu = 83
if ($cpu -ge 90) { 'critical' } elseif ($cpu -ge 75) { 'warning' } else { 'ok' }
```

```text
warning
```

Rules to remember:

- The condition is in parentheses, the body in braces. The braces are required, even for one statement.
- `elseif` is one word. PowerShell evaluates the conditions **in order** and runs the first branch whose condition is true; later conditions are not even evaluated. Put the most specific (or the cheapest) test first.
- Use the comparison operators from L04 (`-eq`, `-gt`, `-like`, `-match`, `-in`). The symbols `==`, `>` and `<` are not comparison operators in PowerShell: `>` redirects output to a file.

**The assignment trap.** `=` assigns, `-eq` compares. `if ($x = 5)` is legal: it assigns 5 to `$x`, and the value of the assignment (5) is true:

```powershell
if ($x = 5) { "assigned, so true; x is $x" }
```

```text
assigned, so true; x is 5
```

This runs even when you meant to ask whether `$x` equals 5. If you ever see a condition that is always true, look for a single `=`.

**`if` as an expression.** In Windows PowerShell 5.1 and PowerShell 7 you can assign the result of an `if` statement:

```powershell
$v = if ($cpu -gt 80) { 'hot' } else { 'cool' }
$v
```

```text
hot
```

PowerShell 7 also has a shorter *ternary operator*, `$v = $cpu -gt 80 ? 'hot' : 'cool'`, and the null-coalescing operators from L04. They do not exist in 5.1. The `if` form above works in both, so use it in scripts that must run on both editions.

### 4.3 `switch`: many branches from one value

When one value decides among many branches, a chain of `elseif` is long and repeats the variable. `switch` states the value once and lists the cases:

```powershell
$code = 503
switch ($code) {
    200     { 'ok' }
    404     { 'not found' }
    503     { 'unavailable' }
    default { 'other' }
}
```

```text
unavailable
```

Inside each case body, `$_` is the value being tested (the same automatic variable as in the pipeline). The `default` branch runs only if **no** case matched.

**Surprise number one: switch does not stop at the first match.** Unlike `if`/`elseif`, `switch` tests **every** case, and runs every one that matches. That is useful (one value can trigger several rules) and dangerous (an accidental double match runs twice):

```powershell
switch (5) {
    5               { 'first' }
    { $_ -gt 3 }    { 'greater than 3' }
    default         { 'default' }
}
```

```text
first
greater than 3
```

Two things happened. A case can be an **expression in braces** (`{ $_ -gt 3 }`), which is true or false for the current value. And both the first and the second case matched, so both ran; `default` did not run because something matched. To stop after the first match, end the case body with `break`:

```powershell
switch (5) { 5 { 'first'; break } { $_ -gt 3 } { 'greater than 3' } }
```

```text
first
```

**Surprise number two: switch takes arrays.** Give it a collection and it runs the whole `switch` for every element:

```powershell
switch (200, 404, 503, 200) { 200 { 'ok' } { $_ -ge 400 } { "error $_" } }
```

```text
ok
error 404
error 503
ok
```

Inside a `switch`, `continue` means "stop testing this element and go to the next element", and `break` means "leave the whole `switch`". For a single value they look the same; for an array they differ. This was checked:

```powershell
switch (1, 2, 3) { 2 { continue } default { "s=$_" } }
```

```text
s=1
s=3
```

**Matching text: `-Wildcard`, `-Regex`, `-CaseSensitive`.** By default a text case is an equality test that ignores case. Three switches change the matching:

```powershell
switch -Wildcard ('web-prod-02') {
    'web-*'    { 'a web server' }
    '*-prod-*' { 'in prod' }
    '*-02'     { 'second of its kind' }
}
```

```text
a web server
in prod
second of its kind
```

`-Wildcard` uses the same `*` and `?` patterns as `-like`. `-Regex` uses regular expressions as `-match` does, and fills `$Matches` for the case body:

```powershell
switch -Regex ('ERROR 2026-11-16 db timeout') {
    '^ERROR'          { "error line; matches: $($Matches[0])" }
    '(\d{4})-(\d{2})' { "year $($Matches[1]) month $($Matches[2])" }
    'timeout'         { 'mentions timeout' }
}
```

```text
error line; matches: ERROR
year 2026 month 11
mentions timeout
```

Again all three cases matched. Add `-CaseSensitive` when case matters (without it, `'Web'` matches the case `'web'`):

```powershell
switch ('Web') { 'web' { 'matched ignoring case' } }
switch -CaseSensitive ('Web') { 'web' { 'no' } default { 'case-sensitive: default' } }
```

```text
matched ignoring case
case-sensitive: default
```

The case value is also converted to the type of the input: `switch ('5') { 5 { 'matched' } }` matches, because the text `'5'` equals the number 5 after conversion.

**`switch -File`: one test per line of a file.** This reads a file line by line, with `$_` set to each line, and makes a compact log classifier:

```powershell
$f = Join-Path $env:TEMP 'c07s-log.txt'
@('INFO start','WARN disk 91%','ERROR db down','INFO done','ERROR queue full') | Set-Content $f
switch -Regex -File $f {
    '^ERROR' { "E: $_" }
    '^WARN'  { "W: $_" }
}
Remove-Item $f
```

```text
W: WARN disk 91%
E: ERROR db down
E: ERROR queue full
```

Lines that match no case (the `INFO` lines) are ignored because there is no `default`.

**`switch` also returns values**, so a classification can be assigned:

```powershell
$label = switch (503) {
    { $_ -lt 400 } { 'good' }
    { $_ -lt 500 } { 'client error' }
    default        { 'server error' }
}
$label
```

```text
server error
```

If more than one case can match and each returns a value, `$label` becomes an array: add `break` to each case when you need exactly one answer.

**Choosing between them.**

| Situation | Use |
|---|---|
| One or two yes/no decisions | `if` / `else` |
| Ranges that must be tested in order (first match wins) | `if` / `elseif` chain, or `switch` with `break` in every case |
| One value compared with many constants, patterns or conditions | `switch` |
| Classify every line of a file | `switch -Regex -File` |
| Choose between two values in one assignment | `$v = if (...) { a } else { b }` (both editions) |

### 4.4 Loops that visit a collection: `foreach` and `ForEach-Object`

PowerShell has two things called "foreach", and they are not the same.

**The `foreach` statement** (a language keyword) loads the whole collection and then runs the body once per item:

```powershell
$names = 'web01', 'web02', 'db01'
foreach ($n in $names) { $n.ToUpper() }
```

```text
WEB01
WEB02
DB01
```

**The `ForEach-Object` cmdlet** (alias `foreach` and `%` *when used in a pipeline*) receives items one at a time from the pipeline, with `$_` as the current item:

```powershell
$names | ForEach-Object { $_.ToUpper() }
```

```text
WEB01
WEB02
DB01
```

The output is the same; the behaviour differs:

| | `foreach` statement | `ForEach-Object` |
|---|---|---|
| Kind | language statement | cmdlet in a pipeline |
| Current item | the variable you name (`$n`) | `$_` (or `$PSItem`) |
| Memory | the whole collection must exist first | streams: handles item 1 before item 2 exists |
| Speed on in-memory data | fastest | slower (one script-block call per item) |
| Can its output be piped on? | not directly | yes |
| `break` / `continue` | work as expected | do **not** (see section 4.6) |

The speed difference is real. One run on the authoring machine, 200,000 items, `$i * 2` in each:

```powershell
$t1 = Measure-Command { $r = foreach ($i in 1..200000) { $i * 2 } }
$t2 = Measure-Command { $r = 1..200000 | ForEach-Object { $_ * 2 } }
```

```text
foreach statement :     245 ms
ForEach-Object    :   1,878 ms
```

Your numbers will differ (they depend on the machine and on security software), but the ratio is typical: the statement is several times faster when everything is already in memory. `ForEach-Object` wins when the data **streams**, for example `Get-ChildItem -Recurse | ForEach-Object { ... }` starts working on the first file at once instead of waiting for the full listing, and when you want to keep a pipeline going.

**Rule of thumb:** use the `foreach` statement for a collection already in a variable, and `ForEach-Object` when the data arrives through a pipeline. Use `Where-Object` when you only want to filter.

A `foreach` statement cannot be placed in the middle of a pipeline. This is a parse error:

```powershell
foreach ($n in $names) { $n } | Sort-Object
```

```text
An empty pipe element is not allowed.
```

Wrap the statement in a subexpression `$( )` to pipe its output, or assign it to a variable first:

```powershell
$(foreach ($n in $names) { $n.ToUpper() }) | Sort-Object -Descending
```

```text
WEB02
WEB01
DB01
```

**More forms of `ForEach-Object`.** Besides a script block you can name a property, and you can run code before and after the stream with `-Begin` and `-End`:

```powershell
'Name' | ForEach-Object Length
1..3 | ForEach-Object -Begin { $sum = 0 } -Process { $sum += $_ } -End { "sum=$sum" }
```

```text
4
sum=6
```

`-Begin` runs once before the first item, `-Process` once per item, `-End` once after the last. (A script block given without a parameter name is `-Process`.)

**The `.ForEach()` and `.Where()` methods** work on any collection already in memory and return the results as a collection: `(1..5).ForEach({ $_ * 2 })` gives `2 4 6 8 10`, and `(1..6).Where({ $_ % 2 -eq 0 })` gives `2 4 6`. They are handy for short expressions; they were slower than the `foreach` statement in the run above (about 1,166 ms for the same 200,000 items), so they are not a speed trick.

**Two edge cases for `foreach`.**

- Looping over `$null` runs the body zero times in PowerShell 7 and in Windows PowerShell 5.1 (the `foreach` *statement*). A **single** item is treated as a one-item collection, so `foreach ($x in 'a')` runs once, not once per character.
- The loop variable keeps its last value after the loop ends: after `foreach ($k in 1..3) {}`, `$k` is `3`.

### 4.5 Loops that repeat: `for`, `while`, `do`

Use these when you repeat until a **condition** changes, not once per item.

**`for`** has three parts: a start, a test and a step. It suits counting:

```powershell
for ($i = 0; $i -lt 3; $i++) { "i=$i" }
```

```text
i=0
i=1
i=2
```

**`while`** tests first, then runs the body. If the test is false at the start, the body never runs:

```powershell
$i = 0
while ($i -lt 3) { "w$i"; $i++ }
```

```text
w0
w1
w2
```

**`do { } while (...)` and `do { } until (...)`** run the body first and test afterwards, so the body always runs at least once. `while` continues **while** the condition is true; `until` continues **until** it becomes true:

```powershell
$i = 10
do { "do-while ran with $i"; $i++ } while ($i -lt 3)
$tries = 0
do { $tries++ } until ($tries -ge 3)
"until: $tries"
```

```text
do-while ran with 10
until: 3
```

The first loop ran once even though `10 -lt 3` is false from the start. That is the difference from `while`.

| Task | Loop |
|---|---|
| Do something for each item in a collection | `foreach` |
| Count from a number to a number | `for` (or `foreach ($i in 1..10)`) |
| Repeat while something is true, possibly zero times | `while` |
| Try something, then check; repeat until it works | `do ... until` |
| Poll a service until it answers or a deadline passes | `do ... until` with a deadline |

**A polling loop with a deadline.** Never write a loop that can run forever without an exit. A safe polling pattern has a deadline or a maximum number of tries:

```powershell
$deadline = (Get-Date).AddSeconds(2); $try = 0
do { $try++; Start-Sleep -Milliseconds 400 } until ($try -ge 3 -or (Get-Date) -gt $deadline)
"stopped after $try tries"
```

```text
stopped after 3 tries
```

**A range trap.** `1..$count` counts **down** when `$count` is smaller than 1. With `$count = 0` the loop does not run zero times: `1..0` is the two numbers `1` and `0`, so `foreach ($i in 1..$count)` runs twice. When the count may be zero, use `for ($i = 1; $i -le $count; $i++)` or guard with `if ($count -gt 0)`.

### 4.6 `break`, `continue`, labels and the `ForEach-Object` surprise

- `continue` skips the rest of this iteration and goes to the next one.
- `break` leaves the loop (or the `switch`) entirely.

```powershell
foreach ($n in 1..10) { if ($n % 2) { continue }; if ($n -gt 6) { break }; "n=$n" }
```

```text
n=2
n=4
n=6
```

Odd numbers are skipped; at 8 the loop ends.

**Labels** let `break` and `continue` target an outer loop. Without a label, they act on the innermost loop only:

```powershell
:outer foreach ($a in 1..3) {
    foreach ($b in 1..3) {
        if ($b -eq 2) { continue outer }
        "a=$a b=$b"
    }
}
```

```text
a=1 b=1
a=2 b=1
a=3 b=1
```

`continue outer` abandons the inner loop and moves the **outer** loop to its next item. Labels are rarely needed; if you use one often, consider moving the inner loop into a function and using `return`.

**A `switch` inside a loop.** `break` inside a `switch` leaves only the `switch`, not the loop around it (checked):

```powershell
foreach ($n in 1..3) {
    switch ($n) { 2 { break } default { "n=$n" } }
    "after switch $n"
}
```

```text
n=1
after switch 1
after switch 2
n=3
after switch 3
```

To leave the loop from inside a `switch`, use a labelled `break` (for example `break outer` with the label `:outer` on the loop) or restructure the code so the decision is made outside the `switch`.

**The big surprise: `break` and `continue` do not work inside `ForEach-Object`.** `ForEach-Object` is a cmdlet, and its script block is **not a loop body**. A `break` there looks for an enclosing loop; finding none, it ends the whole pipeline **and the rest of the script** (when it is not inside any loop). Checked in a script file:

```powershell
1..5 | ForEach-Object { if ($_ -eq 3) { break }; "r$_" }
'after the pipeline (you will not see this line)'
```

```text
r1
r2
```

The second line never ran: the script ended. To skip an item inside `ForEach-Object`, use `return`, which ends only this script-block call and acts like a `continue`:

```powershell
1..5 | ForEach-Object { if ($_ -eq 3) { return }; "r$_" }
```

```text
r1
r2
r4
r5
```

There is no clean way to *stop early* in `ForEach-Object`. If you need `break`, use the `foreach` statement, or filter first (`Select-Object -First 3`).

**Do not change a collection while you loop over it.** Adding to a `List` during a `foreach` throws; adding to an array with `+=` appears to work only because it creates a **new** array and leaves the one being looped untouched:

```powershell
$list = [System.Collections.Generic.List[int]]::new(); 1..3 | ForEach-Object { $list.Add($_) }
foreach ($x in $list) { if ($x -eq 1) { $list.Add(99) } }
```

```text
InvalidOperationException: Collection was modified; enumeration operation may not execute.
```

```powershell
$arr = 1..3
foreach ($x in $arr) { if ($x -eq 1) { $arr += 99 } }
"array after: $($arr -join ',')"
```

```text
array after: 1,2,3,99
```

The loop ran over the original three items, never over 99. To change a collection based on what you find, loop over a copy or collect the changes and apply them afterwards.

**`$_` inside nested script blocks.** `$_` always means the item of the **innermost** pipeline block. Copy the outer item to a named variable before entering an inner block:

```powershell
'a', 'b' | ForEach-Object { $outer = $_; 1..2 | ForEach-Object { "$outer$_" } }
```

```text
a1
a2
b1
b2
```

Without `$outer`, the inner block can only see its own `$_` (`1`, `2`).

### 4.7 Measuring time with `Measure-Command` and `Stopwatch`

You cannot call a rewrite "faster" without a measurement. `Measure-Command { ... }` runs a script block and returns a `[timespan]`:

```powershell
$t = Measure-Command { Start-Sleep -Milliseconds 500 }
'sleep 500: {0:N2} s' -f $t.TotalSeconds
```

```text
sleep 500: 0.52 s
```

Use `TotalSeconds` or `TotalMilliseconds` (the whole duration in one unit). `Seconds` and `Milliseconds` are only the *component* parts: a run of 518 ms has `Seconds` 0 and `Milliseconds` 518, but a run of 1.5 s has `Seconds` 1 and `Milliseconds` 500, so reading `.Milliseconds` alone is wrong.

Two things to know:

1. **`Measure-Command` swallows the output** of its script block. `Measure-Command { 'hello' }` prints no `hello`: the result is only the timing.
2. **Measure more than once and trust the shape, not the digits.** The first run includes start-up effects, and other programs share the CPU. For a real comparison, run each variant several times and compare the typical value.

For timing **inside** a script (one step of many), use a stopwatch, which the lab does for each request:

```powershell
$watch = [Diagnostics.Stopwatch]::StartNew()
# ... the work ...
$watch.Stop()
$ms = [int]$watch.ElapsedMilliseconds
```

An example of why measuring matters, from the same machine (20,000 items, one run each): growing an array with `+=` took about 12,000 ms, while `[System.Collections.Generic.List[int]]::Add` took about 35 ms. The slow version looks harmless at 20 items and ruins a script at 20,000.

### 4.8 Running independent work in parallel (PowerShell 7)

A loop does one item at a time. When each item spends most of its time **waiting** (for a web server, a disk, a remote machine), the computer is idle for most of the run. If the items do not depend on each other, you can start several at once and wait for them together.

PowerShell 7 adds `-Parallel` to `ForEach-Object`. Each item runs in its own **runspace** (a separate, lightweight PowerShell execution environment, on its own thread) and up to `-ThrottleLimit` of them run at the same time. The default limit is 5.

> **Not run on the authoring machine.** PowerShell 7 was not installed. The syntax below follows the PowerShell documentation; the lab's `-Parallel` mode is the thing to run on a PowerShell 7 machine. Timings are calculated, not measured.

```powershell
# PowerShell 7 only
$items = 1..10
$seq = Measure-Command { $items | ForEach-Object { Start-Sleep -Seconds 1 } }
$par = Measure-Command { $items | ForEach-Object -Parallel { Start-Sleep -Seconds 1 } -ThrottleLimit 5 }
'sequential {0:N1} s, parallel {1:N1} s' -f $seq.TotalSeconds, $par.TotalSeconds
```

Expected: about `10.1 s` sequential, and about `2.1 s` parallel (ten one-second items in two waves of five, plus a little start-up time). The exact digits will differ. On Windows PowerShell 5.1 the parameter does not exist; that was run, and PowerShell reports `Parameter set cannot be resolved using the specified named parameters`.

**The rules that make parallel blocks different.** Every parallel script block runs in a **new runspace**, so:

1. **It cannot see your variables.** Pass them in with `$using:`: `$using:threshold`. A `$using:` value is a **copy** that you can read; you cannot assign to it.
2. **Items finish in any order**, so the output order is not the input order. If the order matters, carry an index in the output and sort afterwards (the lab does this).
3. **Do not write to one shared collection** from several blocks without protection; a plain array or hashtable is not thread-safe. Return objects from the block and let PowerShell collect them, or use a `[System.Collections.Concurrent.ConcurrentBag[object]]` passed with `$using:`.
4. **Functions you defined in the script are not available** inside the block. Put the work in the block, pass the function body as text, or load it inside the block. The lab's reference solution passes the script-block text with `$using:` and re-creates the block inside each runspace.
5. **There is a start-up cost per item** (a few milliseconds to tens of milliseconds). Parallel pays off when each item takes much longer than that; for 20 microsecond jobs it is slower than the loop.
6. Errors in one block do not stop the others; they appear in the error stream when that item fails.

```powershell
# PowerShell 7 only: passing a value in, and keeping the input order
$limit = 1000
$rows | ForEach-Object -ThrottleLimit 10 -Parallel {
    $r = $_
    [pscustomobject]@{ Name = $r.Name; Limit = $using:limit }
}
```

**Choosing `-ThrottleLimit`.** For waiting-bound work (network calls) a higher number is fine until the server or your network complains (10 to 50 is a normal range). For CPU-bound work more threads than CPU cores does not help. A limit that is too high can overwhelm the thing you are calling, and on a shared service that is a real production risk.

**What about Windows PowerShell 5.1?** There is no `-Parallel`. The options are heavier: `Start-Job` (each job starts a separate PowerShell process), or a runspace pool built with .NET types. On the authoring machine, six items that each sleep one second took about 6.1 s sequentially, about 1.1 s with a runspace pool of six, and about 60 s with `Start-Job` (every job started its own process, and on this machine each start was very slow). The pool code is long enough that the lab does not ask for it; it is a stretch goal. If you need to parallelise on 5.1 and can install PowerShell 7 or the `ThreadJob` module, do that.

**Decision.** Do not parallelise by reflex. Check that (a) the items are independent, (b) the time is dominated by waiting, (c) the target can handle the load, and (d) the output order or shared state will not be corrupted. Then measure the result with `Measure-Command`.

### 4.9 Chaining commands: `&&` and `||` (PowerShell 7)

In Bash, `make && make install` runs the second command only if the first succeeded. PowerShell 7 added the same pipeline chain operators:

| Operator | Runs the right side when | Typical use |
|---|---|---|
| `a && b` | `a` succeeded | do the next step only if the previous one worked |
| `a \|\| b` | `a` failed | report or recover when a step fails |

```powershell
# PowerShell 7 only
git pull && dotnet build           # build only if the pull succeeded
Test-Path .\app.zip || Write-Warning 'app.zip is missing'
```

Success means different things for the two kinds of command:

- For a **native program** (such as `git` or `ping`) success is exit code `0` (`$LASTEXITCODE`).
- For a **PowerShell command** success is that the last command's status `$?` is true: it did not write a terminating or non-terminating error.

Pay attention to this: for a **PowerShell expression that returns a Boolean** (`Test-Path` returns `$false` without any error), the chain operators look at `$?`, which is true when the command ran without error. (from the documented behaviour, not run here) `Test-Path .\missing || ...` does **not** run the right side, because `Test-Path` succeeded in telling you "no". For a check on a returned value, use `if`.

**In Windows PowerShell 5.1** the operators are a syntax error. This was run:

```powershell
cmd /c "exit 0" && "ok"
```

```text
The token '&&' is not a valid statement separator in this version.
```

The 5.1 equivalent uses `$?` or `$LASTEXITCODE`:

```powershell
cmd /c "exit 0"; if ($?) { 'ran second' }
cmd /c "exit 3"; "LASTEXITCODE=$LASTEXITCODE ?=$?"
if ($LASTEXITCODE -eq 0) { 'x' } else { 'skip' }
```

```text
ran second
LASTEXITCODE=3 ?=False
skip
```

Write cross-edition scripts with `if ($LASTEXITCODE -ne 0) { ... }` after every native command that matters; reserve `&&` and `||` for interactive use or PowerShell-7-only scripts. A related, common pattern is a *guard* at the top of a script: `if ($PSVersionTable.PSVersion.Major -lt 7) { throw 'Needs PowerShell 7' }`, which the lab uses before it starts the parallel mode.

## 5. Architecture and working principles

### 5.1 How the pieces fit: classify, then summarise

The lab (and most automation) has the same shape:

1. **Input**: a list of items (the CSV rows).
2. **Check one item**: a small piece of code that returns **one object** per item with the facts (name, status, time) and a classification.
3. **Visit all items**: a loop (sequential) or `-Parallel` (concurrent) that runs step 2 for each item.
4. **Summarise**: count by class, write the files, report the total time.

Keep step 2 free of output and shared state. Because it takes one item and returns one object, it works unchanged in a `foreach`, in `ForEach-Object`, and in `-Parallel`: the only thing that changes between the two versions of the lab is step 3. That is what makes the speed comparison fair.

### 5.2 What `-Parallel` does under the hood

For each item, PowerShell takes a runspace from a pool (creating one if the pool has fewer than `-ThrottleLimit`), runs the script block in it, and gathers the output as it arrives. A runspace has its own variables, its own current location, and its own loaded modules (a few start-up milliseconds each). That explains the rules in section 4.8: no shared variables (hence `$using:`), arbitrary completion order, and a per-item cost.

The time for N independent waits of length *w* with a throttle of *t* is roughly *w × ceil(N / t)* plus overhead. For the lab: the five slow endpoints (1.5 s each) and four dead ones (about 2 s each on Windows) are the long items; with a throttle of 10 they all start in the first wave, so the whole run is about as long as the slowest single item, around 2 to 3 seconds, compared with 12.4 s sequentially. These are estimates for PowerShell 7 and were not measured.

### 5.3 Streaming versus collecting

A pipeline streams: `Get-Content big.log | ForEach-Object { ... }` can process a 5 GB file in constant memory, because each line is passed on before the next is read. A `foreach ($line in (Get-Content big.log))` first reads the whole file into memory. Collecting is faster for small data and more convenient (you can count, index and loop twice). Streaming is safer for big data and lets output appear while the work is still running. Pick on the size of the data and on whether you need to see results early.

### 5.4 Exit conditions are part of the design

Every loop needs an answer to "how does this end?": a collection that runs out (`foreach`), a counter (`for`), a condition (`while`/`until`) and for anything that waits on the outside world, **a deadline or maximum number of attempts**. A loop with `while ($true)` is acceptable only when a `break` is reachable on every path, including the error path.

## 6. Real-world engineering examples

These are illustrative scenarios, not accounts of any real company.

**1. The post-deployment smoke test.** After each release the Brewbase pipeline must confirm that `orders-api`, `payments`, `reports` and a dozen other services answer on their health URLs. A script checks every URL, classifies the answers and exits non-zero if any service is *failed*, so the pipeline stops. Because the list grows with every new service, the check runs in parallel with a throttle of 10; the pipeline step went from "wait and hope" to a few seconds. The classification is a `switch` so that a new rule (for example "401 means the health check lacks a token") is one more line.

**2. Log triage.** An operator receives a 200 MB application log after an incident. `switch -Regex -File` sorts each line into *error*, *warning* or *ignored* without loading the file, counts them, and keeps the first ten errors. A `Get-Content | ForEach-Object` pipeline would do the same; the `switch -File` version is shorter, and every rule sits in one block.

**3. Waiting for a service to come back.** A maintenance script restarts a database service and must not continue until it accepts connections. A `do ... until` loop polls every two seconds with a maximum of 30 tries and a clear failure message. The deadline is not optional: without it a service that never recovers would hang the maintenance window for ever.

**4. Batch changes with a safety margin.** A script has to disable 400 stale accounts. It processes them with a `foreach` (so `break` works) and stops after the first five errors rather than after all 400: when something is wrong, the right behaviour is to stop early, not to repeat the mistake 400 times. Parallelism is **not** used because the directory is a shared system and the order of changes matters to the audit log.

**5. The build chain.** A developer's PowerShell 7 profile has `git pull && npm ci && npm test || Write-Warning 'something failed'`. It is a convenient interactive one-liner. The team's build script, which must also run on a legacy Windows PowerShell 5.1 build agent, checks `$LASTEXITCODE` after each native command instead.

## 7. Technical demonstration

All blocks were run in Windows PowerShell 5.1 on Windows 11 (build 5.1.26100.9711) unless marked otherwise.

### 7.1 A small classifier built from `switch`

The decision rule for the lab, as a function that takes **one** answer and returns **one** class:

```powershell
function Get-HealthClass {
    param([int]$StatusCode, [int]$ElapsedMs)
    switch ($StatusCode) {
        200     { if ($ElapsedMs -ge 1000) { 'slow' } else { 'healthy' }; break }
        default { 'failed' }
    }
}
```

Try it on four sample answers and count by class:

```powershell
$samples = @(
    [pscustomobject]@{ Name = 'orders-api'; StatusCode = 200; ElapsedMs = 42 }
    [pscustomobject]@{ Name = 'reports';    StatusCode = 200; ElapsedMs = 1530 }
    [pscustomobject]@{ Name = 'payments';   StatusCode = 503; ElapsedMs = 20 }
    [pscustomobject]@{ Name = 'legacy';     StatusCode = 0;   ElapsedMs = 2040 }
)
$rows = foreach ($s in $samples) {
    [pscustomobject]@{ Name = $s.Name; Class = Get-HealthClass -StatusCode $s.StatusCode -ElapsedMs $s.ElapsedMs }
}
$rows | Format-Table -AutoSize
$summary = @{ healthy = 0; slow = 0; failed = 0 }
foreach ($r in $rows) { $summary[$r.Class]++ }
$summary.GetEnumerator() | Sort-Object Name | ForEach-Object { "$($_.Name)=$($_.Value)" }
```

```text
Name       Class  
----       -----  
orders-api healthy
reports    slow   
payments   failed 
legacy     failed 

failed=2
healthy=1
slow=1
```

Points to see: `foreach` used as an expression collects the objects; the status code `0` (nothing answered) falls to `default`; a hashtable of counters is a compact summary; and the function takes values, not a global, so it can be called from any loop.

### 7.2 The twenty endpoints, sequentially (the lab, run for real)

The lab's reference solution run on Windows PowerShell 5.1 against its local test server (it listens only on `127.0.0.1`):

```text
Mode         : Sequential
Total        : 20
Healthy      : 11
Slow         : 5
Failed       : 4
TotalSeconds : 12.4
SKIP Parallel mode: this is Windows PowerShell 5.1 (ForEach-Object -Parallel needs PowerShell 7).
```

And the detail table it wrote (shortened; the other `ok-` and `slow-` rows look alike):

```text
Name    Url                             StatusCode ElapsedMs Class
----    ---                             ---------- --------- -----
ok-01   http://127.0.0.1:18080/ok?n=1   200        204       healthy
ok-02   http://127.0.0.1:18080/ok?n=2   200        23        healthy
slow-01 http://127.0.0.1:18080/slow?n=1 200        1520      slow
fail-01 http://127.0.0.1:18080/fail?n=1 503        22        failed
down-01 http://127.0.0.1:18091/healthz  0          2048      failed
```

Where does 12.4 s come from? Five slow endpoints at about 1.52 s are 7.6 s; the two `fail-` and eleven `ok-` answers are quick (about 0.4 s together, the first request includes a start-up cost of 204 ms); the two `down-` endpoints, where nothing is listening, took about 2.0 s each on this Windows machine (4.1 s). The total is 7.6 + 0.4 + 4.1 = 12.1 plus overhead. **Sequentially, the run costs the sum of all waits.** With `-Parallel` and a throttle of 10, the run should cost about the *longest* wait.

### 7.3 The same check in parallel (PowerShell 7; not run here)

Only the loop changes. The reference solution passes the check's script-block text into each runspace with `$using:` and restores the input order afterwards:

```powershell
# PowerShell 7 only
$text = $checkOne.ToString()
$results = $rows | ForEach-Object -ThrottleLimit $ThrottleLimit -Parallel {
    $block = [scriptblock]::Create($using:text)
    & $block $_
}
$order = @{}; $n = 0; foreach ($r in $rows) { $order[$r.Name] = $n++ }
$results = @($results | Sort-Object { $order[$_.Name] })
```

Why the extra steps: the documentation says a script block cannot be passed with `$using:` into a parallel block, so the text is passed and rebuilt; and `-Parallel` returns items as each finishes, so the order has to be restored for a repeatable CSV. The lab's checker runs the Parallel checks only if `results-Parallel.csv` exists, and requires the parallel run to be at least twice as fast as the sequential one.

## 8. Hands-on lab

**C07-LAB05: Health-check twenty endpoints, fast** (tier: local, free, about 60 to 90 minutes). Full instructions: `labs/LAB05_Health_Check_Twenty_Endpoints_Fast/README.md`.

Summary: `setup.ps1` writes `endpoints.csv` (20 URLs: 11 healthy, 5 slow, 2 returning 503, 2 on closed ports) and starts a local test server on `127.0.0.1`. You complete `check-endpoints.ps1` so that it classifies every endpoint with a `switch`, writes `results-<mode>.csv` and `summary-<mode>.json`, and runs in `Sequential` mode (any edition) and `Parallel` mode (PowerShell 7). `check.ps1` verifies the classification, the order, the counts and the speed-up.

Quick start (any PowerShell):

```powershell
cd labs\LAB05_Health_Check_Twenty_Endpoints_Fast
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\setup.ps1
# edit check-endpoints.ps1 in the temp folder, run it, then
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\check.ps1
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\cleanup.ps1
```

Automation level: **partial**. The scripts are PowerShell, not Bash. On Windows PowerShell 5.1 the empty starter fails two checks, and the reference solution passes all checks in Sequential mode and skips the Parallel ones. They have not been run on PowerShell 7 or Linux.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| A condition is always true | `if ($x = 5)` assigns instead of comparing | Use `-eq` |
| `if ($list)` is false for a list that holds `0` | A one-element array takes the truth of its element | `if ($list.Count -gt 0)` |
| A `switch` ran two branches | `switch` tests every case | Add `break` to the case, or use `elseif` |
| A `switch` ran `default` for text that should match | `-Wildcard` or `-Regex` was not given, so the case is an equality test | Add the switch parameter |
| `break` inside `ForEach-Object` ended the whole script | The block is not a loop body | Use `return` to skip, or a `foreach` statement to stop |
| `An empty pipe element is not allowed` | A `foreach` statement was piped | Wrap it: `$(foreach ...) \| ...` |
| `foreach ($i in 1..$count)` runs twice for `$count = 0` | `1..0` is `1,0` | Use `for` or guard with `if ($count -gt 0)` |
| `Collection was modified; enumeration operation may not execute.` | A `List` was changed inside its own `foreach` | Loop over a copy (`@($list)`) or collect changes |
| A script waits for ever | A `while`/`do` loop with no deadline | Add a maximum tries or `Get-Date` deadline |
| `Parameter set cannot be resolved using the specified named parameters` | `-Parallel` on Windows PowerShell 5.1 | Use PowerShell 7 |
| A variable is empty inside `-Parallel` | Outer variable used without `$using:` | `$using:name` |
| Parallel output in a different order each run | Items finish in any order | Add an index and sort afterwards |
| `The token '&&' is not a valid statement separator in this version.` | Windows PowerShell 5.1 | Use `if ($?)` or `$LASTEXITCODE` |
| Parallel run is not faster | Items are tiny, or one item dominates, or the throttle is too low | Measure; raise `-ThrottleLimit`; parallelise only waiting-bound work |
| The lab script is deleted or quarantined | Endpoint protection dislikes scripts that make web calls from the temp folder | Set `LAB_DIR` to a folder that is allowed; or use `HttpClient` as the starter suggests |

**Debugging the lab check.** `FAIL Sequential - every endpoint classified correctly wrong: slow-01=healthy` means your threshold test is wrong (the rule is *1000 ms or more*). `FAIL ... status codes are 200, 503 and 0` usually means an exception was thrown for a 503 (some web cmdlets throw on HTTP errors) and you stored `-1` or an empty value instead of the real code. `FAIL Sequential total time is at least 7.5 seconds` means you did not really run sequentially (or you changed the endpoints). Check each time with `Import-Csv results-Sequential.csv | Format-Table`.

## 10. Best practices

- **Choose the loop for the data.** A collection already in memory: `foreach`. A stream or a pipeline: `ForEach-Object`. A condition: `while` or `do ... until` with a deadline.
- **Put a limit on every loop that waits** for something outside your script: a deadline or a maximum number of attempts.
- **Use `switch` for one value against many rules**, add `break` unless you really want several matches, and always consider whether you need a `default`.
- **Do not use `break` or `continue` inside `ForEach-Object` script blocks.** Use `return` to skip.
- **Keep the per-item code in one place** (a function or a script block that takes one item and returns one object), so a loop and a parallel loop can both use it.
- **Parallelise only independent, waiting-bound work**, set a conservative `-ThrottleLimit`, carry an index for ordering and do not share mutable collections.
- **Measure before and after** with `Measure-Command` or a stopwatch, more than once, and report the numbers you saw.
- **Keep scripts portable.** If a script must run on Windows PowerShell 5.1 as well, avoid `-Parallel`, `&&`, `||`, `?:` and `??`, or guard them with a version check.
- **Stop early on repeated failures** in batch changes; do not repeat the same mistake across every item.

## 11. Knowledge check

Answers are in `exercises/L05_answers.md`.

1. **(Multiple choice)** What does this print? `switch (5) { 5 { 'a' } { $_ -gt 3 } { 'b' } default { 'c' } }`
   a) `a`  b) `a` and `b`  c) `a`, `b` and `c`  d) `c`

2. **(Multiple choice)** Which statement is true about `if (@(0)) { 'yes' } else { 'no' }`?
   a) prints `yes` because the array has an item  b) prints `no` because a one-element array takes the truth of its element  c) throws an error  d) prints nothing

3. **(Predict the output)** What does each line print, and why?
   ```powershell
   foreach ($i in 1..0) { "i=$i" }
   do { 'ran' } while ($false)
   while ($false) { 'ran' }
   ```

4. **(Scenario)** A colleague writes `1..10 | ForEach-Object { if ($_ -eq 4) { break }; $_ }` in a script and is puzzled that the lines after the pipeline never run. Explain what happens, and show two correct ways to stop at 4 and to skip 4.

5. **(Scenario)** You must classify log lines: lines starting with `ERROR` are errors, lines containing `WARN` are warnings, everything else is ignored, and a line that is both (`ERROR WARN ...`) must count as an error only. Write the `switch` and explain the detail that makes the "only" rule work.

6. **(Calculation)** A check takes 2 s per endpoint when slow, and there are 12 slow endpoints plus 8 instant ones. What is the sequential time? With `-Parallel -ThrottleLimit 5`, what is the expected time for the 12 slow ones (ignore overhead)? What if the limit is 12?

7. **(Practical)** Write a `-Parallel` block that checks a list of host names with `Test-Connection` and uses a variable `$count` (number of pings) defined outside. Which keyword must you use, and what goes wrong without it? Say which PowerShell edition it needs.

8. **(Scenario)** Your script runs `robocopy` and must run `Write-Warning` only when the copy failed. Write it for PowerShell 7 with `||` and for Windows PowerShell 5.1. (Careful: robocopy uses exit codes 0 to 7 for success.)

9. **(Practical)** A teammate says `-Parallel` made their script slower: 200 items, each takes 5 ms of CPU. Explain why, and say how you would find out whether parallelism is worth it.

## 12. Practical assignment

**Scenario.** The Brewbase on-call team wants a fast, trustworthy way to see which services are unhealthy before the morning stand-up. Complete **C07-LAB05** and add a short note.

**Requirements.**

1. `check-endpoints.ps1` reads `endpoints.csv` and writes `results-<mode>.csv` (20 rows, original order, columns `Name`, `Url`, `StatusCode`, `ElapsedMs`, `Class`) and `summary-<mode>.json`.
2. The classification uses a `switch`: `healthy` is HTTP 200 in under 1000 ms, `slow` is 200 in 1000 ms or more, `failed` is any other status code or no answer (status code 0).
3. A status of 503 or a closed port must **not** crash the script: each check returns an object and the loop continues.
4. The `Sequential` mode works in Windows PowerShell 5.1 and 7. The `Parallel` mode uses `ForEach-Object -Parallel -ThrottleLimit`, passes outside values with `$using:`, restores the input order, and stops with a clear message on an edition older than 7.
5. The summary reports the total, healthy, slow and failed counts and the wall-clock time of the whole run.
6. `check.ps1` passes (the Parallel checks are skipped if you only have 5.1).
7. A note (`notes.md`, 100 to 150 words) with your measured sequential time, your parallel time (or, if you have only 5.1, the time you expect and the reasoning from section 5.2), and the throttle limit you would choose for 200 endpoints and why.

Acceptance: all checks pass, the code uses one shared per-endpoint check for both modes, and the note explains the numbers. Hints: `exercises/L05_hints.md`. Reference solution: `exercises/L05_solution.md`.

## 13. Lesson summary

- Conditions use PowerShell truthiness: `0`, `''`, `$null`, `@()` and `@(0)` are false. Use `.Count -gt 0` for "has items". `=` assigns and `-eq` compares.
- `if`/`elseif` stops at the first true branch. `switch` tests **every** case, takes arrays and expressions, supports `-Wildcard`, `-Regex`, `-CaseSensitive` and `-File`, and needs `break` for "first match only".
- `foreach` (statement) is fastest for data in memory and supports `break`/`continue`; `ForEach-Object` streams, uses `$_`, and a `break` inside it ends the whole script: use `return` to skip an item.
- `for` counts, `while` tests first, `do ... while/until` runs at least once. Give every waiting loop a deadline. Do not change a collection while looping over it; beware `1..0`.
- `Measure-Command` returns a `[timespan]` and swallows output; use `TotalSeconds`, measure several times and trust the shape of the numbers.
- `ForEach-Object -Parallel -ThrottleLimit n` (PowerShell 7) runs independent items in separate runspaces: use `$using:` for outside values, expect any completion order, avoid shared collections. It pays off for waiting-bound work only.
- `&&` and `||` (PowerShell 7) chain commands on success and failure; in 5.1 use `$?` and `$LASTEXITCODE`.

**Next:** C07-L06 packages what you have learned into reusable functions and scripts with parameters, so that the health check becomes a command you can call from anywhere.

## 14. Further learning

All optional.

- **PowerShell documentation** (Microsoft Learn): the `about_` topics on `if`, `switch`, `foreach`, `for`, `while`, `do`, `break`, `continue` and `ForEach-Object`, including the `-Parallel` parameter and the pipeline chain operators. https://learn.microsoft.com/en-us/powershell/
- **PowerShell 101** (Microsoft, Mike F. Robbins): a free online book with a chapter on flow control, with exercises. https://learn.microsoft.com/en-us/powershell/scripting/learn/ps101/00-introduction
- **Under The Wire** (community wargames): free practice that uses loops and filtering to solve challenges; check that the servers are available before you rely on it. https://underthewire.tech/
