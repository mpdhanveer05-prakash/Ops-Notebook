---
id: C08-L08
title: "JSON, YAML and files"
course: C08
module: C08-M3
type: hands-on
level: intermediate
duration: 150
lab_id: C08-LAB08
status: draft
last_reviewed: 2026-11-18
validated_on: null
---

## 1. Lesson introduction

The on-call engineer edits the checker's YAML config file — changes two timeouts, adds two new targets — and nothing changes. The checker is loading the file (no errors), but the changes have no effect. This is a real incident pattern caused by a combination of unexported struct fields, misspelled YAML tags, durations given as bare integers and a bufio.Scanner silently truncating long lines. This lesson covers correct JSON and YAML handling in Go, with an emphasis on the failure modes that cause "it reads but ignores" bugs.

## 2. Prerequisites

- C08-L07 (CLIs and configuration).
- Familiarity with JSON and YAML syntax from other courses.

## 3. Learning objectives

1. Decode and encode JSON into structs using field tags, and stream large inputs with `json.Decoder`.
2. Reject unknown or missing configuration fields instead of silently ignoring them.
3. Read YAML configuration with a maintained YAML library and explain the YAML-to-JSON approach used by Kubernetes tooling.
4. Walk directories and read large files efficiently with `filepath.WalkDir` and `bufio.Scanner`.

## 4. Conceptual explanation

### encoding/json and struct tags

JSON field tags control the mapping between JSON keys and Go struct fields:

```go
type Order struct {
    ID        int       `json:"id"`
    Item      string    `json:"item"`
    CreatedAt time.Time `json:"created_at"`
    Internal  string    `json:"-"`        // excluded from JSON
    Optional  string    `json:"opt,omitempty"` // omitted if zero value
}
```

**Critical rule:** Unexported fields (lowercase) are silently ignored by `encoding/json`. This is the most common source of "it reads but ignores" bugs:

```go
type Config struct {
    timeout time.Duration  // BUG: unexported — JSON/YAML ignores this
    Timeout time.Duration  // OK: exported
}
```

### json.Decoder vs json.Unmarshal

`json.Unmarshal(data, &v)` reads the entire input into memory first. For large files or streams, use `json.Decoder`:

```go
dec := json.NewDecoder(r)
dec.DisallowUnknownFields()  // reject keys not in the struct
for dec.More() {
    var order Order
    if err := dec.Decode(&order); err != nil {
        return err
    }
    process(order)
}
```

**DisallowUnknownFields** is essential for configuration files: it fails loudly if the config has a key your code does not understand, catching typos in field names.

### Key terms

| Term | Definition |
|---|---|
| **struct tag** | Backtick-quoted metadata on a struct field: `` `json:"name,omitempty"` `` |
| **omitempty** | Omits the field from JSON/YAML output if it is the zero value |
| **json.RawMessage** | Defers JSON decoding; useful for fields that have multiple possible types |
| **DisallowUnknownFields** | Decoder option that returns an error on unknown JSON keys |
| **sigs.k8s.io/yaml** | Kubernetes-maintained library that converts YAML to JSON first, then decodes |
| **bufio.Scanner** | Line-by-line reader with a configurable token size |
| **filepath.WalkDir** | Walks a directory tree; successor to filepath.Walk |
| **embed** | Go 1.16 directive to bundle files into the binary at compile time |

### YAML in Go

The original `gopkg.in/yaml.v3` library was widely used. As of 2025, it has been superseded by a maintained fork; check the open questions in the syllabus for the current recommended import path. For Kubernetes-centric code, `sigs.k8s.io/yaml` is the standard choice because it converts YAML to JSON and then uses `encoding/json` for decoding, making behaviour consistent with the Kubernetes API.

```go
import "sigs.k8s.io/yaml"

type TargetConfig struct {
    Targets []Target `yaml:"targets" json:"targets"`
    Timeout string   `yaml:"timeout" json:"timeout"`
}

data, err := os.ReadFile("targets.yaml")
var cfg TargetConfig
if err := yaml.Unmarshal(data, &cfg); err != nil {
    return err
}
```

**Duration as string:** YAML has no native Duration type. Use `string` in your struct and parse it:
```go
type Target struct {
    URL     string `yaml:"url"`
    Timeout string `yaml:"timeout"` // "5s", "500ms"
}
// Parse after decode:
d, err := time.ParseDuration(t.Timeout)
```

### bufio.Scanner and large files

`os.ReadFile` reads the whole file into memory — fine for configs (< 1 MB), not for logs (possibly GB). Use `bufio.Scanner` for line-by-line reading:

```go
f, _ := os.Open(path)
defer f.Close()
scanner := bufio.NewScanner(f)
// Default max token size is 64KB — increase for long lines:
scanner.Buffer(make([]byte, 1024*1024), 1024*1024)
for scanner.Scan() {
    line := scanner.Text()
    process(line)
}
if err := scanner.Err(); err != nil {
    return err
}
```

**The silent truncation bug:** If a log line is longer than the scanner's buffer, `scanner.Scan()` returns `false` and `scanner.Err()` returns `bufio.ErrTooLong`. Without checking `scanner.Err()`, you silently stop reading mid-file.

### filepath.WalkDir

```go
err := filepath.WalkDir(".", func(path string, d fs.DirEntry, err error) error {
    if err != nil {
        return err
    }
    if d.IsDir() {
        return nil
    }
    if strings.HasSuffix(path, ".log") {
        processLog(path)
    }
    return nil
})
```

## 5. Architecture and working principles

### The "read but ignore" failure modes

1. **Unexported field:** `timeout duration` → JSON/YAML sees no exported field.
2. **Misspelled tag:** `` `yaml:"tmieout"` `` → field is never matched.
3. **Bare number for duration:** YAML `timeout: 5` becomes a float64, not a `time.Duration`.
4. **Scanner line length:** Log file has lines > 64 KB; scanner stops reading silently.

The lab injects all four bugs. The fix for each follows from the rules above.

## 6. Real-world engineering examples

**Kubernetes API:** The API server uses `sigs.k8s.io/yaml` to decode manifest files. When you apply a manifest with an unknown field, Kubernetes rejects it (server-side validation) or warns (client-side strict mode). This is `DisallowUnknownFields` in practice.

**Terraform:** Provider configuration is JSON decoded from HCL (the intermediate format). Providers use `json.Unmarshal` with strict field validation.

**Brewbase context:** The checker's `targets.yaml` lists endpoints, timeouts and expected status codes. A misspelled tag `timout` causes the timeout to be zero (the Go zero value for `time.Duration`), so every check uses the default timeout — silent misconfiguration.

## 7. Technical demonstration

### Strict JSON decoding

```go
func decodeConfig(r io.Reader, v interface{}) error {
    dec := json.NewDecoder(r)
    dec.DisallowUnknownFields()
    if err := dec.Decode(v); err != nil {
        return fmt.Errorf("decode config: %w", err)
    }
    return nil
}
```

Calling this with `{"timout": 5}` against a struct with `Timeout` returns: `json: unknown field "timout"`.

### Duration unmarshalling in YAML

```go
type Target struct {
    URL     string `yaml:"url"`
    Timeout string `yaml:"timeout"`
}

func (t *Target) parsed() (time.Duration, error) {
    if t.Timeout == "" {
        return 10 * time.Second, nil
    }
    return time.ParseDuration(t.Timeout)
}
```

## 8. Hands-on lab

**Lab: C08-LAB08 — The config that is read but ignored**

See `labs/LAB08_The_Config_That_Is_Read_But_Ignored/README.md`.

**Goal:** Given a checker with four bugs (unexported field, misspelled tag, bare integer duration, scanner line length), find and fix all four. Add strict decoding and validate at startup.

**Success criteria:**
- Every edit in a provided change list takes effect.
- An invalid config key fails at startup with a message naming the field.

## 9. Common mistakes and troubleshooting

**Unexported fields silently ignored**
Check: is the field name capitalised? If `timeout` has no JSON/YAML output, capitalise it.

**Wrong YAML tag name**
Compare the struct tag character by character with the YAML key. Use `go vet` and `staticcheck` — some versions flag misspelled tags.

**Duration in YAML as bare integer**
YAML `timeout: 5` decodes as `float64(5)`, not `time.Duration(5)`. Use `yaml:"timeout"` on a `string` field and parse with `time.ParseDuration`.

**bufio.Scanner stops early**
Always check `scanner.Err()` after the scan loop. Increase the buffer with `scanner.Buffer(buf, maxSize)` for files with long lines.

**json.Number vs float64 for large integers**
`json.Unmarshal` decodes JSON numbers into `float64` by default, which loses precision for integers > 2^53. Use `json.Number` or decode into a typed struct field.

## 10. Best practices

1. **Export all struct fields that map to JSON/YAML keys.** Go will not warn you if an unexported field is silently ignored.
2. **Use DisallowUnknownFields for config files.** Users misspell keys; fail fast with a clear message.
3. **Use string for YAML durations; parse with time.ParseDuration.** YAML has no Duration type.
4. **Always check scanner.Err() after the scan loop.** A truncated read is worse than an error because it looks like success.
5. **Use filepath.WalkDir, not filepath.Walk.** WalkDir is more efficient; it does not stat every file unnecessarily.
6. **Use embed for bundled defaults.** `//go:embed defaults.yaml` bundles the file at compile time so the binary is self-contained.

## 11. Knowledge check

> Answers are in `exercises/L08_answers.md`.

1. A struct field is `timeout time.Duration` (lowercase t). What happens when encoding/json decodes a JSON object with `"timeout": 5`?
   - A) The field is set to 5 nanoseconds
   - B) The field is ignored; it stays at the zero value
   - C) A compile error: unexported fields cannot have tags
   - D) A runtime panic when the field is later used

2. `json.Decoder.DisallowUnknownFields()` causes the decoder to:
   - A) Ignore unknown fields silently
   - B) Return an error if the input JSON contains a key not in the target struct
   - C) Set unknown fields to their zero values
   - D) Log a warning for each unknown field

3. In YAML, `timeout: 5` without quotes. What Go type does `sigs.k8s.io/yaml` decode this into if the struct field is `Timeout interface{}`?
   - A) int
   - B) string
   - C) float64
   - D) time.Duration

4. `bufio.Scanner` reads a file line by line. What happens if a line is longer than the scanner's buffer?
   - A) The line is split at the buffer boundary and two tokens are returned
   - B) The scanner returns false from Scan() and scanner.Err() returns bufio.ErrTooLong
   - C) The scanner automatically reallocates a larger buffer
   - D) A panic: index out of range

5. Which json struct tag option omits a field from the JSON output when it is the zero value?
   - A) `json:"field,omitempty"`
   - B) `json:"field,omitzero"`
   - C) `json:"field,optional"`
   - D) `json:",omit"`

6. What does `json:"-"` as a struct tag do?
   - A) Uses "-" as the JSON key name
   - B) Excludes the field from both JSON marshaling and unmarshaling
   - C) Sets the field to null in JSON output
   - D) Makes the field read-only during unmarshaling

7. `filepath.WalkDir` calls your function with a `fs.DirEntry`. To skip a directory and its contents, return:
   - A) nil
   - B) io.EOF
   - C) fs.SkipDir
   - D) fs.SkipAll

8. You want to decode only the first JSON object from an HTTP response body, which may contain trailing data. Which is best?
   - A) `json.Unmarshal(ioutil.ReadAll(body), &v)`
   - B) `json.NewDecoder(body).Decode(&v)`
   - C) `json.NewDecoder(body).DisallowUnknownFields()`
   - D) `json.Unmarshal(body.Bytes(), &v)`

## 12. Practical assignment

**Task:** Write a `loadTargets(path string) ([]Target, error)` function that reads a YAML file of checker targets. It must reject unknown YAML keys, parse Duration fields from strings, and return a descriptive error naming the first invalid field. Write tests with valid, invalid and edge-case inputs.

**Acceptance criteria:**
- `loadTargets("valid.yaml")` returns correctly parsed targets.
- `loadTargets("unknown_key.yaml")` returns an error naming the unknown key.
- `loadTargets("bad_duration.yaml")` returns an error naming the field.
- `go test ./...` passes.

## 13. Lesson summary

Go's `encoding/json` requires exported struct fields — unexported fields are silently ignored. Field tags map JSON/YAML keys to struct fields; misspelled tags silently fail. `json.Decoder.DisallowUnknownFields` rejects unknown keys — always use it for config files. YAML has no Duration type; use a string field and parse with `time.ParseDuration`. `bufio.Scanner` has a default buffer of 64 KB; check `scanner.Err()` after the loop or risk silent truncation. `filepath.WalkDir` efficiently traverses directory trees. `embed` bundles files into the binary so defaults ship with the tool. These rules prevent the "it reads but ignores" class of misconfiguration bugs.

## 14. Further learning

- **encoding/json package docs** (pkg.go.dev/encoding/json).
- **sigs.k8s.io/yaml** (pkg.go.dev/sigs.k8s.io/yaml).
- **Go by Example: JSON** (gobyexample.com/json).
- **Go by Example: Reading Files** (gobyexample.com/reading-files).
