# 04 - Programming & Scripting

> Module guide · Last verified: 2026-11-11 · Part of the DevOps / SRE / Cloud / Platform Engineering learning catalogue

## Subject overview

DevOps engineers automate. Python is the most requested language, Bash is assumed, Go is valued in cloud-native and platform roles, and YAML/JSON/regex/REST APIs are daily tools. Product companies also test coding in interviews.

## Important concepts

- Python fundamentals: data structures, functions, modules, virtual environments
- Error handling, logging and exit codes
- Working with files, JSON/YAML, environment variables
- Calling REST APIs (requests), pagination, auth, webhooks
- Regular expressions for log parsing
- jq for JSON on the command line
- Go basics: types, structs, interfaces, goroutines (for cloud-native tooling)
- Basic JavaScript for reading Node apps and developer portals
- Testing your automation

## Recommended learning order

Work through these in order (sorted by learning stage, then difficulty, theory before practice):

| ID | Resource | Type | Level | Nature | Cost | Stage | Why |
|---|---|---|---|---|---|---|---|
| M04-008 | [Learn X in Y Minutes (YAML, JSON, Bash, Python, Go, HCL and more)](https://learnxinyminutes.com/) | Reference / Tool | Beginner | Theoretical | Free | Stage 1-3 | Single-page syntax tours; ideal for quickly learning YAML/HCL syntax before Kubernetes and Terraform |
| M04-001 | [The Python Tutorial (official)](https://docs.python.org/3/tutorial/) | Official Documentation | Beginner | Combined | Free | Stage 1-2 | The authoritative introduction to the most-requested automation language in DevOps/SRE job descriptions |
| M04-003 | [Python for Everybody (PY4E)](https://www.py4e.com/) | Course / Structured Programme | Beginner | Combined | Free | Stage 1-2 | Complete free university course with book, videos and auto-graded exercises |
| M04-002 | [Automate the Boring Stuff with Python](https://automatetheboringstuff.com/) | Book | Beginner | Practical | Free | Stage 1-2 | Free online book focused on practical automation, the way DevOps engineers actually use Python |
| M04-004 | [Exercism (Python, Go, Bash and 70+ language tracks)](https://exercism.org/) | Hands-on Lab / Platform | Beginner-Intermediate | Practical | Free (registration required) | Stage 1-3 | Free, non-profit practice platform with Bash, Python and Go tracks directly relevant to DevOps scripting |
| M04-007 | [MDN JavaScript Guide](https://developer.mozilla.org/en-US/docs/Web/JavaScript/Guide) | Official Documentation | Beginner | Combined | Free | Stage 2-3 | Authoritative free JavaScript reference; useful for full-stack pipelines and developer portals |
| M04-011 | [Postman Learning Center](https://learning.postman.com/) | Official Documentation | Beginner | Combined | Free | Stage 2-3 | Practical docs for the most popular API client; good entry point to REST, auth and API testing |
| M04-005 | [A Tour of Go](https://go.dev/tour/) | Tutorial / Guide | Beginner-Intermediate | Combined | Free | Stage 2-3 | Official interactive introduction to the language behind Kubernetes, Docker, Terraform and Prometheus |
| M04-006 | [Go by Example](https://gobyexample.com/) | Reference / Tool | Beginner-Intermediate | Practical | Free | Stage 2-4 | Concise, runnable examples covering everything needed to write CLI tools and services in Go |
| M04-009 | [jq Manual](https://jqlang.org/manual/) | Official Documentation | Beginner-Intermediate | Practical | Free | Stage 2-4 | jq is the standard tool for slicing JSON from kubectl, AWS/Azure/GCP CLIs and REST APIs |
| M04-010 | [regex101](https://regex101.com/) | Reference / Tool | Beginner-Intermediate | Practical | Free | Stage 2-4 | The most used regex testing tool; explains each token and supports the flavours used in log parsing and CI |

### Also relevant (primary home in another module)

| ID | Resource | Type | Level | Cost |
|---|---|---|---|---|
| M01-001 | [CS50x: Introduction to Computer Science](https://cs50.harvard.edu/x/) | Course / Structured Programme | Beginner | Free |
| M01-004 | [The Missing Semester of Your CS Education](https://missing.csail.mit.edu/) | Course / Structured Programme | Beginner | Free |
| M02-006 | [GNU Bash Reference Manual](https://www.gnu.org/software/bash/manual/) | Official Documentation | Beginner-Intermediate | Free |
| M03-006 | [MDN Web Docs: HTTP](https://developer.mozilla.org/en-US/docs/Web/HTTP) | Official Documentation | Beginner-Intermediate | Free |
| M02-007 | [Greg's Wiki BashGuide (with Bash FAQ & Pitfalls)](https://mywiki.wooledge.org/BashGuide) | Tutorial / Guide | Beginner-Intermediate | Free |
| M02-016 | [PowerShell documentation](https://learn.microsoft.com/en-us/powershell/) | Official Documentation | Beginner-Intermediate | Free |
| M02-008 | [ShellCheck (shell script linter)](https://www.shellcheck.net/) | Reference / Tool | Beginner-Intermediate | Free |

**Coverage:** 3 theoretical · 6 practical · 9 combined; 7 official docs/standards; 10 with hands-on practice.

## Practical exercises

1. Write a Python CLI that calls a public REST API, handles errors and outputs JSON
2. Parse an NGINX access log with regex and report top IPs and status codes
3. Use jq to extract fields from `kubectl get pods -o json` or a cloud CLI
4. Automate a cloud task with an SDK (e.g., list unattached disks)
5. Complete 20 Exercism exercises in Python and 10 in Bash or Go

## Related projects

- **B2 - Bash + Python automation toolkit** (Beginner) - see [22_GitHub_Projects](../22_GitHub_Projects/README.md#b2)
- **I8 - Automated backups and restore testing** (Intermediate) - see [22_GitHub_Projects](../22_GitHub_Projects/README.md#i8)

## Career relevance

Python/Bash are core for all paths; Go is a plus for Platform/SRE at product companies; coding rounds are common at FAANG/product companies.

## Core vs optional

Mandatory: Python + Bash, JSON/YAML, REST basics. Optional: Go (strongly recommended for Platform/SRE), JavaScript.
