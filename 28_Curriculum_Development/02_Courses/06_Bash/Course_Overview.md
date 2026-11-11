# C06 Course Overview: Bash Scripting and Command-Line Automation

> Draft · 2026-11-11 · Companion to `syllabus.yaml`

## The problem space

Every engineering team has shell scripts in production, whether or not anyone admits it: the `entrypoint.sh` in a container image, the `run:` block in a pipeline, the cron job that rotates something, the health check a load balancer calls, the one-liner someone pastes during an incident. They are short, so nobody tests them, and they fail in predictable ways: unquoted variables meeting real data, pipelines that hide a failure, `set -e` trusted to catch things it does not catch, jobs that behave differently under cron, scripts saved with Windows line endings.

C06 treats Bash as an engineering language with sharp edges. Learners first find out how the shell actually parses a line, because almost every surprising script traces back to expansion and word splitting. Then they add the habits that make scripts trustworthy unattended: explicit failure handling, clean-up, locking, idempotency, scheduling, linting and tests.

The course also owns the **text and structured-data skills** the rest of the curriculum assumes: regular expressions, `grep`/`sed`/`awk`, the YAML and JSON syntax primer, and `jq`/`yq`.

## Where it sits in the curriculum

| Before | This course | After |
|---|---|---|
| C02 (shell basics, files, systemd, introductory Bash in C02-L24) | C06, Part B, core on all seven paths | C14 Ansible (requires C06); C11 CI/CD and C15 Kubernetes (recommend C06 and use the YAML primer); C05 Python (recommends C06) |

C06 **owns** (`Curriculum_Design_Principles.md` §4): Bash scripting, regular expressions, text processing with grep/sed/awk, command-line JSON/YAML with jq/yq, and the **YAML and JSON syntax primer**. courses.yaml also gives it cron and systemd timers, ShellCheck and bats testing. C02 owns systemd services; C06-L18 builds timers on top of C02-L11.

## What the job market says

From the 381 postings analysed on 2026-11-11 (`00_Master_Research/Job_Market_Skills_Analysis.md`):

| Signal | International | India | What we did about it |
|---|---|---|---|
| Bash / shell | asked inside automation requirements | 39.0% | Core course on every path |
| Linux | 26.8% (38% of SRE roles) | 41.0% | All labs run on the C02 Ubuntu and Rocky servers |
| Troubleshooting / debugging | 43.8% | 61.0% (core) | Six broken-environment labs and a break-fix validation (C06-SV2) |
| Python | 59.8% | 66.7% | C06 does not compete with Python; C06-L22 teaches when to switch to it (C05) |
| Kubernetes, Terraform, CI/CD tools | 35.9-58.7% | 61.9-76.2% | Their YAML and JSON handling rests on C06-L14 to C06-L16 |

The research guide for programming and scripting rates Python and Bash as mandatory and YAML/JSON/regex as "daily tools"; the gap analysis asks for "text processing pipeline (grep/sed/awk/jq), robust scripting patterns, regex". Those three areas get the most depth here.

## What learners build

A single **brewbase-ops** toolkit grows through the course and becomes the base of project **P02 Bash automation toolkit** (seed brief B2):

- `check-orders.sh`: a health check for the Brewbase orders service with 0/1/2 exit codes.
- `bb-logs`: a log query CLI with options, a shared library, text/CSV/JSON output.
- `switch-release.sh`: an atomic release switch with retries, traps and a lock.
- Redaction and reporting filters in `sed` and `awk`; a regex test bench.
- `jq`/`yq` scripts that report on API JSON and bump versions across a repository of YAML.
- cron jobs converted to systemd timers with catch-up and limits.
- A bats test suite, ShellCheck/shfmt checks, a pre-commit hook and a Makefile that installs the toolkit on a clean machine.

## How the course is taught

- **Problem first.** For example: "the backup has reported success for three weeks and every archive is empty".
- **Predict, then run.** Prediction exercises with `set -x` and a `printargs` helper are used throughout M1 and M4 to make expansion and regex behaviour visible.
- **Build it small, then the real tool.** Learners write a retry loop before using `timeout` and `flock`, parse options by hand before `getopts`, and edit YAML with `sed` (and watch it fail) before `yq`.
- **Theory and practice balance.** About 30% explanation, 70% hands-on; every lesson has a lab.
- **Lab tiers.** `local-vm` (the C02 servers and one throwaway VM). Nothing needs the cloud.
- **Troubleshooting labs** (C06-LAB06, 07, 13, 14, 19, 22) start from scripts or machines broken by a setup script and a symptom. Each ends with the fix in the script, a regression test or guard, and an incident note.
- **Brewbase.** Labs use Brewbase logs, health endpoints, release layout and configuration files, from local stubs and generators until the reference application exists.
- **Both distributions.** Differences that bite scripts (dash vs bash as `/bin/sh`, mawk vs gawk, cron vs cronie, GNU tools everywhere but not on macOS) are tested on ubu1 and rocky1.

## Deliberately out of scope (and who owns it)

| Topic | Treatment here | Owner |
|---|---|---|
| Linux administration, systemd services, journald | Used, with refreshers | C02 |
| Python, REST clients, webhooks, programmatic YAML/JSON | C06 calls APIs with `curl` only; L22 sets the switch-to-Python criteria | C05 |
| PowerShell | Not covered | C07 |
| Running scripts in pipelines (GitHub Actions, GitLab CI semantics) | Syntax and linting only; CI is previewed | C11 |
| Configuring many servers declaratively | `sed` idempotent edits only, with the limit explained | C14 |
| Git hooks in depth, version tags | Used for the pre-commit hook and toolkit releases | C09 |
| Compose and Kubernetes semantics | Their files are YAML syntax exercises only | C12, C15 |
| Secret management | Scripts never embed secrets; redaction filter only | C21 |

## Currency notes

- **Docker Compose v1** is unmaintained and the top-level `version:` key is obsolete (DEP-29); the yq lab removes it and uses `docker compose config` for validation.
- **GitHub Actions** dropped Node 20 actions and deprecated `::set-output` in favour of `$GITHUB_OUTPUT` (DEP-38); the yq lab upgrades action references in sample workflows and the YAML primer uses current syntax.
- **Two different `yq` tools** share a name (Mike Farah's Go v4 and a Python jq wrapper); C06-L16 makes learners check which one they have.
- **`/bin/sh` is dash on Ubuntu** and bash on Rocky; scripts are written for Bash 5.x with an explicit `#!/usr/bin/env bash` and macOS's Bash 3.2 is named as a portability trap.
- **`awk` differs:** Ubuntu installs mawk by default, Rocky gawk; reports are tested under both.

## Assessment approach

Knowledge checks are prediction-heavy. Competence is shown by four skill validations: a log-report CLI (C06-SV1, junior), fixing broken scheduled automation with three unseen faults (C06-SV2, intermediate, troubleshooting), transforming structured configuration with jq/yq (C06-SV3, junior) and shipping a tested, scheduled job from a clean clone (C06-SV4, intermediate). The capstone is project P02.

## Quality and honesty

This syllabus is a **draft**. No lesson, lab, harness or scenario script exists yet and nothing has been executed. Hour estimates are design targets to be checked when the labs are run and recorded with date, OS and tool versions (`Curriculum_Design_Principles.md` §10).
