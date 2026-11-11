# C08 Go for Infrastructure Engineering

> Status: **draft** syllabus (v0.1, 2026-11-11). Lessons, labs and assessments are not written yet. Nothing in this course has been tested.
> Part B, Technical foundations · Recommended for SRE and Platform paths, optional elsewhere · Level: beginner (in Go) → intermediate · About 56 hours

Kubernetes, Docker, Terraform, Prometheus and most cloud-native tools are written in Go, and Go appears in 55% of the international postings in our research. This course is for people who can already program a little (C05 level) and want to build the kind of software infrastructure runs on: fast CLIs, concurrent checkers, HTTP services and webhook receivers, Kubernetes API clients, and single static binaries that ship without a runtime. You learn the language through those tools, then finish by releasing, profiling and tuning them.

## Who this course is for

- Engineers who finished C05 Python (or equivalent) and are aiming at SRE or Platform roles, especially at product companies.
- DevOps engineers who need to read, debug or extend Go tools: controllers, exporters, Terraform providers.
- Python automators whose scripts need to become fast, dependency-free binaries.
- Learners preparing for Go-based extensions in C23 Platform Engineering or C26 Distributed Systems.

This is not a first programming course. If you have never written a function or a test, take C05 first.

## What you will be able to do

- Set up, build, vet, test and format Go modules, and manage dependencies safely.
- Model infrastructure data with structs and small interfaces, and handle errors the Go way.
- Write table-driven tests, HTTP tests, benchmarks and fuzz tests, and find data races.
- Build CLIs with subcommands, strict configuration loading and signal handling.
- Run bounded concurrent work with goroutines, channels, errgroup and context, without leaks.
- Build HTTP clients that do not hang and services with health checks, metrics and graceful shutdown.
- Query and watch Kubernetes resources with client-go using least-privilege RBAC.
- Release static binaries for several platforms and minimal container images with GoReleaser.
- Find and fix CPU, memory and goroutine problems with pprof, backed by measurements.

## How the course is organised

| Module | Title | Lessons | Hours (lessons + labs) |
|---|---|---|---|
| C08-M1 | The Go toolchain and the language core | C08-L01 to C08-L04 | 8.5 |
| C08-M2 | Packages, dependencies and testing | C08-L05 to C08-L06 | 4.5 |
| C08-M3 | Command-line tools and configuration | C08-L07 to C08-L08 | 5.0 |
| C08-M4 | Concurrency for operations tools | C08-L09 to C08-L10 | 5.0 |
| C08-M5 | HTTP clients and services | C08-L11 to C08-L12 | 5.0 |
| C08-M6 | Kubernetes clients, releases and performance | C08-L13 to C08-L15 | 8.0 |

15 lessons, each with a lab. From module 2 on, every module has a lab that starts from a broken program and a symptom:

- C08-LAB06 "The test suite that passes on Tuesdays" (flaky tests and a data race)
- C08-LAB08 "The config that is read but ignored" (silent decoding failures)
- C08-LAB10 "The checker that never finishes" (goroutine leak and missing deadline)
- C08-LAB11 "The client that exhausts its sockets" (connection leaks, no timeouts)
- C08-LAB15 "The log parser that eats the node" (profiling a memory-hungry tool)

The full lesson-by-lesson design is in `Course_Syllabus.md`, generated from `syllabus.yaml`.

## Time

About 56 hours: 36 hours of lessons with labs, about 14 hours of practical assignments and knowledge checks, and about 6 hours of skill validations. Suggested pace: 6-8 hours a week for 8 weeks.

## Environment you need

- Ubuntu 24.04 LTS (native, VM or WSL2), macOS or Windows. Labs are written for Linux.
- A currently supported Go release (one of the two newest minor versions; each lab records its version).
- VS Code with the Go extension (gopls) or GoLand, and Git.
- Docker Engine or Podman for the image lab (C08-LAB14) and kind for the Kubernetes lab (C08-LAB13).

Cost: free. All labs run on your own machine.

## How to study it

1. Compare each new idea with how you would do it in Python. The lessons point out where Go differs on purpose.
2. Run `go vet`, `gofmt` and `go test -race` every time. Make them habits, not chores.
3. Keep one repository. The health-check engine you start in C08-L03 grows through the course into a concurrent CLI, a service and a released binary.
4. In the troubleshooting labs, gather evidence (race reports, goroutine dumps, profiles) before you change code, and put it in your incident or performance note.
5. Attempt the skill validations (C08-SV1 to C08-SV4) after modules 4, 5 and 6.

## Assessment

- Knowledge checks in every lesson (self-diagnosis).
- Four timed skill validations: a concurrent checker CLI, a production-shaped HTTP service, a hanging and racy tool to debug, and a least-privilege Kubernetes reporter.
- Optional capstone: rewrite one tool from your C05 toolkit in Go as a released static binary with a performance note.

## Where this course leads

- C11 CI/CD: release your binaries from a pipeline.
- C15 Kubernetes and C23 Platform Engineering: controllers and operators build on client-go.
- C25 Observability: exporters and instrumentation in Go.
- C26 Distributed Systems: Go services in the event-driven labs.

## Status

Draft syllabus written 2026-11-11. Nothing has been written or tested beyond this design. Open questions for the coordinator are at the end of `syllabus.yaml`.
