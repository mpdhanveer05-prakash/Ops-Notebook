---
id: C08-L02
title: "Types, control flow, slices and maps"
course: C08
module: C08-M1
type: hands-on
level: beginner
duration: 150
lab_id: C08-LAB02
status: draft
last_reviewed: 2026-11-18
validated_on: null
---

## 1. Lesson introduction

A common early task when you join a platform team is porting a Python monitoring script to Go so it can ship as a static binary. The script uses lists, dicts and loops — straightforward in Python, but Go's equivalents have sharp edges that the Python version never exposed: slices that share backing arrays, maps with random iteration, zero values instead of `None`, and a single loop keyword that does everything. This lesson covers the Go type system and control flow from the perspective of an infrastructure engineer who already programs in Python.

The problem you will solve: port the C05 disk and load threshold checker (a Python script that exits 0, 1 or 2 depending on whether disk usage and load averages are within thresholds) to Go. By the end you will have a Go binary that passes the same acceptance harness as the Python version.

## 2. Prerequisites

- C08-L01 (toolchain, modules, go build).
- C05-L03 (disk threshold checker in Python) — you will port that logic, so having the Python version available helps.
- Basic understanding of types and variables from any language.

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Declare variables, constants and typed values, and explain zero values.
2. Use slices and maps correctly, including append growth, copying and the nil-map write panic.
3. Write functions with multiple return values and use defer for cleanup.
4. Translate a Python script that uses lists, dicts and loops into idiomatic Go.

## 4. Conceptual explanation

### Variables and zero values

Go is statically typed: every variable has a type known at compile time. The two ways to declare variables:

```go
var count int         // zero value: 0
var name string       // zero value: ""
var ok bool           // zero value: false
var p *int            // zero value: nil

count := 42           // short declaration, type inferred from the right-hand side
name := "brewbase"
```

The short declaration (`:=`) works inside functions only. At package level you must use `var`.

**Zero values** mean that every variable is always initialised — there is no uninitialized state and no `None` for non-pointer types. A new `int` is `0`, a new `string` is `""`, a new `bool` is `false`. This is a deliberate design choice: operations on zero values are always defined (no NPE for a zero-value int), and you can rely on the zero value being valid for many types.

### Constants and iota

```go
const MaxRetries = 3

type ExitCode int

const (
    ExitOK      ExitCode = iota // 0
    ExitWarning                 // 1
    ExitCritical                // 2
)
```

`iota` starts at 0 and increments for each constant in a block. Use it for enumerations. Constants are evaluated at compile time; they cannot hold slices or maps.

### Key terms

| Term | Definition |
|---|---|
| **zero value** | The default value a variable gets when declared but not assigned |
| **iota** | A counter that resets to 0 at each `const` block and increments per line |
| **slice** | A dynamically sized view over an array: a pointer, length and capacity |
| **append** | The built-in that extends a slice, possibly allocating a new backing array |
| **map** | An unordered hash table; `nil` maps are read-safe but write-panic |
| **comma-ok idiom** | `v, ok := m[key]` — ok is false if the key is absent |
| **defer** | Schedules a function call to run when the surrounding function returns |
| **multiple return** | Functions can return more than one value; the last is conventionally an error |

### Control flow

Go has three control structures: `if`, `for` and `switch`. There is no `while` keyword — `for` does everything.

**if with short statement:**
```go
if err := doWork(); err != nil {
    return err
}
// err is out of scope here
```

The short statement declares a variable scoped to the `if` block. This is idiomatic Go for error checks: declare the error and check it in one line.

**for as while:**
```go
for i < 10 {
    i++
}
```

**for range:**
```go
for i, v := range slice { ... }
for k, v := range myMap { ... }
for i := range slice { ... }  // index only
```

**switch without fallthrough:**
```go
switch status {
case "ok":
    // ...
case "warn", "critical":
    // multiple values per case
default:
    // ...
}
```

Unlike C, cases do not fall through by default. Use `fallthrough` explicitly if you need it (rare).

### Slices

A slice is not an array. It is a three-field value: a pointer to an underlying array, a length and a capacity.

```go
// Make a slice with length 3, capacity 5
s := make([]int, 3, 5)
// Literal
names := []string{"api", "worker", "db"}
// Append
names = append(names, "cache")
```

**The aliasing trap:**
```go
a := []int{1, 2, 3, 4, 5}
b := a[1:3]  // b is {2, 3}, sharing a's backing array
b[0] = 99    // modifies a[1] too!
```

If you need an independent copy, use `copy`:
```go
c := make([]int, len(b))
copy(c, b)
```

**append growth:** When you append beyond the capacity, Go allocates a new, larger backing array and copies the data. The old slice still points to the old array. This means you must always assign the result of `append`:

```go
names = append(names, "new")  // correct: reassign
```

### Maps

```go
m := map[string]int{
    "cpu":  85,
    "disk": 72,
}

// Comma-ok lookup
v, ok := m["cpu"]   // ok == true, v == 85
v, ok = m["memory"] // ok == false, v == 0 (zero value)

// Iteration order is RANDOM
for k, v := range m {
    fmt.Println(k, v)
}
```

**The nil-map panic:** A `var m map[string]int` is nil. Reading is safe (returns zero values), but writing panics:

```go
var m map[string]int
m["cpu"] = 85  // panic: assignment to entry in nil map
```

Always initialize maps with `make` or a literal.

### Multiple returns and defer

```go
func readThreshold(path string) (int, error) {
    f, err := os.Open(path)
    if err != nil {
        return 0, fmt.Errorf("open threshold: %w", err)
    }
    defer f.Close()  // runs when readThreshold returns, in LIFO order

    var threshold int
    _, err = fmt.Fscan(f, &threshold)
    return threshold, err
}
```

`defer` is the idiomatic way to handle cleanup: open a resource, immediately defer its close, then do work. If multiple defers are registered, they run in last-in-first-out order. Important: deferred calls do NOT run when `os.Exit()` is called — only when the function returns.

### Strings, bytes and runes

Go strings are immutable byte sequences. Runes are Unicode code points (int32). When you iterate a string with `for range`, you get runes, not bytes:

```go
for i, r := range "café" {
    fmt.Printf("%d: %c (%d)\n", i, r, r)
}
// 0: c (99)
// 1: a (97)
// 2: f (102)
// 3: é (233)   — note index 3, not 4
```

For byte-level access: `s[i]` gives a byte (uint8). Use `[]byte(s)` to convert to a mutable byte slice. Use `strconv.Itoa` and `strconv.Atoi` to convert between int and string.

## 5. Architecture and working principles

### How the disk threshold checker works

The C05 Python disk checker calls `shutil.disk_usage()`, compares the percentage used to thresholds and exits with 0 (OK), 1 (warning) or 2 (critical). The Go port uses `syscall.Statfs` (Linux) or `golang.org/x/sys/unix.Statfs` to get the same numbers.

```
Input: path string, warn int, crit int
  → Statfs(path) → Stat_t{Blocks, Bavail, Bsize}
  → usedPct = (Blocks - Bavail) * 100 / Blocks
  → if usedPct >= crit: exit 2
  → if usedPct >= warn: exit 1
  → exit 0
```

The exit-code contract is the same as the Python version — this is essential for compatibility with monitoring systems that call both.

## 6. Real-world engineering examples

**Monitoring agents:** Prometheus Node Exporter iterates a map of collector registrations, runs each concurrently, then collects results. The map keys are collector names; the values are collector objects. Iteration order does not matter because results are independent.

**Configuration merging:** A tool like Terraform stores its configuration as `map[string]interface{}` (now `map[string]any` in Go 1.18+). Merging two configs is a range over one map, applying to the other — Go's map semantics make this straightforward, but developers who rely on insertion order (Python dicts preserve order since 3.7) are surprised when their Go tests depend on a range order that changes run to run.

**Brewbase context:** The orders-api returns JSON arrays of orders. A Go tool that checks whether any order is older than 60 seconds uses a slice of order structs, iterates it and collects stale orders into a results slice using `append`.

## 7. Technical demonstration

### Porting a Python disk checker to Go

Python original (simplified):
```python
import shutil, sys

def check_disk(path, warn, crit):
    usage = shutil.disk_usage(path)
    pct = usage.used * 100 // usage.total
    if pct >= crit:
        print(f"CRITICAL: {path} {pct}% used")
        sys.exit(2)
    if pct >= warn:
        print(f"WARNING: {path} {pct}% used")
        sys.exit(1)
    print(f"OK: {path} {pct}% used")
    sys.exit(0)
```

Go equivalent:
```go
package main

import (
	"fmt"
	"os"
	"syscall"
)

func checkDisk(path string, warn, crit int) (string, int) {
	var stat syscall.Statfs_t
	if err := syscall.Statfs(path, &stat); err != nil {
		return fmt.Sprintf("UNKNOWN: %s: %v", path, err), 3
	}
	total := stat.Blocks * uint64(stat.Bsize)
	avail := stat.Bavail * uint64(stat.Bsize)
	used := total - avail
	pct := int(used * 100 / total)

	switch {
	case pct >= crit:
		return fmt.Sprintf("CRITICAL: %s %d%% used", path, pct), 2
	case pct >= warn:
		return fmt.Sprintf("WARNING: %s %d%% used", path, pct), 1
	default:
		return fmt.Sprintf("OK: %s %d%% used", path, pct), 0
	}
}

func main() {
	msg, code := checkDisk("/", 80, 90)
	fmt.Println(msg)
	os.Exit(code)
}
```

Key translation decisions:
- Python's `sys.exit` becomes `os.Exit`. Deferred calls do not run after `os.Exit`.
- Python's `//` integer division is Go's `/` for integers (integer division is automatic when both operands are integers).
- Python's f-string becomes `fmt.Sprintf`.
- Multiple return values replace a tuple.

## 8. Hands-on lab

**Lab: C08-LAB02 — Port the disk threshold checker to Go**

See `labs/LAB02_Port_The_Disk_Threshold_Checker_To_Go/README.md`.

**Goal:** Implement the C05 disk and load threshold checker in Go. The binary must pass the same exit-code contract as the Python version for six test cases covering OK, warning and critical for both disk and load. Build the binary and run it against the provided acceptance harness.

**Success criteria:**
- For each of the six provided test cases, the Go binary exits with the same code as the Python version.
- `go vet ./...` and `gofmt -l ./...` are clean.

## 9. Common mistakes and troubleshooting

**Writing to a nil map (`panic: assignment to entry in nil map`)**
You declared a map variable but forgot to initialize it. Use `make(map[K]V)` or a map literal. This is the number-one Go gotcha for people coming from Python where dicts are always ready to use.

**append without reassignment**
```go
// WRONG
append(names, "new")     // result is discarded
// CORRECT
names = append(names, "new")
```
Go's compiler will NOT warn you about discarding an `append` result. This is a silent bug.

**Modifying a slice through an alias**
If you take a sub-slice (`b := a[1:3]`), writing to `b` changes `a`. Use `copy` when you need an independent slice.

**Depending on map iteration order**
Map iteration order is intentionally randomized in Go (since Go 1.0). Code that sorts map keys and depends on the sorted order will work, but code that uses range over a map and expects insertion order will produce different results on each run. Use `sort.Strings(keys)` before ranging over a sorted set of map keys.

**Integer overflow in disk calculations**
`stat.Blocks` is a uint64. Multiplying large uint64 values can overflow if you accidentally cast them to smaller types. Keep all arithmetic in uint64 until the final percentage.

**defer does not run after os.Exit**
If you call `os.Exit` inside a function that has deferred calls, those deferred calls are skipped. For cleanup in a command-line tool that exits, use a `run()` function pattern and call `os.Exit(run())` in `main`, so deferred cleanup in `run` runs before `os.Exit`.

## 10. Best practices

1. **Initialize maps explicitly.** Always use `make(map[K]V)` or a literal `map[K]V{}`. Never rely on a nil map being writable.
2. **Always assign append.** `s = append(s, v)` — make this a habit. Use a linter (staticcheck) to catch missed assignments.
3. **Use constants for exit codes.** Define `const (ExitOK = iota; ExitWarn; ExitCrit)` and use the names, not bare numbers.
4. **Use short variable declarations in if/for.** `if err := f(); err != nil` limits the scope of err to the if block, reducing confusion in long functions.
5. **Use defer for every resource.** Open file, immediately `defer f.Close()`. Lock mutex, immediately `defer mu.Unlock()`. This pattern prevents resource leaks even if the function returns early.
6. **Keep functions small and test them.** The `checkDisk` function that returns `(string, int)` is easy to test. `main` is not. Extract testable logic from `main` early.

## 11. Knowledge check

> Answers are in `exercises/L02_answers.md`.

1. What is the zero value of a `bool` variable in Go?
   - A) nil
   - B) 0
   - C) false
   - D) ""

2. You run `names = append(names, "api", "worker")`. Which statement is true?
   - A) `names` is modified in place; the original slice header is unchanged
   - B) `append` may return a different underlying array if capacity is exceeded; you must reassign
   - C) `append` always allocates a new array; the original is never modified
   - D) `append` works only with slices of strings

3. What does `v, ok := m["key"]` do when "key" is not present in map m?
   - A) Panics with a key-not-found error
   - B) Returns v as nil and ok as false
   - C) Returns v as the zero value for the map's value type and ok as false
   - D) Returns only an error value

4. You declare `var m map[string]int` and then write `m["cpu"] = 85`. What happens?
   - A) m is initialized automatically and the assignment succeeds
   - B) The program panics with "assignment to entry in nil map"
   - C) The assignment is silently ignored
   - D) A compile error: variable m not initialized

5. How many times and in what order do deferred functions run?
   - A) Once, in the order they were declared
   - B) Once each, in last-in-first-out (LIFO) order
   - C) Once, in first-in-first-out (FIFO) order
   - D) They do not run if the function returns an error

6. Which loop is NOT valid Go?
   - A) `for i := 0; i < 10; i++ { }`
   - B) `for i < 10 { }`
   - C) `while i < 10 { }`
   - D) `for { }`

7. You take a sub-slice `b := a[1:4]` and then write `b[0] = 99`. What effect does this have on `a`?
   - A) No effect; b is a copy
   - B) `a[0]` becomes 99
   - C) `a[1]` becomes 99
   - D) A runtime panic: slice out of bounds

8. Which package provides `Itoa` and `Atoi` for converting between integers and strings?
   - A) fmt
   - B) strconv
   - C) strings
   - D) unicode

## 12. Practical assignment

**Task:** Extend the disk checker to also check load average. Read `/proc/loadavg` on Linux (first field is the 1-minute load average as a float). Accept four flags: `--path`, `--disk-warn`, `--disk-crit`, `--load-warn`. Exit with the worst status across both checks. Write tests for the disk check and load check functions.

**Acceptance criteria:**
- The binary accepts all four flags.
- Exit code reflects the worst of the two checks.
- `go test ./...` passes.
- `go vet ./...` and `gofmt -l ./...` are clean.

## 13. Lesson summary

Go's type system is built around explicit types, zero values and compile-time checking. Variables are either declared with `var` (package or function scope) or `:=` (function scope only). Slices are views over arrays — sub-slices alias the same memory and append may reallocate. Maps are unordered hash tables; iteration order is random and writing to a nil map panics. Control flow uses only three keywords: `if`, `for` and `switch`; there is no `while`. Functions return multiple values; the last is conventionally an error. `defer` schedules cleanup in LIFO order when the function returns, but does not run after `os.Exit`. These rules together let you write safe, predictable Go tools starting from your Python knowledge.

## 14. Further learning

- **A Tour of Go, Basics** (go.dev/tour/basics) — interactive exercises for every type and control construct.
- **Go by Example: Slices and Maps** (gobyexample.com) — runnable slice and map examples.
- **The Go Blog: Arrays, Slices (and Strings)** (go.dev/blog/slices-intro) — deep dive into slice internals.
- **Effective Go: Control structures** (go.dev/doc/effective_go#control-structures) — idiomatic control flow from the Go team.
