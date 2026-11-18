# LAB07: brewctl-go with Subcommands

**Course:** C08 — Go for Infrastructure Engineering  
**Lesson:** C08-L07  
**Time budget:** 90 minutes  
**Tier:** local  
**Prerequisites:** C08-L07 read; Go installed; Brewbase mocks from C05 available

## Goal

Build `brewctl-go` with `health`, `orders list` and `logs report` subcommands. Implement once with the standard `flag` package, then with `cobra`. JSON output must be pipeable to `jq`.

## Steps

### Step 1 — Set up the module

```bash
mkdir ~/brewctl-go && cd ~/brewctl-go
go mod init github.com/example/brewctl-go
go get github.com/spf13/cobra@latest
```

### Step 2 — Implement with flag (flag version)

Create `cmd/brewctl/main_flag.go` (rename it; this is a learning exercise):
- `health` subcommand: calls `GET /healthz` on a mock server, prints table or JSON
- `orders list` subcommand: calls `GET /api/orders`, prints results
- Output to stdout, errors to stderr

### Step 3 — Implement with cobra

Create the cobra version in `cmd/brewctl/main.go`:
- Root command: persistent `--output` flag (table|json), `--config` flag
- `health` command: `--timeout` flag
- `orders` command group: `list` subcommand with `--limit` flag

### Step 4 — Start a Brewbase mock

Use the Node.js mocks from C05, or create a minimal Go mock server:

```go
// In a test file or a separate cmd/mock directory:
srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
    switch r.URL.Path {
    case "/healthz":
        w.Write([]byte(`{"status":"ok"}`))
    case "/api/orders":
        w.Write([]byte(`[{"id":1,"item":"Latte"}]`))
    }
}))
defer srv.Close()
```

Or set `BREWCTL_HOST=localhost:3000` if you have the C05 mock running.

### Step 5 — Test JSON output

```bash
./brewctl-go health --output json | jq '.status'
./brewctl-go orders list --output json | jq '.[0].item'
```

Both commands should return valid JSON.

### Step 6 — Test Ctrl-C handling

Start a slow endpoint mock, then:
```bash
./brewctl-go health --timeout 60s &
# press Ctrl-C
echo "Exit: $?"
```

Expected: tool prints "interrupted" and exits with code 130.

### Step 7 — Run the contract test

The contract test checks exit codes:
```bash
./brewctl-go health                              # exits 0 (mock is healthy)
./brewctl-go health --host nonexistent.invalid  # exits 1
./brewctl-go orders list --output invalid       # exits 1 with error message
```

## Acceptance criteria

- [ ] `brewctl-go --help` shows all subcommands
- [ ] `brewctl-go health --output json | jq '.status'` exits 0
- [ ] `brewctl-go orders list --output json | jq '.[0]'` exits 0
- [ ] Ctrl-C exits with code 130
- [ ] `go test ./...` passes
- [ ] `go vet ./...` clean

## Troubleshooting

| Symptom | Fix |
|---|---|
| cobra `unknown flag: --output` | Add the flag with `cmd.Flags().String(...)` or as persistent flag |
| JSON piped to jq fails | Check that JSON goes to stdout, not stderr |
| Ctrl-C doesn't work | Ensure the HTTP request uses `http.NewRequestWithContext(ctx, ...)` |
| `flag provided but not defined` | FlagSet not parsing the right slice of os.Args |
