# C08 Go for Infrastructure Engineering: Prerequisites

> Draft · 2026-11-11

## Required prior knowledge

| You need to be able to... | Taught in |
|---|---|
| Write functions with parameters and return values, and split code into modules | C05-L05 |
| Use lists/arrays and dictionaries/maps to filter, sort and group records | C05-L04 |
| Handle errors deliberately and use exit codes | C05-L08 |
| Read and write JSON and YAML from code | C05-L10 |
| Call a REST API with timeouts and handle HTTP status codes | C05-L12, C05-L13 |
| Write and run unit tests | C05-L16 |
| Build a small command-line tool with subcommands | C05-L15 |
| Use a Linux terminal, processes, signals and systemd basics | C02 |

## Recommended prior knowledge

| Helpful to know | Taught in | Used in |
|---|---|---|
| Concurrency ideas: threads, async, rate limits | C05-L19 | C08-L09, C08-L10 |
| Webhooks and HMAC signatures | C05-L14 | C08-L12 |
| Git branches and tags, semantic versioning | C09 | C08-L05, C08-L14 |
| Container images, non-root and minimal bases | C12 | C08-L14 |
| Kubernetes Pods, Deployments, ServiceAccounts and RBAC | C15 | C08-L13 (can be deferred) |
| Prometheus metric types | C25 | C08-L12 (a refresher is included) |

## Self-assessment

Answer in any language you know. The answer key is below.

1. Write (in pseudocode or Python) a function that returns the names of hosts whose `status` is not `"ok"`, sorted alphabetically, from a list of `{name, status}` records.
2. What is the difference between a list (or array) and a dictionary (or map), and when would you use each?
3. A script calls an API with no timeout and the server never responds. What happens to the script?
4. What does it mean for an operation to be idempotent? Give one HTTP method that is, and one that usually is not.
5. Why should a command-line tool write errors to stderr rather than stdout?
6. In a unit test, why would you replace a real HTTP call with a fake?
7. What does a non-zero exit code from a cron or CI job usually trigger?
8. Two threads increment the same counter 1,000 times each without a lock. Why might the result be less than 2,000?
9. What is a JSON object key, and what happens if your code expects `timeout` but the file says `timeOut`?
10. What is a static binary, and why is it convenient for infrastructure tools?

### Answer key

1. Any correct version, for example: `sorted(h["name"] for h in hosts if h["status"] != "ok")`.
2. A list is ordered and accessed by position; a dictionary maps keys to values and is accessed by key. Use a list for sequences, a dictionary for lookups by name or ID.
3. It waits forever (hangs), holding resources, unless something external kills it.
4. Doing it once or many times has the same effect. GET, PUT and DELETE are idempotent; POST usually is not.
5. So that machine-readable output on stdout stays clean for pipes and redirection, while errors remain visible.
6. To make the test fast, deterministic and independent of the network and of the other service's state.
7. A failure: an alert, a failed pipeline stage or a retry, depending on the system.
8. A race condition: read-modify-write steps interleave and some increments are lost.
9. A key is the name in a name/value pair. A case-sensitive or strict parser treats `timeOut` as a different key, so `timeout` keeps its default. The change silently has no effect unless the code rejects unknown keys.
10. A binary that includes everything it needs (no interpreter or shared libraries). You copy one file to a machine or a minimal container image and it runs.

### What your score means

- **Questions 1-7 cover required knowledge.** If you got fewer than 5 of them right, take **C05 Python** first, at least modules C05-M1 to C05-M5.
- **Questions 8-9** are covered again in C08-L10 and C08-L08. Missing them is fine.
- **Question 10** is a preview of C08-L14.

## Hardware, software and accounts

| Item | Requirement |
|---|---|
| Computer | 8 GB RAM minimum (16 GB recommended for the kind lab), 20 GB free disk |
| Operating system | Ubuntu 24.04 LTS (native, VM or WSL2) is the reference. macOS and Windows work for most labs |
| Go | A currently supported release (one of the two newest minors). Each lab records the version it was written against |
| Editor | VS Code with the Go extension (gopls), or GoLand |
| Tools | Git, `jq`, `curl`, `lsof`/`ss` (Linux) |
| Containers | Docker Engine or Podman for C08-LAB14; kind on Docker or Podman for C08-LAB13 |
| Accounts | None required. A GitHub account is useful for hosting your repository |
| Cost | Free |

## Skip guidance for experienced learners

| If you can already... | You may skip | Prove it by |
|---|---|---|
| Write Go with structs, interfaces and wrapped errors, and use modules | C08-M1 | Completing the C08-LAB04 assignment unaided in under 60 minutes |
| Write table-driven tests, use httptest and fix races | C08-L06 | Fixing C08-LAB06 in under 45 minutes |
| Build concurrent tools with errgroup and context deadlines | C08-M4 | Passing C08-SV1 |
| Build HTTP services with graceful shutdown and metrics | C08-M5 | Passing C08-SV2 |

Even experienced Go developers should take C08-L13 (client-go with least-privilege RBAC), C08-L14 (static release engineering) and the troubleshooting labs, which focus on operations concerns.
