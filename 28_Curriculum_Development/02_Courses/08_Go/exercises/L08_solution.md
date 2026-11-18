# L08 Practical Assignment — Reference Solution

## loadTargets implementation

```go
package config

import (
    "bytes"
    "encoding/json"
    "fmt"
    "os"
    "time"

    sigsyaml "sigs.k8s.io/yaml"
)

type Target struct {
    Name    string `yaml:"name"    json:"name"`
    URL     string `yaml:"url"     json:"url"`
    Timeout string `yaml:"timeout" json:"timeout"`
}

type targetsFile struct {
    Targets []Target `yaml:"targets" json:"targets"`
}

func loadTargets(path string) ([]Target, error) {
    data, err := os.ReadFile(path)
    if err != nil {
        return nil, fmt.Errorf("read %s: %w", path, err)
    }
    jsonData, err := sigsyaml.YAMLToJSON(data)
    if err != nil {
        return nil, fmt.Errorf("parse YAML: %w", err)
    }
    var tf targetsFile
    dec := json.NewDecoder(bytes.NewReader(jsonData))
    dec.DisallowUnknownFields()
    if err := dec.Decode(&tf); err != nil {
        return nil, fmt.Errorf("decode targets: %w", err)
    }
    for i, t := range tf.Targets {
        if t.URL == "" {
            return nil, fmt.Errorf("target[%d]: url is required", i)
        }
        if t.Timeout != "" {
            if _, err := time.ParseDuration(t.Timeout); err != nil {
                return nil, fmt.Errorf("target[%d].timeout %q: %w", i, t.Timeout, err)
            }
        }
    }
    return tf.Targets, nil
}
```

## Marking notes

| Criterion | Check |
|---|---|
| Valid YAML loads correctly | Returns targets without error |
| Unknown key returns error naming it | Error message contains "unknown" |
| Bad duration returns error naming field | Error mentions timeout field index |
| go test ./... passes | Green |
| go vet and gofmt clean | No output |
