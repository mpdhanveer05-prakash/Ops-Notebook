# L08 Practical Assignment — Hints

## Task
Write `loadTargets` that reads YAML, rejects unknown keys, parses Duration strings, and names invalid fields.

<details>
<summary>Hint 1: Struct with string Duration field</summary>

```go
type Target struct {
    URL     string `yaml:"url"     json:"url"`
    Timeout string `yaml:"timeout" json:"timeout"`
    Name    string `yaml:"name"    json:"name"`
}

type TargetsFile struct {
    Targets []Target `yaml:"targets" json:"targets"`
}
```

Parse `Timeout` after loading:
```go
func (t Target) ParsedTimeout() (time.Duration, error) {
    if t.Timeout == "" {
        return 10 * time.Second, nil
    }
    return time.ParseDuration(t.Timeout)
}
```
</details>

<details>
<summary>Hint 2: Rejecting unknown keys with sigs.k8s.io/yaml</summary>

`sigs.k8s.io/yaml` converts YAML to JSON internally. To reject unknown keys, decode via JSON with `DisallowUnknownFields`:

```go
import (
    "encoding/json"
    sigsyaml "sigs.k8s.io/yaml"
)

func loadTargets(path string) ([]Target, error) {
    data, err := os.ReadFile(path)
    if err != nil {
        return nil, err
    }
    // Convert YAML to JSON
    jsonData, err := sigsyaml.YAMLToJSON(data)
    if err != nil {
        return nil, fmt.Errorf("parse YAML: %w", err)
    }
    // Decode JSON strictly
    var tf TargetsFile
    dec := json.NewDecoder(bytes.NewReader(jsonData))
    dec.DisallowUnknownFields()
    if err := dec.Decode(&tf); err != nil {
        return nil, fmt.Errorf("decode targets: %w", err)
    }
    return tf.Targets, nil
}
```
</details>

<details>
<summary>Hint 3: Validating Duration after decode</summary>

```go
for i, t := range targets {
    if _, err := t.ParsedTimeout(); err != nil {
        return nil, fmt.Errorf("target[%d].timeout %q: %w", i, t.Timeout, err)
    }
}
```
</details>

<details>
<summary>Hint 4: Test with an unknown key YAML</summary>

Create a test file `testdata/unknown_key.yaml`:
```yaml
targets:
  - url: "http://localhost"
    unknownfield: "oops"
```

```go
func TestUnknownKey(t *testing.T) {
    _, err := loadTargets("testdata/unknown_key.yaml")
    if err == nil {
        t.Error("expected error for unknown key")
    }
    if !strings.Contains(err.Error(), "unknown") {
        t.Errorf("error should mention unknown: %v", err)
    }
}
```
</details>

<details>
<summary>Hint 5: Test with bad duration</summary>

Create `testdata/bad_duration.yaml`:
```yaml
targets:
  - url: "http://localhost"
    timeout: "5x"
```

```go
func TestBadDuration(t *testing.T) {
    _, err := loadTargets("testdata/bad_duration.yaml")
    if err == nil {
        t.Error("expected error for bad duration")
    }
}
```
</details>
