# C05 Python for DevOps and Automation: Course Overview

> Draft · 2026-11-11 · Companion to `README.md` and `syllabus.yaml`

## The problem this course solves

Infrastructure teams spend a large part of every week on small, repetitive jobs: check whether a fleet is healthy, find the errors in last night's logs, rotate files, call an API to tag resources, tell a chat channel when a deployment finishes, fix a configuration file in fifty places. Bash handles the first few well. As soon as the job involves structured data (JSON, YAML), HTTP APIs, retries, tests or a tool that other people will install, shell scripts become fragile and hard to review.

Python fills that gap. It has a large standard library for files, processes and data, mature libraries for HTTP and the clouds, a test framework (pytest) that makes automation safe to change, and packaging tools that turn a script into a tool. It is also the language most operations interviews use for coding questions.

Most free Python courses teach the language through games, string puzzles or data science. Learners then have to work out for themselves how to use it for operations. This course does the reverse: every concept appears first as an operations problem, then as the Python feature that solves it.

## Where it sits in the curriculum

| Before | This course | After |
|---|---|---|
| C01 IT fundamentals, C02 Linux administration (required) | C05 Python | C08 Go (requires C05) |
| C04 Networking (recommended for the HTTP lessons) | | C11 CI/CD (runs your tests and packages) |
| C06 Bash (recommended; owns regex and the YAML/JSON syntax primer) | | C13-C19 infrastructure and cloud courses, C22 SRE, C25 Observability, C28 Advanced |

C05 is a shared foundation: all seven career paths treat it as core. It is part of the common stages 1-2 that every learner takes.

## What the job market says

Our analysis of 381 postings (276 international, 105 India, collected for this programme) found:

- **Python is named in 59.8% of international and 66.7% of Indian postings**, more than any other language and on a par with Kubernetes. It is a mandatory skill on every path.
- **Troubleshooting appears in 43.8% (international) and 61.0% (India) of postings.** Junior candidates are tested on fundamentals and debugging rather than tool lists. That is why five of the 22 labs start from a broken script or environment.
- **Cloud skills** (AWS 49-58%, Azure 29-41%) mean SDK automation is expected; we teach boto3 in depth and compare the Azure and Google client libraries.
- Product companies test coding in interviews, so the course builds real fluency with data structures, functions and tests, not just copy-paste automation.

Depth follows that evidence. The most time goes to structured data, APIs, testing and troubleshooting (modules 3-5), the skills that separate a script writer from someone who builds reliable tools.

## What learners build

One growing codebase rather than 22 throwaway exercises:

1. Small checks: host report, disk and load thresholds, inventory queries (M1).
2. Operations utilities: log archiver, log report, service health wrapper (M2).
3. Configuration tooling: manifest validator and environment-aware config generator (M3).
4. Integrations: a Brewbase orders-API client and a deploy-notification webhook receiver (M4).
5. `brewctl`: a tested, linted, packaged CLI installed with `pipx` (M5).
6. `brewops`: an operations toolkit that checks a running Brewbase, reports stuck orders and sends alerts; plus an offline cloud waste report (M6).

The toolkit is the Python half of project **P02** (owned by C06), so learners leave with portfolio evidence.

## How it is taught

- **Problem first.** Each lesson opens with an operational question, such as "monitoring says backups succeeded, but the restore failed. Why?"
- **Build it small, then use the real tool.** Learners parse a log line with string methods before regex, page through an API by hand before writing a generator, and write argparse before Typer.
- **Theory and practice.** About a third of each lesson is explanation and demonstration; two thirds is lab and assignment. Every lesson has a lab.
- **Lab tiers.** Almost everything is `local` (a terminal on Ubuntu or WSL2). C05-LAB21 uses a `local-vm` to reproduce a systemd timer job; C05-LAB22 optionally runs Brewbase with Compose (`local-containers`). Single-file mocks of the Brewbase APIs mean learners do not need Docker before C12.
- **Brewbase.** Labs read Brewbase logs, call its orders and inventory APIs, check its health endpoints and use its failure switches (`DROP_READINESS`, `WORKER_CRASH_RATE`) to prove alerts work.
- **Troubleshooting labs.** From module 2 on, each module has a lab that starts from a broken state and a symptom. Learners diagnose, fix and write a short incident note.
- **Testing is not optional.** From C05-L16 on, every lab's solution includes pytest tests that run offline.

## Deliberately out of scope (and who owns it)

| Topic | Owner | What C05 does |
|---|---|---|
| Regex syntax, text processing with grep/sed/awk, `jq`/`yq`, YAML and JSON syntax primer | C06 Bash | Short refresher in C05-L07 and C05-L10, then uses them from Python |
| HTTP, TLS and DNS mechanics | C04 Networking | Refresher in C05-L12 |
| systemd units and timers in depth | C02 Linux, C06 Bash | Uses them to run Python jobs (C05-L21) |
| Git, tags and semantic versioning | C09 Git | Uses tags for package versions (C05-L18) |
| CI pipelines that run your tests | C11 CI/CD | Mentions pre-commit and CI parity only |
| Cloud services and IAM design | C16-C19 | SDK usage only, read-only and mocked by default |
| Secrets managers (Vault/OpenBao), supply-chain security | C21 DevSecOps | Basic pinning, file-permission secrets, no committed credentials |
| Ansible templating | C14 Ansible | Jinja2 for standalone config generation only |
| Data science, web application development, machine learning | Not in this programme (MLOps is C28) | Not covered |

## Currency notes

- **Python versions.** Python 3.9 reached end of life in October 2025 and 3.10 in October 2026. Labs target a currently supported release (3.12 or newer) and record the version. Tutorials that start with `python` 2 syntax or `pip install` into the system interpreter are outdated; on Ubuntu 24.04 the system Python is marked "externally managed" (PEP 668), so learners use virtual environments, `pipx` or `uv` from the start.
- **Operating systems.** Inventory exercises flag CentOS 7/Stream 8 (DEP-20) and Ubuntu 20.04 (DEP-40a) as end-of-life examples.
- **AWS free tier** changed for new accounts in July 2025 (DEP-17); our cloud lab runs on a local mock so no account is needed.
- **Azure AD is now Microsoft Entra ID** (DEP-18); the Azure SDK comparison uses `azure-identity` and current naming.
- **YAML loading.** Older tutorials use `yaml.load()` without a loader; we teach `yaml.safe_load()` only.
- **Packaging.** `setup.py`-only projects are legacy. We use `pyproject.toml` with a modern build backend.

## Quality and honesty

This is a draft syllabus. No lesson, lab or command has been executed yet. Every lab will record the OS, Python and library versions it was run against when it reaches `validated` status.
