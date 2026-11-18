# L02 Practical Assignment — Hints

## Task
Extend the disk checker to also check load average from `/proc/loadavg`.

<details>
<summary>Hint 1: Reading /proc/loadavg</summary>

```go
import (
    "os"
    "strconv"
    "strings"
)

func readLoadAvg() (float64, error) {
    data, err := os.ReadFile("/proc/loadavg")
    if err != nil {
        return 0, err
    }
    fields := strings.Fields(string(data))
    if len(fields) < 1 {
        return 0, fmt.Errorf("unexpected /proc/loadavg format")
    }
    return strconv.ParseFloat(fields[0], 64)
}
```
</details>

<details>
<summary>Hint 2: Combining two exit codes</summary>

You want the worst (highest) exit code across two checks:

```go
func worstCode(a, b int) int {
    if b > a {
        return b
    }
    return a
}
```
</details>

<details>
<summary>Hint 3: Parsing flags</summary>

```go
path     := flag.String("path", "/", "path to check")
diskWarn := flag.Int("disk-warn", 80, "disk warning threshold %")
diskCrit := flag.Int("disk-crit", 90, "disk critical threshold %")
loadWarn := flag.Float64("load-warn", 2.0, "1-min load warning threshold")
flag.Parse()
```
</details>

<details>
<summary>Hint 4: Writing tests</summary>

For `checkDisk`, call it with a known path and very high thresholds so it always returns OK:

```go
func TestCheckDiskOK(t *testing.T) {
    _, code := checkDisk("/", 99, 100)
    if code != 0 {
        t.Errorf("expected exit 0 for very high thresholds, got %d", code)
    }
}
```

For `checkLoadAvg`, provide a mock value instead of reading `/proc/loadavg`:

```go
func checkLoadAvgValue(load, warn float64) (string, int) { ... }
```
</details>
