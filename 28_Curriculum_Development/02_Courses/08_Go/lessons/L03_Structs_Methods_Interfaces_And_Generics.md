---
id: C08-L03
title: "Structs, methods, interfaces and generics"
course: C08
module: C08-M1
type: hands-on
level: beginner
duration: 150
lab_id: C08-LAB03
status: draft
last_reviewed: 2026-11-18
validated_on: null
---

## 1. Lesson introduction

A DevOps engineer writing a health-check daemon faces a recurring design question: how do you add a new check (say, an S3 bucket reachability probe) without touching the code that runs and reports all checks? In Go, the answer is an interface. The runner only knows about the interface; each checker implements it without knowing about the runner.

This lesson builds up to that design from first principles: structs define data, methods attach behaviour to types, and interfaces define contracts without inheritance. You will then see generics, Go's mechanism for writing type-safe helpers (like `Map` and `Filter`) once and reusing them across all types.

The concrete artefact you will build: a pluggable health-check engine where `HTTPChecker`, `TCPChecker` and `FileAgeChecker` all satisfy the same `Checker` interface and a `Runner` can execute all of them without knowing which concrete type it holds.

## 2. Prerequisites

- C08-L01 (toolchain, modules, go build).
- C08-L02 (types, slices, maps, control flow).
- Familiarity with the concept of a struct (record) and a method in any language.

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Define structs with field tags, use composite literals and embed one struct in another.
2. Attach methods to types, explain the difference between pointer and value receivers, and choose correctly.
3. Describe how Go interfaces are satisfied implicitly and apply the guideline "accept interfaces, return structs".
4. Use `io.Reader`, `io.Writer`, `fmt.Stringer` and `error` as examples of small, composable interfaces from the standard library.
5. Use type assertions and type switches to recover concrete types from an interface value.
6. Write a small generic helper (e.g. `Map`, `Filter`, `Keys`) using type parameters and constraints.
7. Explain the difference between a nil interface and an interface holding a nil pointer and avoid the nil-interface trap.

## 4. Conceptual explanation

### Structs and composite literals

A struct groups related fields into a named type:

```go
type Checker struct {
    Name    string
    Timeout time.Duration
}

// Composite literal: name all fields (preferred)
c := Checker{Name: "api", Timeout: 5 * time.Second}

// Positional literal (avoid: order-dependent and breaks on new fields)
c2 := Checker{"api", 5 * time.Second}
```

**Field tags** are string metadata on struct fields, used by packages like `encoding/json` and `encoding/xml`:

```go
type Config struct {
    Host    string        `json:"host"`
    Port    int           `json:"port,omitempty"`
    Timeout time.Duration `json:"timeout_ms"`
}
```

The tag is a raw string literal; standard packages use `key:"value,option"` syntax. Field tags are not enforced at compile time — a misspelling compiles silently, so use `go vet` or `staticcheck` to validate them.

### Embedding

Embedding promotes fields and methods from one struct into another without inheritance:

```go
type Base struct {
    Name string
}

func (b Base) Describe() string { return "checker: " + b.Name }

type HTTPChecker struct {
    Base       // embedded: HTTPChecker.Name and HTTPChecker.Describe() promoted
    URL string
}

h := HTTPChecker{Base: Base{Name: "api"}, URL: "https://api.example.com/health"}
fmt.Println(h.Describe()) // "checker: api"
fmt.Println(h.Name)       // promoted field: "api"
```

Embedding is not subtyping. `HTTPChecker` is not a `Base`; it just has access to `Base`'s fields and methods as if they were its own.

### Methods: value vs pointer receivers

A method is a function with a receiver argument placed before the function name:

```go
// Value receiver: receives a copy of c
func (c Checker) String() string {
    return fmt.Sprintf("%s (timeout=%s)", c.Name, c.Timeout)
}

// Pointer receiver: receives a pointer; can modify c
func (c *Checker) SetTimeout(d time.Duration) {
    c.Timeout = d
}
```

**When to use pointer receivers:**
- When the method needs to modify the receiver.
- When the struct is large (copying is expensive).
- When the type has pointer-receiver methods already (mixing is allowed but confusing — be consistent).

**When copying matters:** Value receivers copy the struct at every call. For a struct with a mutex (`sync.Mutex`) you must use a pointer receiver — copying a mutex copies the lock state and is a data race.

### Key terms

| Term | Definition |
|---|---|
| **struct** | A named aggregate type grouping fields |
| **composite literal** | Syntax to create a struct, slice or map value inline |
| **embedding** | Including one type inside another; promotes fields and methods |
| **value receiver** | Method receives a copy; cannot modify the original |
| **pointer receiver** | Method receives the address; can modify the original |
| **interface** | A set of method signatures; satisfied implicitly by any type that has those methods |
| **type assertion** | `v.(T)` — extracts the concrete value T from an interface |
| **type switch** | `switch v := i.(type)` — dispatches on the runtime type |
| **type parameter** | A placeholder for a concrete type in a generic function or type |
| **constraint** | Specifies which types are allowed for a type parameter |

### Interfaces: implicit satisfaction

An interface is a list of method signatures. Any type that has all those methods automatically satisfies the interface — no `implements` keyword:

```go
type Checker interface {
    Check(ctx context.Context) (string, error)
}

// HTTPChecker satisfies Checker if it has Check(ctx) (string, error)
type HTTPChecker struct { URL string }

func (h HTTPChecker) Check(ctx context.Context) (string, error) {
    req, err := http.NewRequestWithContext(ctx, "GET", h.URL, nil)
    if err != nil {
        return "", err
    }
    resp, err := http.DefaultClient.Do(req)
    if err != nil {
        return "", err
    }
    resp.Body.Close()
    return fmt.Sprintf("HTTP %d", resp.StatusCode), nil
}
```

**Accept interfaces, return structs:** Functions should accept interfaces so callers can pass any conforming type (including fakes in tests). Functions should return concrete struct types so callers can access fields without a type assertion.

### Standard library interfaces

Go's standard library is built on small interfaces:

| Interface | Package | Methods |
|---|---|---|
| `io.Reader` | `io` | `Read(p []byte) (n int, err error)` |
| `io.Writer` | `io` | `Write(p []byte) (n int, err error)` |
| `fmt.Stringer` | `fmt` | `String() string` |
| `error` | builtin | `Error() string` |

A type implementing `fmt.Stringer` controls how `fmt.Println` and `%v` format it.

### Type assertions and type switches

```go
var c Checker = HTTPChecker{URL: "https://example.com"}

// Single assertion: panics if c is not HTTPChecker
h := c.(HTTPChecker)

// Safe assertion: ok is false instead of panic
h, ok := c.(HTTPChecker)

// Type switch: dispatch on runtime type
switch v := c.(type) {
case HTTPChecker:
    fmt.Println("HTTP checker:", v.URL)
case TCPChecker:
    fmt.Println("TCP checker:", v.Addr)
default:
    fmt.Println("unknown checker")
}
```

### Generics

Since Go 1.18, functions and types can have type parameters:

```go
// Map applies f to every element of s and returns a new slice.
func Map[T, U any](s []T, f func(T) U) []U {
    out := make([]U, len(s))
    for i, v := range s {
        out[i] = f(v)
    }
    return out
}

names := Map([]int{1, 2, 3}, strconv.Itoa) // []string{"1", "2", "3"}
```

**Constraints** restrict which types are allowed:

```go
type Number interface {
    ~int | ~int64 | ~float64
}

func Sum[T Number](s []T) T {
    var total T
    for _, v := range s {
        total += v
    }
    return total
}
```

The `~` prefix means "any type whose underlying type is int".

### The nil interface trap

A nil interface and an interface holding a nil pointer are not equal:

```go
var c Checker              // nil interface: both type and value are nil
var h *HTTPChecker = nil   // typed nil pointer

var c2 Checker = h         // interface holds (*HTTPChecker, nil)
fmt.Println(c == nil)      // true
fmt.Println(c2 == nil)     // false! the interface has a type (*HTTPChecker)
```

If you return a typed nil from a function that returns an interface, callers checking `err != nil` will see it as non-nil. Always return a bare `nil` from interface-returning functions:

```go
// WRONG: returns (*MyError)(nil) which is not == nil
func run() error {
    var err *MyError
    return err
}

// CORRECT: return untyped nil
func run() error {
    return nil
}
```

## 5. Architecture and working principles

### The pluggable health-check engine

The design separates three concerns:

```
Checker interface ← satisfied by HTTPChecker, TCPChecker, FileAgeChecker
Runner           ← holds []Checker, iterates and prints results
main             ← wires up concrete checkers and passes to Runner
```

The `Runner` never imports the checker types — it only imports the `Checker` interface (or they live in the same package). Adding a new checker requires:

1. Define a new struct with a `Check(ctx) (string, error)` method.
2. Create an instance and append it to the slice passed to `Runner`.

No changes to `Runner`. This is the open/closed principle: open for extension, closed for modification.

```mermaid
%% C08-D02 Interfaces as plug points (Checker and implementations)
%% Used in: C08-L03. Alt text: A class diagram showing the Checker interface satisfied implicitly by HTTPChecker, TCPChecker, FileAgeChecker and FakeChecker, with a Runner holding a slice of Checker values and knowing nothing about the concrete types.
classDiagram
    class Checker {
        <<interface>>
        +Check(ctx context.Context) string, error
    }

    class HTTPChecker {
        +Name string
        +URL string
        +Check(ctx context.Context) string, error
    }

    class TCPChecker {
        +Name string
        +Addr string
        +Check(ctx context.Context) string, error
    }

    class FileAgeChecker {
        +Name string
        +Path string
        +MaxAge time.Duration
        +Check(ctx context.Context) string, error
    }

    class FakeChecker {
        +Result string
        +Err error
        +Check(ctx context.Context) string, error
    }

    class Runner {
        +Checkers []Checker
        +Timeout time.Duration
        +RunAll()
    }

    Checker <|.. HTTPChecker : satisfies
    Checker <|.. TCPChecker : satisfies
    Checker <|.. FileAgeChecker : satisfies
    Checker <|.. FakeChecker : satisfies
    Runner o-- Checker : holds
```

*Figure 1: The Checker interface as a plug point. Runner holds a `[]Checker` and calls `Check` on each — it never imports or names the concrete types. Adding a new checker (e.g., S3BucketChecker) requires only defining a struct with a `Check` method; no change to Runner.*

## 6. Real-world engineering examples

**Kubernetes health checks:** `k8s.io/client-go` uses an `Interface` for the Kubernetes client so tests can pass a fake client rather than hitting a real cluster. Any struct with the required methods satisfies the interface.

**Prometheus exporters:** Prometheus defines a `Collector` interface with `Describe` and `Collect` methods. Any Go type implementing those two methods can be registered with the Prometheus registry.

**Brewbase context:** The orders-api's `/healthz` endpoint runs three checks: database ping, Redis ping and a stale-data staleness check. Each check is a different struct, but all satisfy a common `HealthChecker` interface so the HTTP handler can iterate them uniformly.

## 7. Technical demonstration

### Defining and wiring the pluggable engine

```go
package main

import (
    "context"
    "fmt"
    "net"
    "net/http"
    "os"
    "time"
)

// Checker is the plug point: any type with Check satisfies it.
type Checker interface {
    Check(ctx context.Context) (string, error)
}

// HTTPChecker calls an HTTP endpoint.
type HTTPChecker struct {
    Name string
    URL  string
}

func (h HTTPChecker) Check(ctx context.Context) (string, error) {
    req, _ := http.NewRequestWithContext(ctx, "GET", h.URL, nil)
    resp, err := http.DefaultClient.Do(req)
    if err != nil {
        return h.Name, err
    }
    resp.Body.Close()
    if resp.StatusCode >= 400 {
        return h.Name, fmt.Errorf("HTTP %d", resp.StatusCode)
    }
    return h.Name + " OK", nil
}

// TCPChecker dials a TCP address.
type TCPChecker struct {
    Name string
    Addr string
}

func (t TCPChecker) Check(ctx context.Context) (string, error) {
    d := net.Dialer{}
    conn, err := d.DialContext(ctx, "tcp", t.Addr)
    if err != nil {
        return t.Name, err
    }
    conn.Close()
    return t.Name + " OK", nil
}

// Runner executes all checkers.
type Runner struct {
    Checkers []Checker
    Timeout  time.Duration
}

func (r Runner) RunAll() {
    ctx, cancel := context.WithTimeout(context.Background(), r.Timeout)
    defer cancel()
    for _, c := range r.Checkers {
        msg, err := c.Check(ctx)
        if err != nil {
            fmt.Printf("FAIL  %s: %v\n", msg, err)
        } else {
            fmt.Printf("OK    %s\n", msg)
        }
    }
}

func main() {
    r := Runner{
        Timeout: 5 * time.Second,
        Checkers: []Checker{
            HTTPChecker{Name: "api", URL: "https://httpbin.org/status/200"},
            TCPChecker{Name: "dns", Addr: "8.8.8.8:53"},
        },
    }
    r.RunAll()
    os.Exit(0)
}
```

Adding a `FileAgeChecker` requires zero changes to `Runner` or `main` (beyond registering it):

```go
type FileAgeChecker struct {
    Name    string
    Path    string
    MaxAge  time.Duration
}

func (f FileAgeChecker) Check(ctx context.Context) (string, error) {
    info, err := os.Stat(f.Path)
    if err != nil {
        return f.Name, err
    }
    age := time.Since(info.ModTime())
    if age > f.MaxAge {
        return f.Name, fmt.Errorf("file is %s old (max %s)", age.Round(time.Second), f.MaxAge)
    }
    return f.Name + " OK", nil
}
```

## 8. Hands-on lab

**Lab: C08-LAB03 — A pluggable health-check engine**

See `labs/LAB03_A_Pluggable_Health_Check_Engine/README.md`.

**Goal:** Build a health-check engine where adding a new checker requires no changes to the runner. Implement `HTTPChecker`, `TCPChecker` and `FileAgeChecker`, each satisfying a `Checker` interface. Write a `FakeChecker` usable in unit tests.

**Success criteria:**
- `go test ./...` passes including tests that use `FakeChecker`.
- Running the binary produces OK/FAIL lines for each registered checker.
- `go vet ./...` and `gofmt -l ./...` are clean.
- Adding a fourth checker touches no existing files in the runner package.

## 9. Common mistakes and troubleshooting

**Pointer receiver on value variable**
If a method has a pointer receiver (`*T`), you can only call it through a pointer or an addressable value. Calling it on a non-addressable value (a function return or a map element) fails to compile.

```go
// TCPChecker has only value receivers: OK to put in interface
// If Check were (*TCPChecker), you would need &TCPChecker{...} in the slice
checkers := []Checker{TCPChecker{Name: "dns", Addr: "8.8.8.8:53"}} // OK
```

**Accidentally satisfying the interface with a pointer but passing a value**
If `Check` is on `*HTTPChecker`, then `HTTPChecker{}` does not satisfy `Checker` — `*HTTPChecker` does. The compile error says "HTTPChecker does not implement Checker (Check method has pointer receiver)".

**Forgetting to cancel the context**
Always pair `context.WithTimeout` or `context.WithCancel` with a `defer cancel()`. Forgetting leaks the goroutine monitoring the deadline.

**nil interface vs interface holding nil pointer**
Returning a typed nil pointer from a function that returns `error` or any interface gives a non-nil interface value. Use bare `return nil` from interface-typed return paths.

**Embedding vs composition**
Embedding promotes methods but does not make the outer type a subtype. `HTTPChecker` is not a `Base`; `HTTPChecker` just has access to `Base`'s methods as if they were its own. Polymorphism is achieved through interfaces, not embedding.

**Generic constraints too broad**
Using `any` as a constraint allows any type, which means you can only use operations defined on all types. If you need `+`, use a numeric constraint like `~int | ~float64`. If you need comparison, use `comparable`.

## 10. Best practices

1. **Keep interfaces small.** The `Checker` interface has one method. Single-method interfaces (like `io.Reader`) are the most flexible and easiest to implement in tests.
2. **Accept interfaces, return structs.** Accept `io.Reader` not `*os.File`; return `*Runner` not an interface. This maximises caller flexibility without sacrificing type information.
3. **Be consistent with receiver types.** If any method on a type has a pointer receiver, prefer pointer receivers for all methods on that type.
4. **Document interface satisfaction.** Use a compile-time check: `var _ Checker = HTTPChecker{}`. This line does nothing at runtime but fails to compile if `HTTPChecker` stops satisfying `Checker`.
5. **Provide a fake in the same package.** A `FakeChecker` with configurable responses makes unit tests deterministic without network calls.
6. **Use generics for algorithms, not data models.** `Map`, `Filter` and `Keys` are ideal. Generic business logic types are rarely worth the complexity — wait until duplication is obvious.

## 11. Knowledge check

> Answers are in `exercises/L03_answers.md`.

1. You define `type HTTPChecker struct { URL string }` and add `func (h HTTPChecker) Check(ctx context.Context) (string, error)`. Which statement is correct?
   - A) `HTTPChecker` explicitly declares that it implements `Checker` with an `implements` keyword
   - B) `HTTPChecker` satisfies `Checker` automatically because it has the required method
   - C) `HTTPChecker` only satisfies `Checker` if it also embeds `Checker`
   - D) You must register `HTTPChecker` with a global interface registry

2. When should you prefer a pointer receiver over a value receiver?
   - A) Always; pointer receivers are more efficient in all cases
   - B) When the method needs to modify the receiver or the struct contains a mutex
   - C) Only when the struct has more than three fields
   - D) When the struct implements an interface

3. What does the guideline "accept interfaces, return structs" mean for a function?
   - A) The function's parameters must all be interfaces; return types must all be structs
   - B) Parameters typed as interfaces allow callers to pass any conforming type; returning a concrete struct preserves full type information
   - C) You must never return an interface from any function
   - D) Structs should always embed interfaces

4. You write `var c Checker = (*HTTPChecker)(nil)`. What is `c == nil`?
   - A) true, because the pointer is nil
   - B) false, because the interface holds a type (*HTTPChecker) even though the value is nil
   - C) A compile error: cannot assign nil pointer to interface
   - D) true, because Go treats all nil values as nil interfaces

5. Which standard library type is a one-method interface for reading bytes?
   - A) `io.ReadWriter`
   - B) `fmt.Stringer`
   - C) `io.Reader`
   - D) `bytes.Buffer`

6. You want `Map[T, U any](s []T, f func(T) U) []U`. What does the `any` constraint allow?
   - A) Only types with a `String()` method
   - B) Only comparable types
   - C) Any type, but inside the function you can only use operations valid for all types
   - D) Any numeric type

7. You write `h, ok := c.(HTTPChecker)`. What happens if `c` does not hold an `HTTPChecker`?
   - A) The program panics
   - B) `ok` is false and `h` is the zero value of `HTTPChecker`
   - C) `ok` is false and `h` is nil
   - D) A compile error: type assertion requires matching types

8. You embed `Base` in `HTTPChecker`. Which statement is correct about the relationship?
   - A) `HTTPChecker` is a subtype of `Base`; it can be used anywhere `Base` is expected
   - B) `HTTPChecker` promotes `Base`'s fields and methods but is not a subtype of `Base`
   - C) Embedding causes `HTTPChecker` to inherit `Base`'s fields only, not its methods
   - D) You need to call `super()` to initialize the embedded `Base`

## 12. Practical assignment

**Task:** Add a `FileAgeChecker` to the engine from LAB03. It checks that a given file has been modified within a maximum age (e.g. 5 minutes). Write two tests: one where the file is fresh (should return nil error) and one where the file is too old (should return a non-nil error). Use `os.Chtimes` to set the modification time in tests.

**Acceptance criteria:**
- `FileAgeChecker` satisfies `Checker` without modifying `Runner`.
- Tests pass with `go test ./...`.
- `go vet ./...` and `gofmt -l ./...` are clean.

## 13. Lesson summary

Go achieves polymorphism through interfaces, not inheritance. Any type that has the required methods implicitly satisfies an interface — no declaration needed. This enables the "accept interfaces, return structs" design pattern and makes testing easy with fakes. Methods use value or pointer receivers; use pointer receivers when the method modifies the receiver or the struct contains a mutex. Embedding promotes fields and methods but is not subtyping. Generic functions use type parameters with constraints to write reusable algorithms like `Map` and `Filter`. The nil-interface trap — returning a typed nil from an interface-typed function — is a common source of `if err != nil` bugs; always return bare `nil` from interface-typed return paths.

## 14. Further learning

- **A Tour of Go: Methods and Interfaces** (go.dev/tour/methods) — interactive exercises on all interface topics.
- **The Go Blog: The Laws of Reflection** (go.dev/blog/laws-of-reflection) — how interfaces are represented at runtime; essential for understanding type assertions.
- **Effective Go: Interfaces and other types** (go.dev/doc/effective_go#interfaces) — the Go team's guidance on interface design.
- **Go 1.18 Generics tutorial** (go.dev/doc/tutorial/generics) — the official tutorial with `Map` and `Filter` examples.
- **GopherCon 2015: Embrace the Interface** — Rob Pike's talk on designing with small interfaces.
