---
id: C08-L05
title: "Packages, project layout and dependencies"
course: C08
module: C08-M2
type: hands-on
level: intermediate
duration: 120
lab_id: C08-LAB05
status: draft
last_reviewed: 2026-11-18
validated_on: null
---

## 1. Lesson introduction

A Go module that starts as one file in one directory quickly becomes hard to test and impossible to reuse. The health-check engine from the previous lessons needs `HTTPChecker` importable from other tools, an `internal/` package to prevent external consumers from depending on unstable types, and a versioned CLI binary under `cmd/`. Meanwhile, the team's security scanner flags two of the three dependencies — one with a known vulnerability that affects the code path your tool actually calls. This lesson covers how Go organises multi-package modules, how dependency management works (without magic), and how to audit and fix a vulnerable dependency before it reaches production.

## 2. Prerequisites

- C08-L04 (errors, logging, the health-check engine).
- Familiarity with package managers (npm, pip, apt) — Go's approach differs deliberately.

## 3. Learning objectives

1. Organise a module into packages with clear exported APIs, using `cmd/` and `internal/` conventions.
2. Add, upgrade, downgrade and remove dependencies with `go get` and `go mod tidy`, and explain minimal version selection.
3. Check dependencies for known vulnerabilities with `govulncheck` and interpret its call-graph-aware results.
4. Use `replace` directives and workspaces for local development without committing them by mistake.

## 4. Conceptual explanation

### Packages and exported identifiers

A package is a directory of `.go` files that share the same `package` declaration. Identifiers (types, functions, variables, constants) are exported if their name starts with an upper-case letter; everything else is package-private.

```
healthcheck/
├── go.mod                     # module root
├── cmd/
│   └── healthcheck/
│       └── main.go            # package main — the CLI binary
├── internal/
│   └── check/
│       ├── checker.go         # package check — unexported to outside the module
│       ├── http.go
│       └── errors.go
└── pkg/
    └── report/
        └── report.go          # package report — importable by other modules
```

**cmd/**: One subdirectory per binary. Each is `package main`. The name of the directory becomes the binary name by convention.

**internal/**: Go enforces that code outside the module (or outside the directory containing `internal/`) cannot import packages under `internal/`. Use it for types that are part of your module's implementation but not part of its public API.

**pkg/**: Optional. Some projects put importable library code here. Many teams skip it and put packages directly at the module root.

### Package naming rules

- Use short, lowercase, one-word names: `check`, `report`, `config`.
- Do not stutter: if the package is `report`, do not name its type `ReportReport` — just `Report`.
- Avoid generic names like `util`, `common`, `helpers` — they become dumping grounds.

### Key terms

| Term | Definition |
|---|---|
| **minimal version selection (MVS)** | Go's algorithm: use the minimum version of each dependency that satisfies all requirements |
| **semantic import versioning** | Major versions ≥ 2 get a `/v2` suffix in the import path |
| **go get** | Adds, upgrades or removes a dependency and updates go.mod |
| **go mod tidy** | Removes unused modules and adds missing ones; makes go.mod and go.sum consistent |
| **GOPROXY** | URL(s) to fetch modules from; default is proxy.golang.org then direct |
| **GOSUMDB** | Checksum database; default is sum.golang.org |
| **GOPRIVATE** | Comma-separated patterns for modules that bypass the proxy and sumdb |
| **govulncheck** | Finds vulnerabilities in dependencies that are reachable via your code's call graph |
| **replace directive** | go.mod entry that swaps a module for a local path or different module |
| **go work** | Workspace mode: work on multiple modules simultaneously without replace directives |

### Minimal version selection

Most package managers (npm, pip) default to the newest compatible version. Go deliberately chooses the **minimum** version that satisfies all constraints. If module A requires `x@1.2` and module B requires `x@1.3`, Go uses `1.3` (the minimum that satisfies both), not `x@1.5` even if that is the latest.

**Why this matters:** It means builds are reproducible without a lockfile beyond `go.sum`. Two `go get` runs on different days produce the same result. Upgrading dependencies is an explicit, intentional action — not an automatic drift.

### go get and go mod tidy

```bash
# Add or upgrade to the latest version
go get golang.org/x/sys@latest

# Upgrade to a specific version
go get golang.org/x/sys@v0.21.0

# Downgrade
go get golang.org/x/sys@v0.18.0

# Remove an unused dependency
go mod tidy
```

After every change, run `go mod tidy` to sync `go.mod` and `go.sum`. Commit both files.

### Semantic import versioning

A module with a breaking change publishes `v2.0.0`. To avoid silently swapping the API, Go requires the import path to change:

```go
import "example.com/lib/v2"  // v2 module
```

Both `v1` and `v2` can coexist in the same build. The `/v2` suffix is part of the import path, not just a tag.

### govulncheck

`go install golang.org/x/vuln/cmd/govulncheck@latest`

```bash
govulncheck ./...
```

Unlike a plain `go list` dependency scan, `govulncheck` builds the call graph and reports only vulnerabilities in functions that your code actually calls. This dramatically reduces false positives — a vulnerable function in a library you import but never call is not flagged.

### replace directives and workspaces

**replace** (go.mod): useful for local development against an in-progress library:

```
replace github.com/acme/lib => ../lib
```

**Warning:** Never commit a `replace` pointing to a local path in a module that others will import. Use it only in the top-level module's `go.mod` and add it to `.gitignore` or a pre-commit check.

**go work** (workspace mode): a `go.work` file at the root of a folder containing multiple modules lets you work on them together without replace directives:

```bash
go work init
go work use ./healthcheck ./lib
```

`go.work` and `go.work.sum` should also not be committed (add to `.gitignore`) unless the whole workspace is intentional.

## 5. Architecture and working principles

### Module layout after restructuring

```
healthcheck/
├── go.mod
├── go.sum
├── cmd/healthcheck/main.go       # imports internal/check, pkg/report
├── internal/check/               # Checker interface + implementations
│   ├── checker.go
│   ├── http.go
│   ├── tcp.go
│   ├── fileage.go
│   └── errors.go
└── pkg/report/                   # Formatter for results (exportable)
    └── report.go
```

The dependency arrow goes: `main` → `internal/check`, `main` → `pkg/report`. Nothing imports `main`. The `internal/check` package is hidden from external callers.

## 6. Real-world engineering examples

**Kubernetes:** The `k8s.io/client-go` module is at `/v0` (a special case — no `/v0` suffix). The API machinery is `k8s.io/apimachinery`. Each module has its own `go.mod`. Terraform provider authors must pin specific `client-go` versions compatible with the Kubernetes minor they target.

**govulncheck in CI:** A CI step runs `govulncheck ./...`. If a dependency has a CVE reachable from the codebase, the build fails. This is better than image-layer scanners which flag vulnerabilities in code you do not call.

**Brewbase context:** The orders-api uses `github.com/lib/pq` for PostgreSQL. When a vulnerability is found in `pq`, `govulncheck` checks whether the vulnerable function is reachable from the orders-api code — if only the vulnerable TLS renegotiation path is affected and the api connects over a Unix socket, the tool reports "not reachable" and the team can prioritise accordingly.

## 7. Technical demonstration

### Restructuring the health-check module

```bash
# From the existing module root:
mkdir -p cmd/healthcheck internal/check

# Move checker files
mv checker.go errors.go http.go tcp.go fileage.go internal/check/

# Update package declarations in each file:
# package main → package check

# Create cmd/healthcheck/main.go
cat > cmd/healthcheck/main.go << 'EOF'
package main

import (
    "github.com/example/healthcheck/internal/check"
)
// ... imports and main function
EOF
```

After moving, update import paths. The go tool will error on unknown imports.

### Running govulncheck

```bash
# Install
go install golang.org/x/vuln/cmd/govulncheck@latest

# Run against the module
govulncheck ./...
```

Expected output when clean:
```
No vulnerabilities found.
```

Output when a vulnerability is found:
```
Vulnerability #1: GO-2024-XXXX
    ...
  More info: https://pkg.go.dev/vuln/GO-2024-XXXX
  Module: github.com/some/module@v1.2.3
  Found in: github.com/some/module.VulnerableFunc
  Fixed in: github.com/some/module@v1.2.4
  Call stacks in your code:
    cmd/healthcheck/main.go:42: main calls some/module.VulnerableFunc
```

Upgrade and re-run:
```bash
go get github.com/some/module@v1.2.4
go mod tidy
govulncheck ./...
```

### go doc for exported APIs

```bash
go doc ./internal/check Checker
go doc ./pkg/report
```

This verifies that the public surface area is documented.

## 8. Hands-on lab

**Lab: C08-LAB05 — Restructure and audit the health-check module**

See `labs/LAB05_Restructure_And_Audit_The_Health_Check_Module/README.md`.

**Goal:** Split the engine into `internal/check` and `cmd/healthcheck`, add a third-party dependency, pin a vulnerable older version (provided), find it with `govulncheck` and upgrade it.

**Success criteria:**
- `go mod tidy` is a no-op after restructuring.
- `govulncheck ./...` reports no reachable vulnerabilities.
- `go doc ./internal/check` documents the exported types.

## 9. Common mistakes and troubleshooting

**`use of internal package not allowed`**
You are trying to import a path under `internal/` from outside the module that owns it. This is intentional; move the type to a non-internal package or access it from within the module.

**`go mod tidy` removes a dependency you need**
The dependency is imported in a file that is excluded by a build tag. Remove the tag or add `import _ "pkg"` in a file that is always compiled.

**Committing a local `replace` directive**
Add a pre-commit hook: `grep -r 'replace.*\.\./' go.mod && exit 1`. Or use `go work` instead.

**govulncheck says "no vulnerabilities" but your scanner says yes**
The scanner may flag vulnerabilities in code not in your call graph. `govulncheck` is call-graph-aware. Trust `govulncheck` for reachability; use the scanner for inventory.

**`go get` upgrades more than expected**
Run `go list -m -u all` to see available upgrades. Use `go get module@version` explicitly to upgrade only what you intend.

## 10. Best practices

1. **Commit both `go.mod` and `go.sum`.** Both are needed for reproducible builds.
2. **Run `go mod tidy` before every commit.** Make it part of your pre-commit hook.
3. **Use `internal/` aggressively.** Hide unstable implementation details. Only expose what you intend to maintain as a public API.
4. **Run `govulncheck` in CI.** Fail the build on reachable vulnerabilities.
5. **Never commit local `replace` directives.** Use `go work` for local multi-module development.
6. **Document exported types and functions.** A comment starting with the identifier name is a go doc comment: `// Checker is the interface implemented by all health checks.`

## 11. Knowledge check

> Answers are in `exercises/L05_answers.md`.

1. What is the effect of placing a package under `internal/` in a Go module?
   - A) The package is excluded from the binary to reduce size
   - B) Code outside the module (or the subtree containing `internal/`) cannot import the package
   - C) The package is compiled only in development mode
   - D) The package is hidden from `go doc`

2. Module A requires `pkg@v1.3`, module B requires `pkg@v1.5`. Which version does Go's MVS choose?
   - A) v1.3 — the minimum
   - B) v1.5 — the minimum that satisfies all requirements
   - C) The latest released version of pkg
   - D) A randomly selected version between v1.3 and v1.5

3. You run `go get example.com/pkg@v2.0.0`. The import path in your code is `example.com/pkg`. What else must you change?
   - A) Nothing — go get updates the import paths automatically
   - B) The import path in your source to `example.com/pkg/v2`
   - C) The go.mod module path
   - D) Nothing if you rebuild with `go build -v`

4. What advantage does govulncheck have over a simple dependency version scan?
   - A) It is faster because it does not download module sources
   - B) It only reports vulnerabilities in functions that your code actually calls
   - C) It scans container image layers
   - D) It automatically upgrades vulnerable dependencies

5. After running `go mod tidy`, which statement is true?
   - A) go.mod is sorted alphabetically by module name
   - B) Unused modules are removed and missing ones are added; go.sum is updated
   - C) All dependencies are upgraded to their latest versions
   - D) The vendor/ directory is updated

6. What is the purpose of the `cmd/` directory in a Go module?
   - A) It stores compiled binaries for distribution
   - B) It contains one subdirectory per CLI binary, each with a package main
   - C) It is required by the Go toolchain and cannot be renamed
   - D) It stores configuration files for the commands

7. A `replace` directive in go.mod points to `../mylib` on a developer's laptop. What is the risk of committing this?
   - A) No risk — Go skips replace directives that don't resolve
   - B) Anyone who checks out the repo without that exact directory structure will get a build error
   - C) The checksum database will reject the module
   - D) The replace directive is automatically removed by go mod tidy

8. Which command shows all current dependencies and their available updates?
   - A) `go get -u all`
   - B) `go list -m -u all`
   - C) `go mod verify`
   - D) `govulncheck -all`

## 12. Practical assignment

**Task:** Create a `pkg/report` package in the healthcheck module that exports a `Formatter` type with a `Table(results []Result) string` method and a `JSON(results []Result) ([]byte, error)` method. Write tests for both methods. Document every exported type and function with a go doc comment.

**Acceptance criteria:**
- `go doc ./pkg/report` lists both methods with their doc comments.
- `go test ./pkg/report/...` passes.
- Code inside `internal/check` does not import `pkg/report` (dependency flows the right way).
- `go vet ./...` and `gofmt -l ./...` are clean.

## 13. Lesson summary

Go organises code into packages (directories of `.go` files). The `cmd/` convention holds one binary per subdirectory; `internal/` enforces that outside modules cannot import the package. The module system uses minimal version selection: it picks the minimum version satisfying all requirements, making builds reproducible without upgrade surprises. `go get` and `go mod tidy` manage dependencies; always commit both `go.mod` and `go.sum`. The checksum database (sum.golang.org) ensures that the bits you download are the bits the module author published. `govulncheck` goes beyond inventory scanning to find vulnerabilities actually reachable via your call graph — far fewer false positives, far more actionable results. Never commit local `replace` directives; use `go work` for multi-module local development instead.

## 14. Further learning

- **Go Blog: Using Go Modules** (go.dev/blog/using-go-modules) — official multi-part guide.
- **Go Blog: Module Mirror and Checksum Database Launched** (go.dev/blog/module-mirror-launch) — explains GOPROXY and GOSUMDB.
- **govulncheck documentation** (pkg.go.dev/golang.org/x/vuln/cmd/govulncheck).
- **Go by Example: Packages** (gobyexample.com/packages) — short runnable examples.
