# L01 Practical Assignment — Reference Solution

## Solution structure

```
hostinfo/
├── go.mod
├── main.go
└── main_test.go
```

## main.go

```go
package main

import (
	"encoding/json"
	"flag"
	"fmt"
	"os"
	"runtime"
)

type HostInfo struct {
	Hostname    string `json:"hostname"`
	OS          string `json:"os"`
	Arch        string `json:"arch"`
	CPUs        int    `json:"cpus"`
	GoVersion   string `json:"go_version"`
	FreeMemoryMB uint64 `json:"free_memory_mb"`
}

func collectInfo() (HostInfo, error) {
	hostname, err := os.Hostname()
	if err != nil {
		return HostInfo{}, fmt.Errorf("hostname: %w", err)
	}
	var m runtime.MemStats
	runtime.ReadMemStats(&m)
	return HostInfo{
		Hostname:    hostname,
		OS:          runtime.GOOS,
		Arch:        runtime.GOARCH,
		CPUs:        runtime.NumCPU(),
		GoVersion:   runtime.Version(),
		FreeMemoryMB: m.Sys / 1024 / 1024,
	}, nil
}

func main() {
	jsonMode := flag.Bool("json", false, "output JSON instead of plain text")
	flag.Parse()

	info, err := collectInfo()
	if err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}

	if *jsonMode {
		enc := json.NewEncoder(os.Stdout)
		enc.SetIndent("", "  ")
		if encErr := enc.Encode(info); encErr != nil {
			fmt.Fprintln(os.Stderr, "json encode:", encErr)
			os.Exit(1)
		}
		return
	}

	fmt.Println("Hostname:     ", info.Hostname)
	fmt.Println("OS:          ", info.OS)
	fmt.Println("Arch:        ", info.Arch)
	fmt.Println("CPUs:        ", info.CPUs)
	fmt.Println("Go:          ", info.GoVersion)
	fmt.Println("Free Mem MB: ", info.FreeMemoryMB)
}
```

## main_test.go

```go
package main

import "testing"

func TestCollectInfo(t *testing.T) {
	info, err := collectInfo()
	if err != nil {
		t.Fatalf("collectInfo: %v", err)
	}
	if info.Hostname == "" {
		t.Error("hostname is empty")
	}
	if info.OS == "" {
		t.Error("os is empty")
	}
	if info.CPUs <= 0 {
		t.Errorf("cpus is %d, want > 0", info.CPUs)
	}
}
```

## Marking notes

| Criterion | Check |
|---|---|
| Plain text output unchanged | `./hostinfo` prints all six lines |
| JSON output valid | `./hostinfo --json \| python3 -m json.tool` exits 0 |
| go vet clean | `go vet ./...` prints nothing |
| gofmt clean | `gofmt -l ./...` prints nothing |
| Test passes | `go test ./...` exits 0 |
| JSON keys correct | `hostname`, `os`, `arch`, `cpus`, `go_version`, `free_memory_mb` |
