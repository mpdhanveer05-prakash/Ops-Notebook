# L01 Practical Assignment — Hints

## Task
Extend `hostinfo` with a `--json` flag that outputs the same six fields as a JSON object.

<details>
<summary>Hint 1: Structuring the data</summary>

Create a struct to hold the host information fields. Struct field tags control the JSON key names:

```go
type HostInfo struct {
    Hostname     string `json:"hostname"`
    OS           string `json:"os"`
    // ...
}
```

Collect the data into the struct first, then decide which output format to use.
</details>

<details>
<summary>Hint 2: Parsing the --json flag</summary>

Use the `flag` package:

```go
import "flag"

jsonMode := flag.Bool("json", false, "output JSON instead of plain text")
flag.Parse()

if *jsonMode {
    // JSON output
} else {
    // plain text output
}
```

Remember that `flag.Bool` returns a pointer, so you dereference it with `*jsonMode`.
</details>

<details>
<summary>Hint 3: Encoding JSON</summary>

Use `encoding/json`:

```go
import (
    "encoding/json"
    "os"
)

enc := json.NewEncoder(os.Stdout)
enc.SetIndent("", "  ")
if err := enc.Encode(info); err != nil {
    fmt.Fprintln(os.Stderr, "json encode:", err)
    os.Exit(1)
}
```
</details>

<details>
<summary>Hint 4: Reading free memory</summary>

```go
import "runtime"

var m runtime.MemStats
runtime.ReadMemStats(&m)
freeMB := m.Sys / 1024 / 1024  // approximate free memory in MB
```

Note: `MemStats.Sys` is the total bytes obtained from the OS, not exactly "free" memory. For the purpose of this assignment, using `MemStats.HeapSys` or `MemStats.Sys` is fine — document which field you chose.
</details>

<details>
<summary>Hint 5: Writing the test</summary>

Create `hostinfo_test.go` in the same package:

```go
package main

import "testing"

func TestHostInfo(t *testing.T) {
    info := collectInfo()  // extract info collection into a function
    if info.Hostname == "" {
        t.Error("hostname is empty")
    }
}
```

You will need to refactor `main()` to call a `collectInfo()` helper so it is testable.
</details>
