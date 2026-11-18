# LAB08: The Config That Is Read But Ignored

**Course:** C08 — Go for Infrastructure Engineering  
**Lesson:** C08-L08  
**Time budget:** 90 minutes  
**Tier:** local  
**Prerequisites:** C08-L08 read; Go installed

## Goal

A checker loads targets from YAML, but four bugs cause config changes to be silently ignored. Find and fix all four bugs. Add strict decoding so that any future typo fails at startup with a clear message.

## Setup

Create the broken checker:

```bash
mkdir ~/buggy-checker && cd ~/buggy-checker
go mod init github.com/example/buggy
go get sigs.k8s.io/yaml
```

Create `config.go` with the following intentional bugs:

```go
package main

import (
    "fmt"
    "os"
    "time"
    "bufio"
    sigsyaml "sigs.k8s.io/yaml"
)

// BUG 1: timeout is unexported — YAML will ignore it
type Target struct {
    Name    string `yaml:"name"`
    URL     string `yaml:"url"`
    timeout string `yaml:"timeout"` // unexported!
}

// BUG 2: misspelled tag — will never match YAML key "retries"
type Config struct {
    Targets []Target `yaml:"targets"`
    Retries int      `yaml:"retires"` // typo: retires vs retries
}

func loadConfig(path string) (Config, error) {
    data, err := os.ReadFile(path)
    if err != nil {
        return Config{}, err
    }
    var cfg Config
    // No DisallowUnknownFields — unknown keys silently ignored
    return cfg, sigsyaml.Unmarshal(data, &cfg)
}

// BUG 3: duration given as bare integer in YAML
// YAML: timeout: 5  → decodes as float64, not time.Duration
func getTimeout(t Target) time.Duration {
    // This would panic or give wrong result if timeout were an int
    return 10 * time.Second // hardcoded fallback hides the bug
}

// BUG 4: scanner buffer too small for long lines
func countLines(path string) (int, error) {
    f, _ := os.Open(path)
    defer f.Close()
    scanner := bufio.NewScanner(f)
    // Default 64KB buffer — will truncate long lines
    // Missing: scanner.Err() check
    count := 0
    for scanner.Scan() {
        count++
    }
    return count, nil // BUG: not returning scanner.Err()
}
```

Create `targets.yaml`:
```yaml
targets:
  - name: orders-api
    url: http://localhost:3000/healthz
    timeout: 5s
  - name: inventory
    url: http://localhost:3001/healthz
    timeout: 2s
retries: 3
```

## Steps

### Step 1 — Reproduce the bugs

Add a main function that calls `loadConfig` and prints each target's timeout:

```go
func main() {
    cfg, _ := loadConfig("targets.yaml")
    for _, t := range cfg.Targets {
        fmt.Printf("%s timeout: %v\n", t.Name, t.timeout) // always empty
    }
    fmt.Printf("retries: %d\n", cfg.Retries) // always 0
}
```

Both values will be zero/empty despite being set in the YAML.

### Step 2 — Fix Bug 1: Unexported field

Change `timeout string` to `Timeout string`. Update the YAML tag accordingly.

### Step 3 — Fix Bug 2: Misspelled tag

Change `yaml:"retires"` to `yaml:"retries"`.

### Step 4 — Fix Bug 3: Duration as string

Add a `ParsedTimeout() (time.Duration, error)` method that calls `time.ParseDuration(t.Timeout)`.

### Step 5 — Add strict decoding

After loading, run through `json.NewDecoder(...).DisallowUnknownFields()` (using `sigsyaml.YAMLToJSON` first). Create `testdata/unknown_key.yaml` with an unknown field and confirm it fails.

### Step 6 — Fix Bug 4: Scanner error check

Update `countLines` to:
```go
scanner.Buffer(make([]byte, 1024*1024), 1024*1024)
// ...
return count, scanner.Err()
```

Test with a file containing a line longer than 64 KB.

## Acceptance criteria

- [ ] `cfg.Targets[0].Timeout` is `"5s"` after loading
- [ ] `cfg.Retries` is `3` after loading
- [ ] `loadConfig("unknown_key.yaml")` returns an error naming the field
- [ ] `countLines` returns an error for a file with lines > 1 MB
- [ ] `go test ./...` passes

## Troubleshooting

| Symptom | Fix |
|---|---|
| Field still zero after capitalising | Check the yaml tag matches the YAML key exactly |
| DisallowUnknownFields not working | Ensure you are using `json.NewDecoder` on JSON-converted data |
| Scanner never hits the long-line error | The test file lines must actually exceed the buffer size |
