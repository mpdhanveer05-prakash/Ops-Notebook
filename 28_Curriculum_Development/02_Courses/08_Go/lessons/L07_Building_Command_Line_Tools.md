---
id: C08-L07
title: "Building command-line tools"
course: C08
module: C08-M3
type: hands-on
level: intermediate
duration: 150
lab_id: C08-LAB07
status: draft
last_reviewed: 2026-11-18
validated_on: null
---

## 1. Lesson introduction

The tools infrastructure engineers use every day — `kubectl`, `terraform`, `gh` — are CLI applications with subcommands, persistent flags, structured output and graceful shutdown on Ctrl-C. This lesson builds `brewctl-go`, a command-line tool that talks to Brewbase, first using the standard `flag` package to understand the fundamentals, then with `cobra` to see how professional multi-subcommand CLIs are structured. You will learn how configuration precedence works (flags win over environment variables, which win over files, which win over defaults) and how to handle OS signals so an in-progress check stops cleanly.

## 2. Prerequisites

- C08-L06 (testing, the restructured health-check module).
- Familiarity with command-line tools and their `--flag value` syntax.

## 3. Learning objectives

1. Build a CLI with the standard `flag` package and `FlagSet`-based subcommands.
2. Rebuild it with `cobra` and compare the two approaches for a team tool.
3. Handle stdin, stdout, stderr, exit codes and OS signals for graceful interruption.
4. Apply configuration precedence (flags, environment, file, defaults) consistently.

## 4. Conceptual explanation

### os.Args and the flag package

`os.Args[0]` is the program name; `os.Args[1:]` are the arguments. The `flag` package parses them:

```go
host    := flag.String("host", "localhost", "API host")
port    := flag.Int("port", 8080, "API port")
verbose := flag.Bool("verbose", false, "verbose output")
flag.Parse()
// remaining args after flags: flag.Args()
```

`flag.Parse()` reads `os.Args[1:]`. Flags can appear as `--host=api` or `--host api` or `-host api` (all equivalent).

**FlagSet for subcommands:**
```go
listCmd := flag.NewFlagSet("list", flag.ExitOnError)
listLimit := listCmd.Int("limit", 10, "max results")

switch os.Args[1] {
case "list":
    listCmd.Parse(os.Args[2:])
    runList(*listLimit)
default:
    fmt.Fprintln(os.Stderr, "unknown command:", os.Args[1])
    os.Exit(1)
}
```

### cobra

`cobra` (github.com/spf13/cobra) is the de facto standard for multi-subcommand CLIs in the Go ecosystem (`kubectl`, `docker`, `gh` all use it):

```go
var rootCmd = &cobra.Command{
    Use:   "brewctl",
    Short: "Brewbase CLI",
}

var ordersCmd = &cobra.Command{
    Use:   "orders",
    Short: "Manage orders",
    RunE: func(cmd *cobra.Command, args []string) error {
        return runOrders(cmd)
    },
}

func init() {
    ordersCmd.Flags().Int("limit", 10, "max orders")
    rootCmd.AddCommand(ordersCmd)
}

func main() {
    if err := rootCmd.Execute(); err != nil {
        os.Exit(1)
    }
}
```

Cobra generates help text, shell completion and consistent error handling automatically.

### Key terms

| Term | Definition |
|---|---|
| **flag.FlagSet** | A named set of flags with its own Parse method; used to implement subcommands |
| **cobra.Command** | The building block of a cobra CLI; holds a Use, Short, Long, RunE and sub-commands |
| **PersistentFlags** | cobra flags inherited by all subcommands (e.g. --output, --config) |
| **os/signal** | Package for receiving OS signals in Go programs |
| **signal.NotifyContext** | Creates a context that is cancelled when the specified signals arrive |
| **exit code** | The integer returned to the shell; 0 = success, non-zero = failure |

### Configuration precedence

A well-behaved CLI tool applies configuration in this order (highest to lowest priority):

1. **Command-line flags** (`--timeout=5s`)
2. **Environment variables** (`BREWCTL_TIMEOUT=5s`)
3. **Configuration file** (`~/.brewctl.yaml`)
4. **Built-in defaults** (`timeout: 10s`)

Implement this explicitly — do not use a hidden global state. Each source is checked after the previous one and only overrides if a value was provided.

### Signal handling

```go
ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
defer stop()

// Pass ctx to all blocking operations
err := runCheck(ctx, checkers)
if err != nil && errors.Is(err, context.Canceled) {
    fmt.Fprintln(os.Stderr, "interrupted")
    os.Exit(130)  // 128 + SIGINT(2)
}
```

When the user presses Ctrl-C, the context is cancelled. Functions that accept a `context.Context` return `context.Canceled`. The tool prints a message and exits with code 130 (the conventional exit code for SIGINT).

### stdout vs stderr and table/JSON output

Write program output to stdout (so it can be piped). Write error messages and progress to stderr (so they do not pollute piped output). Exit codes communicate status to scripts.

For machine-parseable output, add a `--output json` flag:
```go
switch output {
case "json":
    enc := json.NewEncoder(os.Stdout)
    enc.Encode(results)
case "table":
    fmt.Println(formatTable(results))
}
```

## 5. Architecture and working principles

### brewctl-go command tree

```
brewctl-go
├── health          -- checks Brewbase health endpoints
│   └── --timeout
├── orders
│   ├── list        -- lists recent orders
│   │   └── --limit
│   └── count       -- prints order count
└── logs report     -- summarises logs
    └── --since
```

Each subcommand accepts `--output table|json` and `--config file`. The root command accepts `--verbose` as a persistent flag inherited by all subcommands.

## 6. Real-world engineering examples

**kubectl:** Uses cobra. Every resource verb (get, describe, apply, delete) is a subcommand. Persistent flags (`--namespace`, `--kubeconfig`) are defined on the root command and inherited by all subcommands.

**terraform:** Uses an internal CLI framework with similar patterns: global `-chdir`, per-subcommand flags, and strict stdout/stderr separation so `terraform output -json` is pipeable.

**Brewbase context:** `brewctl-go health` calls the `/healthz` endpoint of each Brewbase service and prints a colour-coded table (OK/FAIL). With `--output json`, the output is parsed by an alerting script.

## 7. Technical demonstration

### flag-based subcommands (minimal)

```go
package main

import (
    "flag"
    "fmt"
    "os"
)

func main() {
    if len(os.Args) < 2 {
        fmt.Fprintln(os.Stderr, "usage: brewctl <command>")
        os.Exit(1)
    }
    switch os.Args[1] {
    case "health":
        healthCmd := flag.NewFlagSet("health", flag.ExitOnError)
        timeout := healthCmd.Duration("timeout", 5*time.Second, "check timeout")
        healthCmd.Parse(os.Args[2:])
        runHealth(*timeout)
    default:
        fmt.Fprintln(os.Stderr, "unknown command:", os.Args[1])
        os.Exit(1)
    }
}
```

### cobra-based (production)

```bash
go get github.com/spf13/cobra@latest
```

See the lab for the full cobra implementation.

### Reading config from an env var

```go
host := flag.String("host", "localhost", "API host")
flag.Parse()

// Override with env var if flag was not set
if *host == "localhost" {
    if env := os.Getenv("BREWCTL_HOST"); env != "" {
        *host = env
    }
}
```

## 8. Hands-on lab

**Lab: C08-LAB07 — brewctl-go with subcommands**

See `labs/LAB07_Brewctl_Go_With_Subcommands/README.md`.

**Goal:** Build `brewctl-go` with `health`, `orders list` and `logs report` subcommands. Implement once with `flag` and once with `cobra`. Valid JSON output must be pipeable to `jq`.

**Success criteria:**
- Help text for every subcommand.
- `brewctl-go health --output json | jq '.status'` works.
- Correct exit codes from provided contract test.
- Ctrl-C stops an in-progress health check cleanly.

## 9. Common mistakes and troubleshooting

**`flag: flag provided but not defined` after `flag.Parse()`**
You are using `flag.Parse()` (global) but the flag was defined in a `FlagSet`. Use `fs.Parse(os.Args[2:])` where `fs` is the subcommand's FlagSet.

**Cobra `RunE` not propagating errors**
If you use `Run` instead of `RunE`, errors are silently ignored. Always use `RunE` and return errors; cobra's `Execute()` prints them.

**Signal handler not cancelling in-progress HTTP request**
Pass the context from `signal.NotifyContext` to `http.NewRequestWithContext`. Without it, the HTTP client ignores the signal.

**Output going to stderr when it should go to stdout**
`fmt.Println` writes to stdout. `fmt.Fprintln(os.Stderr, ...)` writes to stderr. Error messages must go to stderr.

**`flag.Parse()` called twice**
`cobra` calls `flag.Parse()` internally for persistent flags. Do not call it again in your `RunE` function.

## 10. Best practices

1. **Write program output to stdout, errors to stderr.** This allows piping: `tool | jq` works; error messages do not pollute the JSON stream.
2. **Use non-zero exit codes for failure.** Scripts that call your tool check the exit code, not the output.
3. **Handle Ctrl-C with signal.NotifyContext.** Pass the context to every blocking operation. Print "interrupted" and exit with code 130 (128 + SIGINT).
4. **Apply configuration precedence explicitly.** Flags > env > file > defaults. Never use an undocumented env var.
5. **Generate help text, not write it by hand.** `cobra` and `flag` both generate usage strings. Use short and long descriptions; they appear in `--help`.
6. **Test subcommands with integration-style tests.** Run the actual cobra command against a mock server; check exit code and stdout/stderr content.

## 11. Knowledge check

> Answers are in `exercises/L07_answers.md`.

1. What is the conventional exit code for a process killed by SIGINT (Ctrl-C)?
   - A) 1
   - B) 2
   - C) 128
   - D) 130

2. Which cobra feature allows a flag defined on the root command to be used by all subcommands?
   - A) GlobalFlags()
   - B) InheritedFlags()
   - C) PersistentFlags()
   - D) SharedFlags()

3. In a configuration precedence chain (flags > env > file > defaults), which value wins?
   - A) The file, because it is the most specific
   - B) The flag, because it is the most explicit user action
   - C) The environment, because it is set at the system level
   - D) The default, because it is always present

4. You want `brewctl health` output to be pipeable with `jq`. Which stream should JSON go to?
   - A) stderr
   - B) stdout
   - C) A log file
   - D) Both stdout and stderr

5. `signal.NotifyContext(ctx, os.Interrupt)` creates a context that:
   - A) Panics when Ctrl-C is pressed
   - B) Is cancelled when the process receives SIGINT
   - C) Sends a signal to all goroutines
   - D) Blocks until the process receives SIGINT

6. What does `flag.Args()` return after `flag.Parse()`?
   - A) All arguments including flags
   - B) Non-flag arguments remaining after parsing
   - C) The names of all defined flags
   - D) An error if any flag was invalid

7. cobra's `RunE` versus `Run`: which should you use?
   - A) Run — it is simpler and prints errors automatically
   - B) RunE — it returns an error that cobra handles and propagates
   - C) Both are equivalent; use either
   - D) RunE — it is faster because it skips error logging

8. Which package provides `signal.NotifyContext`?
   - A) os
   - B) syscall
   - C) os/signal
   - D) context

## 12. Practical assignment

**Task:** Extend `brewctl-go health` to read a list of targets from a YAML file (`--config targets.yaml`) and fall back to hardcoded defaults if the file is absent. Implement config precedence: `--host` flag > `BREWCTL_HOST` env var > config file host > "localhost".

**Acceptance criteria:**
- With no flags and no env var, the tool uses config file or default.
- `BREWCTL_HOST=api brewctl-go health` uses "api" as the host.
- `brewctl-go health --host staging` uses "staging" regardless of env var.
- Tests verify the precedence logic.

## 13. Lesson summary

Go CLIs start with `flag` for simple cases and graduate to `cobra` for multi-subcommand tools. Write output to stdout (pipeable) and errors to stderr (non-polluting). Exit codes communicate status to scripts — 0 is success, 1 is error, 130 is interrupted. Handle OS signals with `signal.NotifyContext` and pass the context to every blocking operation so Ctrl-C cancels them cleanly. Apply configuration precedence explicitly: flags beat env vars beat config files beat defaults. cobra generates help text, shell completion and consistent error handling; `kubectl`, `terraform` and `gh` all use it.

## 14. Further learning

- **cobra documentation** (github.com/spf13/cobra/blob/main/site/content/user_guide.md).
- **Go Blog: Command-line flags** (go.dev/doc/articles/wiki — flag section).
- **os/signal package docs** (pkg.go.dev/os/signal).
- **Go by Example: Command-Line Flags** (gobyexample.com/command-line-flags).
