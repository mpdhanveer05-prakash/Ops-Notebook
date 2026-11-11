# C08 Go for Infrastructure Engineering: Course Overview

> Draft · 2026-11-11 · Companion to `README.md` and `syllabus.yaml`

## The problem this course solves

Sooner or later, infrastructure engineers hit the limits of scripts. A health checker has to probe 5,000 endpoints in under a minute. A CLI has to be installed on hundreds of machines that have no Python. A webhook receiver has to stay up through deploys without dropping requests. A small tool has to watch a Kubernetes cluster and react within seconds. And the tools they use every day (kubectl, Terraform, Helm, Prometheus exporters, container runtimes) are written in Go, so reading and fixing them means reading Go.

Go was designed for exactly this kind of software. It compiles to a single static binary, starts instantly, has concurrency built into the language, ships a production-grade HTTP server in the standard library and has first-class Kubernetes client libraries. It is also deliberately small, so an engineer who already programs can become productive in weeks.

Generic Go courses teach the language through algorithms or web applications. This course teaches it through infrastructure tools: every lesson extends a health-check engine, a CLI, a webhook service or a Kubernetes reporter.

## Where it sits in the curriculum

| Before | This course | After |
|---|---|---|
| C05 Python (required: you must already program) | C08 Go | C11 CI/CD (release pipelines for your binaries) |
| C09 Git (recommended) | | C15 Kubernetes, C23 Platform Engineering (controllers and operators) |
| C12 Docker and C15 Kubernetes (recommended for C08-L13 and C08-L14) | | C25 Observability (exporters), C26 Distributed Systems (Go services) |

C08 is **recommended** on the SRE and Platform paths and **optional** on the others. No later course requires it. It can be taken any time after C05; the Kubernetes lesson (C08-L13) can be deferred until after the first modules of C15.

## What the job market says

From our analysis of 381 postings (276 international, 105 India):

- **Go appears in 55.1% of international postings** (the third most-mentioned skill, after Python and Kubernetes) and **36.2% in India**. International product companies and SRE/Platform roles drive the demand; Indian IT services ask for it less.
- **Kubernetes** (58.7% international, 76.2% India) is the ecosystem Go serves. That is why client-go has its own lesson.
- **Troubleshooting** (43.8% and 61.0%) shapes the course. Five of the 15 labs start from a broken program, and they practise the race detector, goroutine dumps and profiling.
- Senior international roles are where Go peaks. So the course goes beyond syntax to concurrency correctness, production HTTP behaviour and performance work, which interviews for those roles probe.

So Go is a strong differentiator for SRE and Platform roles at product companies and global capability centres, and a "nice to have" for Indian IT-services DevOps roles. The course is sized accordingly: about 56 hours, compact rather than encyclopaedic.

## What learners build

1. `hostinfo` and a Go port of the C05 disk checker: toolchain and core language.
2. A pluggable **health-check engine** with typed errors and structured logs.
3. **brewctl-go**, a CLI with subcommands and strict YAML configuration.
4. A **concurrent checker** for hundreds of endpoints with limits, deadlines and cancellation.
5. A **deploy-event webhook service** with health, readiness, Prometheus metrics and graceful shutdown.
6. **podwatch**, a client-go tool that reports unhealthy Brewbase pods on kind, running in-cluster with read-only RBAC.
7. A **multi-platform release** of the service (binaries, distroless image, checksums) with GoReleaser.
8. A **performance note** with before/after measurements for a tuned log processor.

## How it is taught

- **Problem first, compared with Python.** Each lesson starts from an operational need and often from the Python version learners wrote in C05. They see why Go makes a different choice (errors as values, explicit timeouts, static types).
- **Build it small, then use the real tool.** `flag` before cobra; a channel-based pool before errgroup; a raw `watch` before informers; `go build` with `-ldflags` before GoReleaser.
- **Theory and practice.** About 30% explanation and demonstration, 70% lab and assignment. Every lesson has a lab.
- **Lab tiers.** Nearly all labs are `local`. C08-LAB14 uses `local-containers` to build images. C08-LAB13 uses `local-k8s` (kind). No cloud account is needed.
- **Brewbase.** Labs call the Brewbase orders-API mocks from C05, receive Brewbase deploy webhooks and watch Brewbase pods on kind. They use the `DROP_READINESS` failure switch to prove that podwatch works.
- **Troubleshooting labs.** From module 2 on, each module has a broken starting point and a symptom. Evidence goes in the incident note: race reports, goroutine dumps, `ss` output, profiles.

## Deliberately out of scope (and who owns it)

| Topic | Owner | What C08 does |
|---|---|---|
| Programming fundamentals (variables, loops, functions from zero) | C05 Python | Assumed; Go syntax is taught by comparison |
| Kubernetes objects, RBAC design, controllers and operators in depth | C15 Kubernetes | Refresher plus client-go reads and watches; operators and CRDs stay in C15 (Kubebuilder is further reading) |
| Dockerfiles, image hardening | C12 Docker | Builds a minimal image as a release artifact only |
| CI release pipelines, artifact repositories | C11 CI/CD | Local GoReleaser snapshots; releasing from CI is in C11 |
| Signing, SBOMs, supply-chain policy | C21 DevSecOps | Checksums only; points to C21 |
| Prometheus, dashboards, alerting | C25 Observability | Exposes metrics with client_golang |
| HTTP and TLS mechanics | C04 Networking | Refresher only |
| Web frameworks, ORMs, front-end work | Not in this programme | Not covered |

## Currency notes

- **Go releases.** Go supports its two newest minor releases. Each lab records the version it was written against. Lessons use features that are current in recent releases: enhanced `ServeMux` routing patterns (Go 1.22+), `testing.B.Loop` (Go 1.24+), `sync.WaitGroup.Go` and container-aware `GOMAXPROCS` (Go 1.25+). They will be re-verified when lessons are written.
- **Module mode only.** Tutorials that use `GOPATH` mode or `dep` are outdated; modules are the only supported workflow.
- **YAML libraries.** The long-standing `gopkg.in/yaml.v3` repository was marked unmaintained in 2025. C08-L08 teaches the maintained successor and the `sigs.k8s.io/yaml` approach that Kubernetes tooling uses. (This is not yet in our deprecations data and is listed as an open question.)
- **Kubernetes API changes.** Use EndpointSlice rather than the deprecated Endpoints API (DEP-05). ServiceAccount token Secrets are no longer created automatically; use `kubectl create token` or projected tokens (DEP-48).
- **Logging.** The standard library's `log/slog` (Go 1.21+) replaces many third-party structured loggers for new tools.

## How learners are assessed

- Knowledge checks in every lesson: predict-the-output questions (slices, `defer`, goroutines) and read-this-error questions.
- Four timed skill validations (C08-SV1 to C08-SV4): a concurrent checker CLI, a production-shaped HTTP service, a hanging and racy tool to debug, and a least-privilege Kubernetes reporter on kind.
- An optional capstone that rewrites one C05 toolkit tool in Go, with a profile-backed performance note.

## Quality and honesty

This is a draft design. No lesson, lab or command has been executed. Labs will record the Go version, OS and library versions when they are validated.
