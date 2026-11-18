# L03 Practical Assignment — Hints

## Task
Add a `FileAgeChecker` to the health-check engine. It should return an error if a given file has not been modified within a maximum age. Write tests using `os.Chtimes` to control the file's modification time.

<details>
<summary>Hint 1: Struct and interface satisfaction</summary>

Define the struct and implement the `Check` method with a value receiver. The method must match the `Checker` interface signature exactly:

```go
type FileAgeChecker struct {
    Name   string
    Path   string
    MaxAge time.Duration
}

func (f FileAgeChecker) Check(ctx context.Context) (string, error) {
    info, err := os.Stat(f.Path)
    if err != nil {
        return f.Name, err
    }
    age := time.Since(info.ModTime())
    if age > f.MaxAge {
        return f.Name, fmt.Errorf("stale: file is %s old (max %s)", age.Round(time.Second), f.MaxAge)
    }
    return f.Name + " OK", nil
}
```
</details>

<details>
<summary>Hint 2: Creating a temporary file for tests</summary>

Use `os.CreateTemp` to make a file that is cleaned up after each test:

```go
func TestFileAgeCheckerFresh(t *testing.T) {
    f, err := os.CreateTemp(t.TempDir(), "testfile")
    if err != nil {
        t.Fatal(err)
    }
    f.Close()

    checker := FileAgeChecker{Name: "tmp", Path: f.Name(), MaxAge: time.Minute}
    _, err = checker.Check(context.Background())
    if err != nil {
        t.Errorf("want nil error for fresh file, got: %v", err)
    }
}
```
</details>

<details>
<summary>Hint 3: Setting modification time with os.Chtimes</summary>

To test the "too old" path, set the file's modification time in the past:

```go
func TestFileAgeCheckerStale(t *testing.T) {
    f, _ := os.CreateTemp(t.TempDir(), "testfile")
    f.Close()

    // Set mtime to 10 minutes ago
    old := time.Now().Add(-10 * time.Minute)
    if err := os.Chtimes(f.Name(), old, old); err != nil {
        t.Fatal(err)
    }

    checker := FileAgeChecker{Name: "tmp", Path: f.Name(), MaxAge: 5 * time.Minute}
    _, err := checker.Check(context.Background())
    if err == nil {
        t.Error("want error for stale file, got nil")
    }
}
```
</details>

<details>
<summary>Hint 4: Compile-time interface satisfaction check</summary>

Add this line near your type definition. It fails to compile if `FileAgeChecker` stops satisfying `Checker`, giving you an early warning:

```go
var _ Checker = FileAgeChecker{}
```
</details>

<details>
<summary>Hint 5: Registering the new checker in main without changing Runner</summary>

Just append it to the checkers slice in `main` or in your test setup. `Runner` sees only `[]Checker`:

```go
r := Runner{
    Timeout: 5 * time.Second,
    Checkers: []Checker{
        HTTPChecker{Name: "api", URL: "https://httpbin.org/status/200"},
        FileAgeChecker{Name: "config", Path: "/etc/hosts", MaxAge: 24 * time.Hour},
    },
}
```
</details>
