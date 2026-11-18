---
id: C08-L01
title: "Why Go for infrastructure, and the toolchain"
course: C08
module: C08-M1
type: hands-on
level: beginner
duration: 90
lab_id: C08-LAB01
status: draft
last_reviewed: 2026-11-18
validated_on: null
---

## 1. Lesson introduction

Kubernetes, Docker, Terraform, Prometheus, Grafana Agent, Cilium, CoreDNS — almost every tool that runs modern infrastructure is written in Go. When you join an SRE or platform engineering team, you will read Go code, extend Go tools and eventually write your own. This lesson explains why Go became the language of infrastructure, what the Go toolchain does, and how to set up a module and produce your first binary in under ten minutes.

The problem you will solve: a team asks you to ship a small diagnostic binary that prints the hostname, OS, architecture, CPU count and Go version on any Linux server. It must run without installing anything, start instantly and be single a file you can push with scp. You will discover, almost immediately, that Go is precisely designed to produce exactly that.

## 2. Prerequisites

- Completed C05 Python, specifically C05-L05 (functions and modules), so you understand compiled versus interpreted languages and have written scripts with return values and exit codes.
- Comfortable with the Linux terminal: changing directories, setting PATH, running scripts.
- Git installed and configured.
- A shell (bash, zsh or Windows PowerShell under WSL2).

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Explain why infrastructure software (Kubernetes, Docker, Terraform, Prometheus) is written in Go and when Go beats Python for a tool.
2. Install a supported Go release and create a module with `go mod init`.
3. Use `go run`, `go build`, `go test`, `go vet` and `gofmt`, and explain what each command does.
4. Read `go.mod` and `go.sum`, including the `go` and `toolchain` directives.

## 4. Conceptual explanation

### Why infrastructure teams pick Go

Go was designed at Google in 2007 and released in 2009 to solve a specific set of problems: compile quickly even on large codebases, deploy as single static binaries, provide first-class concurrency and do not require a runtime environment to be installed on target machines. Those properties map almost perfectly onto what operations tools need.

| Property | Go | Python |
|---|---|---|
| Deployment | Single static binary (CGO_ENABLED=0) | Interpreter + virtualenv + packages |
| Start-up time | Milliseconds | Tens of milliseconds to seconds |
| Concurrency | Goroutines, channels (built into the language) | Threads, asyncio, multiprocessing (all more complex) |
| Type safety | Statically typed, checked at compile time | Dynamically typed, errors at runtime |
| Ecosystem | Almost everything needed for infra is in the stdlib | Rich ecosystem, but heavy dependencies |
| Cross-compilation | One command, any OS/arch | Complex with PyInstaller or similar |

Python still wins for data manipulation, quick one-off scripts and anything where the ecosystem of PyPI libraries matters more than deployment simplicity. Go wins when you need to ship a binary that runs on a server fleet, handle thousands of concurrent HTTP requests, or write code that people will maintain in a large team.

### Key terms

| Term | Definition |
|---|---|
| **Module** | A collection of Go packages versioned together, defined by a `go.mod` file at the root |
| **Package** | A directory of `.go` source files; the unit of compilation and namespacing |
| **GOROOT** | Where the Go installation lives (the standard library and toolchain) |
| **GOPATH** | Legacy workspace directory; in module mode (since Go 1.11) only matters for `go install` targets |
| **Module path** | The import path prefix for all packages in the module, e.g. `github.com/acme/brewctl` |
| **go.mod** | The module manifest: module path, minimum Go version, dependencies |
| **go.sum** | Cryptographic checksums for every module version the build depends on |
| **toolchain** | The specific compiler release used, distinct from the `go` language version minimum |
| **gofmt** | The official formatter; Go code has one style, enforced by the tool |
| **go vet** | Static analyser built into the toolchain; catches common bugs that compile but are wrong |

### GOROOT versus GOPATH versus module mode

Older Go tutorials tell you to put everything under `$GOPATH/src`. Ignore that. Since Go 1.11 the standard way to work is **module mode**: you create a directory anywhere, run `go mod init <module-path>`, and the toolchain manages dependencies automatically. GOPATH still exists as the default location for `go install`-ed binaries (`$GOPATH/bin`), but you do not put your source code there.

GOROOT is where Go itself is installed. You rarely need to touch it; the toolchain manages it.

### The go and toolchain directives in go.mod

```
module github.com/acme/brewctl

go 1.24

toolchain go1.24.3
```

The `go` line specifies the minimum language version your code requires. Features added in newer Go versions (such as new standard library functions or syntax) will not work if the go line is set too low. The `toolchain` line pins the exact compiler version for reproducibility. When `GOTOOLCHAIN=auto` (the default), the toolchain automatically downloads the right version if the one installed is older. This means you can pin and upgrade toolchains in `go.mod` the same way you pin dependency versions.

### The Go release policy

The Go team supports the two most recent minor releases. At any given time, Go 1.N and Go 1.N-1 receive security patches; older releases are unsupported. For infrastructure tools this matters: a tool written with Go 1.22's new routing patterns needs at least Go 1.22 to compile, and production clusters should be on a supported release.

## 5. Architecture and working principles

### How go build produces a single binary

```mermaid
%% C08-D01 From go build to a single binary (toolchain pipeline)
%% Used in: C08-L01. Alt text: A flowchart showing the Go toolchain stages from source files through the compiler, assembler and linker to a single executable binary, with go vet and gofmt as pre-build quality checks.
flowchart LR
    src["Source files\n(.go)"]
    vet["go vet\n(static analysis)"]
    fmt["gofmt\n(formatting)"]
    compile["Compiler\n(gc)"]
    asm["Assembler\n(.s files)"]
    link["Linker"]
    bin["Binary\n(single file)"]

    src --> vet
    src --> fmt
    src --> compile
    compile --> link
    asm --> link
    link --> bin

    style bin fill:#2a9d8f,color:#fff
    style src fill:#264653,color:#fff
```

*Figure 1: The Go build pipeline. Source files pass through go vet for static checks and gofmt for formatting review, then the gc compiler produces object files, the assembler handles any .s assembly, and the linker combines everything into a single executable with no external dependencies.*

**Numbered flow:**

1. You write `.go` source files in a directory (a package).
2. `go vet ./...` checks the source for common bugs — unused results, `Printf` format mismatches, unreachable code — without compiling.
3. `gofmt` (or `gofmt -w`) formats source files to the canonical style. `gofmt -l ./...` lists files that need formatting.
4. `go build ./...` invokes the `gc` compiler on each package, producing object files.
5. Any `.s` assembly files (rare in application code) are processed by the assembler.
6. The linker combines all object files and the used parts of the standard library into a single statically linked executable.
7. With `CGO_ENABLED=0`, no C libraries are linked — the binary runs on any Linux with the right architecture, no libc required.

### go run versus go build versus go install

| Command | What it does | When to use |
|---|---|---|
| `go run main.go` | Compiles and runs in one step, no binary on disk | Quick experiments during development |
| `go build -o ./bin/tool .` | Produces a binary at the specified path | CI, shipping, running manually |
| `go install ./cmd/tool` | Builds and copies the binary to `$GOPATH/bin` | Installing tools you want on your PATH |

## 6. Real-world engineering examples

**Kubernetes control plane:** Every component (kube-apiserver, kube-scheduler, kube-controller-manager) is a single Go binary with no runtime dependencies. When a node needs a new kube-proxy, the update process is: copy binary, restart process. No package manager, no dependency resolution at deploy time.

**Terraform CLI:** The `terraform` binary includes every provider built into the core plus the HCL parser, the state engine and the HTTP client. A team can pin a Terraform version in CI by simply storing the binary in an S3 bucket. This determinism is only possible because Go links everything statically.

**Brewbase context:** The Brewbase orders API is Node.js (dynamic, requires Node installed). If the team ever needs a sidecar that watches the orders queue and enforces a timeout, they would write it in Go: compile once, deploy as a 12 MB container with a FROM scratch base, and restart in under 50 ms.

## 7. Technical demonstration

### Install Go

**Ubuntu 24.04 / WSL2:**
```bash
# Download the official release (replace with the current supported version)
wget https://go.dev/dl/go1.24.3.linux-amd64.tar.gz
sudo rm -rf /usr/local/go
sudo tar -C /usr/local -xzf go1.24.3.linux-amd64.tar.gz
echo 'export PATH=$PATH:/usr/local/go/bin' >> ~/.profile
source ~/.profile
```

**Verify:**
```bash
go version
```

Expected output (versions may differ):
```
go version go1.24.3 linux/amd64
```

### Create a module and your first program

```bash
mkdir hostinfo && cd hostinfo
go mod init github.com/example/hostinfo
```

This creates `go.mod`:
```
module github.com/example/hostinfo

go 1.24
```

Create `main.go`:
```go
package main

import (
	"fmt"
	"os"
	"runtime"
)

func main() {
	hostname, err := os.Hostname()
	if err != nil {
		fmt.Fprintln(os.Stderr, "hostname:", err)
		os.Exit(1)
	}
	fmt.Println("Hostname:", hostname)
	fmt.Println("OS:      ", runtime.GOOS)
	fmt.Println("Arch:    ", runtime.GOARCH)
	fmt.Println("CPUs:    ", runtime.NumCPU())
	fmt.Println("Go:      ", runtime.Version())
}
```

Run without building a binary:
```bash
go run .
```

Expected output:
```
Hostname: dev-machine
OS:       linux
Arch:     amd64
CPUs:     8
Go:       go1.24.3
```

Build a binary:
```bash
go build -o hostinfo .
./hostinfo
```

The binary exists on disk and runs with no Go installation required.

### Check formatting and vet

```bash
gofmt -l .   # lists files needing formatting; nothing means you are clean
go vet ./... # reports nothing if the code is clean
```

If `gofmt -l .` lists your file, run `gofmt -w .` to auto-format. CI pipelines typically fail if `gofmt -l ./...` has any output.

### Reading go.sum

After adding any dependency, `go.sum` gains an entry per module version:
```
golang.org/x/sys v0.21.0 h1:...==
golang.org/x/sys v0.21.0/go.mod h1:...==
```

Each line has: module path, version, hash type, hash. The hash covers either the full module zip (`h1:`) or just the `go.mod` (`/go.mod h1:`). These are checked against the public checksum database (sum.golang.org) so you cannot silently swap a dependency.

## 8. Hands-on lab

**Lab: C08-LAB01 — A host-info tool in Go**

See `labs/LAB01_A_Host_Info_Tool_In_Go/README.md` for the full lab guide.

**Goal:** Create a module named `github.com/example/hostinfo`, extend the demo above to also print total and free memory using `runtime.MemStats`, build the binary, then copy it to `/tmp/hostinfo` and run it without the Go toolchain on PATH.

**Success criteria:**
- `go vet ./...` reports no issues.
- `gofmt -l ./...` prints nothing (no files need reformatting).
- The binary runs from `/tmp/hostinfo` and prints all six fields.
- `file ./hostinfo` shows `ELF 64-bit LSB executable, statically linked`.

## 9. Common mistakes and troubleshooting

**`go: command not found` after installation**
You forgot to source your profile or add Go to PATH. Run `source ~/.profile` or open a new terminal. Verify with `echo $PATH | grep go`.

**`no required module provides...`**
You are outside a module (no `go.mod` in the current directory or any parent). Run `go mod init <module-path>` first.

**`package main: build constraints exclude all Go files`**
The file has a `//go:build` constraint that does not match your OS. Remove it or build with the correct GOOS.

**Binary not found after `go build`**
By default `go build .` puts the binary in the current directory named after the module or directory. Use `-o ./bin/tool` to control the output path.

**`go.sum` is out of date**
Run `go mod tidy` to synchronise it.

**GOTOOLCHAIN error on older Go**
If you have Go 1.21 or older installed and your `go.mod` requires 1.24, the toolchain line triggers a download. Set `GOTOOLCHAIN=local` to prevent this or install the correct version.

## 10. Best practices

1. **Pin the Go version in go.mod.** Set the `go` line to exactly the version you develop with. Use `toolchain go1.X.Y` for reproducible builds in CI.
2. **Run `go vet ./...` and `gofmt -l ./...` in CI.** Both must be clean before merging. Many teams add this as a pre-commit hook.
3. **Use meaningful module paths.** `github.com/yourorg/toolname` is better than `toolname` even for internal tools; the module path is part of every import statement.
4. **Do not commit vendor/ unless you need to.** For most tools `go.sum` plus module proxy is enough. Add vendor only when your CI has no internet access.
5. **Check the Go release calendar.** Run on a supported release (one of the two newest minors). Set a quarterly reminder to upgrade.
6. **Prefer `go build ./...` to `go build main.go`.** The `./...` pattern builds all packages in the module and catches compilation errors in packages that are not main.

## 11. Knowledge check

> Answers are in `exercises/L01_answers.md`.

1. What is the primary deployment advantage of a Go binary compiled with `CGO_ENABLED=0`?
   - A) It is smaller than a Python wheel
   - B) It runs on any Linux machine with the right CPU architecture without installing anything
   - C) It runs faster because it skips garbage collection
   - D) It can be run on any OS without recompiling

2. Which file records the cryptographic hashes of every dependency version your module uses?
   - A) go.mod
   - B) go.lock
   - C) go.sum
   - D) .goversion

3. You run `go vet ./...` and it reports `printf: Println call has arguments but no formatting directives`. What does this mean?
   - A) You called `fmt.Println` with extra arguments that will be silently discarded
   - B) You called `fmt.Printf` with a format string but forgot the `%v` verb
   - C) You called `fmt.Println` where the analyser expected `fmt.Printf`
   - D) vet only catches formatting issues in `log.Printf`, not `fmt.Println`

4. What does the `toolchain go1.24.3` line in `go.mod` control?
   - A) The minimum language version the code is written against
   - B) The exact compiler release used for reproducible builds, downloaded automatically if needed
   - C) The Go runtime version installed on target servers
   - D) The version of `gofmt` applied to the source

5. A teammate runs `gofmt -l ./...` and sees several filenames printed. What should they do?
   - A) Nothing — the output is informational
   - B) Run `gofmt -w ./...` to auto-format and commit the result
   - C) Delete and recreate those files
   - D) Add a `.gofmtignore` to suppress the warnings

6. You build a binary on your laptop (darwin/arm64) for a Linux server (linux/amd64). Which command is correct?
   - A) `go build -arch amd64 -os linux .`
   - B) `GOOS=linux GOARCH=amd64 go build -o tool-linux .`
   - C) `go build --target linux/amd64 .`
   - D) `go cross-compile linux/amd64 .`

7. The Go project supports the two most recent minor releases. If Go 1.26 is current, which release is NOT supported?
   - A) Go 1.26
   - B) Go 1.25
   - C) Go 1.24
   - D) Go 1.23

8. Which command compiles and runs a Go program in one step without leaving a binary on disk?
   - A) `go compile main.go`
   - B) `go exec main.go`
   - C) `go run main.go`
   - D) `go start main.go`

## 12. Practical assignment

**Task:** Extend the `hostinfo` module with a `--json` flag that prints the same six fields as a JSON object instead of plain text. The JSON keys should be `hostname`, `os`, `arch`, `cpus`, `go_version` and `free_memory_mb`. The binary must still pass `go vet ./...` and `gofmt -l ./...`.

**Acceptance criteria:**
- `./hostinfo` produces the same plain text output as before.
- `./hostinfo --json` produces valid JSON (parseable by `python3 -m json.tool`).
- `go vet ./...` and `gofmt -l ./...` are both clean.
- `go test ./...` passes (write one test that calls the struct that holds host info and checks the hostname is non-empty).

See `exercises/L01_hints.md` for hints and `exercises/L01_solution.md` for the reference solution.

## 13. Lesson summary

Go produces single statically linked binaries that run anywhere on the right CPU architecture with no runtime installed. This property, combined with fast compilation, first-class concurrency and a strict type system, explains why nearly all modern infrastructure tools are written in Go. The Go toolchain is a single `go` binary: `go mod init` creates a module, `go build` compiles it, `go run` runs without building, `go vet` catches bugs and `gofmt` enforces the one true style. The `go.mod` file records the module path and minimum language version; `go.sum` records cryptographic hashes of every dependency. The `toolchain` directive pins the exact compiler for reproducibility. The two-release support policy means your tools should track the two most recent Go minors.

## 14. Further learning

- **A Tour of Go** (go.dev/tour) — interactive browser-based introduction to the language from the Go team.
- **The Go Blog: Using Go Modules** (go.dev/blog/using-go-modules) — official guide to the module system.
- **Effective Go** (go.dev/doc/effective_go) — style guide written by the Go team; most rules are enforced by `gofmt` and `go vet`.
- **Go by Example** (gobyexample.com) — short, runnable examples of every language feature.
