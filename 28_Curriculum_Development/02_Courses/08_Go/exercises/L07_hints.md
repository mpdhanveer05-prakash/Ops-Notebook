# L07 Practical Assignment — Hints

## Task
Add YAML config file support and configuration precedence to `brewctl-go health`.

<details>
<summary>Hint 1: Config struct and YAML loading</summary>

```go
type Config struct {
    Host    string        `yaml:"host"`
    Timeout time.Duration `yaml:"timeout"`
}

func loadConfig(path string) (Config, error) {
    data, err := os.ReadFile(path)
    if err != nil {
        return Config{}, err
    }
    var cfg Config
    return cfg, yaml.Unmarshal(data, &cfg)
}
```
</details>

<details>
<summary>Hint 2: Applying precedence</summary>

```go
// 1. Start with defaults
host := "localhost"

// 2. Override with config file (if present)
cfg, err := loadConfig(configPath)
if err == nil && cfg.Host != "" {
    host = cfg.Host
}

// 3. Override with env var (if set)
if env := os.Getenv("BREWCTL_HOST"); env != "" {
    host = env
}

// 4. Override with flag (if explicitly provided)
// Detect if the flag was set vs defaulted:
flag.Visit(func(f *flag.Flag) {
    if f.Name == "host" {
        host = *hostFlag
    }
})
```
</details>

<details>
<summary>Hint 3: Detecting whether a cobra flag was explicitly set</summary>

```go
cmd.Flags().Changed("host")  // returns true only if --host was passed
```

Use this instead of comparing the flag value to the default.
</details>

<details>
<summary>Hint 4: Testing precedence</summary>

```go
func TestHostPrecedence(t *testing.T) {
    // env var lower than flag
    t.Setenv("BREWCTL_HOST", "from-env")
    host := resolveHost("from-flag", "from-env", Config{Host: "from-file"}, "default")
    if host != "from-flag" {
        t.Errorf("want from-flag, got %s", host)
    }
}
```

Extract the precedence logic into a pure `resolveHost` function that takes all four sources — this makes it testable without flags or env vars.
</details>

<details>
<summary>Hint 5: t.Setenv for environment variables in tests</summary>

Use `t.Setenv("KEY", "value")` instead of `os.Setenv`. It restores the original value after the test automatically.
</details>
