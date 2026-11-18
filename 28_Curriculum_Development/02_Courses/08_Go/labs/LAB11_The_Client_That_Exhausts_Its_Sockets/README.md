# LAB11 — The client that exhausts its sockets

**Course:** C08 — Go for Infrastructure Engineering  
**Lesson:** C08-L11 HTTP clients that behave in production  
**Tier:** local | **Automation:** manual | **Duration:** ~60 min

## Scenario

The on-call engineer reports that the Brewbase order-sync tool slows down after a few thousand API calls and eventually crashes with:

```
dial tcp: lookup api.brewbase.local: too many open files
```

Sometimes it also hangs forever and must be killed manually. You have been given the broken source and need to find and fix every fault.

## Setup

```bash
# Start the Brewbase orders mock (provided in cmd/mockserver)
go run ./cmd/mockserver &

# Run the broken client (expect it to eventually fail)
go run ./cmd/broken-client --count 500
```

## Diagnosis tools

```bash
# Watch open socket count while the client runs
watch -n1 'ss -s | grep estab'

# List open file descriptors for the Go process
lsof -p $(pgrep broken-client) | wc -l

# Enable httptrace logging by setting HTTPTRACE=1
HTTPTRACE=1 go run ./cmd/broken-client --count 10
```

## Faults to find

The broken client has exactly **three** faults. For each one:
1. Record the evidence (ss/lsof output or httptrace line showing the problem)
2. State what the fault is in one sentence
3. Apply the fix

## Success criteria

- [ ] `go run ./cmd/fixed-client --count 10000` completes without error
- [ ] `ss -s` shows established count returns to the pre-run baseline within 5 seconds of completion
- [ ] `go run ./cmd/fixed-client --slow-endpoint` fails within the configured timeout (not hang forever)
- [ ] `go test -race ./...` passes on the fixed code
- [ ] Written diagnosis (`diagnosis.md`) names each fault with evidence

## Hints

See `exercises/L11_hints.md` in the lessons directory for step-by-step guidance.
