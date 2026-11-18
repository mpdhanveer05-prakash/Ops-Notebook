# L05 Knowledge Check — Answers

## Question 1
**Correct answer: B** — Code outside the module (or the subtree containing `internal/`) cannot import the package.

The Go toolchain enforces this at compile time. If a module at `example.com/foo` has `internal/check`, then only code within `example.com/foo` can import `example.com/foo/internal/check`. An external module attempting to import it gets a compile error: `use of internal package not allowed`.

## Question 2
**Correct answer: B** — v1.5 — the minimum that satisfies all requirements.

MVS chooses the minimum version that satisfies every stated requirement. Since A needs at least v1.3 and B needs at least v1.5, the minimum version satisfying both is v1.5. The latest version is never chosen automatically — that would cause the same upgrade-on-rebuild problems that made other package managers unreliable.

## Question 3
**Correct answer: B** — The import path in your source to `example.com/pkg/v2`.

Semantic import versioning requires that major versions ≥ 2 include the major version in the import path. The module's own `go.mod` declares `module example.com/pkg/v2`. All imports in source files must use the `/v2` path. `go get` does not rewrite source files automatically.

## Question 4
**Correct answer: B** — It only reports vulnerabilities in functions that your code actually calls.

`govulncheck` builds a call graph of your program and checks whether vulnerable functions are reachable. A vulnerability in a TLS renegotiation path you never call is not reported. Plain version-based scanners report all vulnerabilities in all imported modules, producing many irrelevant alerts.

## Question 5
**Correct answer: B** — Unused modules are removed and missing ones are added; go.sum is updated.

`go mod tidy` synchronizes `go.mod` and `go.sum` with the actual imports in the source code. It removes modules not imported by any reachable package and adds any that are imported but missing. It does not upgrade dependencies or sort them alphabetically (although they are written in a consistent order).

## Question 6
**Correct answer: B** — It contains one subdirectory per CLI binary, each with a package main.

The `cmd/` directory is a convention (not enforced by the toolchain). Each subdirectory is a separate `package main` that produces one binary. The binary is typically named after the subdirectory: `cmd/healthcheck/main.go` produces `healthcheck`.

## Question 7
**Correct answer: B** — Anyone who checks out the repo without that exact directory structure will get a build error.

A `replace` directive pointing to `../mylib` requires that relative path to exist on the filesystem of anyone who builds the module. If the directory is missing, the build fails with "directory not found." The fix is to either commit a workspace (`go.work`) or avoid committing the replace directive.

## Question 8
**Correct answer: B** — `go list -m -u all`

`go list -m -u all` lists all modules in the build graph with their current version and the latest available version. `go get -u all` would immediately upgrade everything, which is usually too aggressive. `go mod verify` checks that module contents match go.sum, not upgrade availability.
