# L01 Knowledge Check — Answers

## Question 1
**Correct answer: B** — It runs on any Linux machine with the right CPU architecture without installing anything.

With `CGO_ENABLED=0`, the Go linker includes all required code from the standard library into the binary itself. No libc, no dynamic linker, no runtime interpreter is needed. This is why Kubernetes node agents can be deployed by copying a file.

## Question 2
**Correct answer: C** — go.sum

`go.sum` contains one or two lines per module version: the hash of the full module zip and optionally the hash of just the `go.mod` file. The Go toolchain verifies these hashes against the public checksum database (sum.golang.org) so that a compromised module server cannot silently inject malicious code.

## Question 3
**Correct answer: A** — You called `fmt.Println` with extra arguments that will be silently discarded.

`fmt.Println` does not take a format string; it prints all its arguments separated by spaces. If you wrote `fmt.Println("count:", count)` that is fine, but `go vet` flags cases like `fmt.Println("count: %d", count)` where the `%d` verb is treated as a plain string — a likely mistake where `Printf` was intended.

## Question 4
**Correct answer: B** — The exact compiler release used for reproducible builds, downloaded automatically if needed.

The `go` line sets the minimum language version. The `toolchain` line specifies which compiler binary to use. With `GOTOOLCHAIN=auto`, the toolchain will download `go1.24.3` if the installed version is older. This lets a team pin the compiler without requiring everyone to install the exact same version manually.

## Question 5
**Correct answer: B** — Run `gofmt -w ./...` to auto-format and commit the result.

`gofmt -l` only lists files; `-w` applies the changes in-place. After running `-w`, do `git diff` to review what changed, then commit. CI pipelines often run `gofmt -l ./...` and fail if anything is printed, so the fix is to format locally and push.

## Question 6
**Correct answer: B** — `GOOS=linux GOARCH=amd64 go build -o tool-linux .`

Go cross-compilation is controlled by environment variables, not flags. Set `GOOS` to the target operating system and `GOARCH` to the target CPU architecture before running `go build`.

## Question 7
**Correct answer: D** — Go 1.23

The Go project supports the two newest minor releases. If 1.26 is current, 1.25 and 1.26 are supported, and 1.24 and older are not. Teams running 1.24 (or 1.23) should upgrade.

## Question 8
**Correct answer: C** — `go run main.go`

`go run` compiles the program into a temporary directory, runs it and then discards the binary. It is useful during development for quick feedback. For production or repeated use, `go build` is preferred because the compilation cost is paid once.
