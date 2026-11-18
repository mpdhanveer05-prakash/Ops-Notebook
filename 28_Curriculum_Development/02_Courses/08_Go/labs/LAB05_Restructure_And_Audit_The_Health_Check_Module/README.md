# LAB05: Restructure and Audit the Health-Check Module

**Course:** C08 — Go for Infrastructure Engineering  
**Lesson:** C08-L05  
**Time budget:** 60 minutes  
**Tier:** local  
**Prerequisites:** C08-LAB04 completed; Go installed

## Goal

Split the health-check engine into `internal/check` and `cmd/healthcheck`, add a third-party dependency, pin a vulnerable version and then find and fix it with govulncheck.

## Steps

### Step 1 — Install govulncheck

```bash
go install golang.org/x/vuln/cmd/govulncheck@latest
govulncheck --version
```

### Step 2 — Restructure into packages

Create the directory structure:
```
healthcheck/
├── cmd/healthcheck/main.go
├── internal/check/
│   ├── checker.go
│   ├── http.go
│   ├── tcp.go
│   └── errors.go
└── pkg/report/report.go
```

Move checker files from the module root into `internal/check/`. Update the `package` declaration from `main` to `check`. Update `main.go` to import from `internal/check`.

### Step 3 — Verify the build

```bash
go build ./...
go test ./...
```

Both should pass. Fix any import path errors.

### Step 4 — Add a third-party dependency

Add `gopkg.in/yaml.v3` (or the current maintained YAML library):

```bash
go get gopkg.in/yaml.v3
go mod tidy
```

Add a simple YAML config loader in `internal/check/config.go` that reads a YAML file of checker targets.

### Step 5 — Pin a vulnerable version (lab exercise)

```bash
go get golang.org/x/net@v0.0.0-20210226172049-b68603beea47
```

This is an older version of `x/net` with known vulnerabilities. Check with govulncheck:

```bash
govulncheck ./...
```

You should see vulnerability findings.

### Step 6 — Upgrade to fix

```bash
go get golang.org/x/net@latest
go mod tidy
govulncheck ./...
```

The last command should report: `No vulnerabilities found.`

### Step 7 — Document exported types

Add go doc comments to every exported type and function in `internal/check` and `pkg/report`:

```bash
go doc ./internal/check
go doc ./pkg/report
```

Both should list documented types.

## Acceptance criteria

- [ ] `go build ./...` and `go test ./...` pass after restructuring
- [ ] `go mod tidy` produces no changes after the restructuring
- [ ] `govulncheck ./...` reports no reachable vulnerabilities (after upgrading)
- [ ] `go doc ./internal/check` shows documented exported types
- [ ] `go vet ./...` and `gofmt -l ./...` clean

## Troubleshooting

| Symptom | Fix |
|---|---|
| `use of internal package not allowed` | You are importing internal/check from outside the module; check the import path matches the module path in go.mod |
| `go mod tidy` removes yaml.v3 | Ensure a .go file actually imports it; add an `import _ "gopkg.in/yaml.v3"` or a real use |
| govulncheck not found | Ensure `$GOPATH/bin` or `$HOME/go/bin` is on PATH |
| `no required module provides...` after moving files | Run `go mod tidy` to sync the dependency list |
