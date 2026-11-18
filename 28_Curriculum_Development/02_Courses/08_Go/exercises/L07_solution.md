# L07 Practical Assignment — Reference Solution

## Pure resolver function

```go
// resolveHost returns the host to use, applying precedence: flag > env > cfg > default.
func resolveHost(flagVal, envVal string, cfg Config, def string) string {
    if flagVal != "" {
        return flagVal
    }
    if envVal != "" {
        return envVal
    }
    if cfg.Host != "" {
        return cfg.Host
    }
    return def
}
```

## Tests

```go
func TestResolveHostFlagWins(t *testing.T) {
    got := resolveHost("flag", "env", Config{Host: "file"}, "default")
    if got != "flag" {
        t.Errorf("want flag, got %s", got)
    }
}

func TestResolveHostEnvWhenNoFlag(t *testing.T) {
    got := resolveHost("", "env", Config{Host: "file"}, "default")
    if got != "env" {
        t.Errorf("want env, got %s", got)
    }
}

func TestResolveHostFileWhenNoFlagOrEnv(t *testing.T) {
    got := resolveHost("", "", Config{Host: "file"}, "default")
    if got != "file" {
        t.Errorf("want file, got %s", got)
    }
}

func TestResolveHostDefault(t *testing.T) {
    got := resolveHost("", "", Config{}, "default")
    if got != "default" {
        t.Errorf("want default, got %s", got)
    }
}
```

## Marking notes

| Criterion | Check |
|---|---|
| Precedence: flag > env > file > default | TestResolveHost* all pass |
| `t.Setenv` used for env tests | No leftover env after tests |
| Config file missing is handled gracefully | Missing file falls through to env/default |
| go test ./... passes | Green |
| go vet and gofmt clean | No output |
