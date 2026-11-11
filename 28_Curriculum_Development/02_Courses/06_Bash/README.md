# C06 Bash Scripting and Command-Line Automation

> Status: **draft** syllabus (v0.1, 2026-11-11). Lessons, labs and harnesses are not written yet. Nothing in this course has been tested.
> Part B · Technical foundations · Core course for every career path · Owns project P02

## In one paragraph

Bash is the glue of operations: CI steps, container entrypoints, health checks, log triage, release scripts and the small tools every team builds up. Most people learn it by copying snippets, which is why so many scripts work until a file name has a space in it, a pipeline fails halfway, or the job runs under cron instead of a terminal. This course teaches how the shell actually reads a line, then builds up to scripts that handle awkward input, fail loudly, clean up after themselves, run on a schedule, and are linted and tested. It also owns the text and data skills every later course assumes: regular expressions, `grep`/`sed`/`awk`, the YAML and JSON syntax primer, and `jq` and `yq`.

## Who it is for

- Learners who finished **C02** and want to automate their administration work properly.
- Future DevOps, SRE and platform engineers who will write pipeline steps and operational tools.
- Administrators whose scripts "mostly work" and who want to know why they sometimes do not.
- Anyone who needs confident YAML and JSON before Docker, CI/CD, Ansible or Kubernetes.

## What you will be able to do

- Predict exactly how Bash expands and splits a command line, and quote accordingly.
- Write command-line tools with functions, options, usage text and meaningful exit codes.
- Use strict mode knowing where it fails, plus traps, temp files, locks, retries and dry runs.
- Write and test regular expressions; search, edit and summarise logs with `grep`, `sed` and `awk`.
- Read and write YAML and JSON, and query or change them from scripts with `jq` and `yq`.
- Schedule jobs with cron and systemd timers and work out why one did not run.
- Lint with ShellCheck and shfmt, test with bats, and ship a toolkit that works on a clean machine.

## How the course is organised

| Module | Title | Lessons | Broken-environment lab |
|---|---|---|---|
| C06-M1 | How the shell really works | L01-L03 | (foundations) |
| C06-M2 | Building real scripts | L04-L06 | It works on my laptop |
| C06-M3 | Failing safely: robust automation patterns | L07-L08 | The backup that always succeeded |
| C06-M4 | Regular expressions and text processing | L09-L13 | The alert that never fires |
| C06-M5 | Structured data: YAML, JSON, jq and yq | L14-L16 | Repair ten broken config files |
| C06-M6 | Scheduling automation | L17-L19 | The nightly job did not run |
| C06-M7 | Quality, testing and delivery | L20-L22 | Works here, fails there |

22 lessons, 22 labs, 4 skill validations. The full design is in `syllabus.yaml`; `Course_Syllabus.md` is generated from it.

## Time

About **56 hours**: roughly 45 hours of lessons with labs, plus practical assignments, knowledge checks and skill validations. At 8 hours a week, plan for seven weeks. Project P02 adds one to two weeks.

## What you need

- The **ubu1** (Ubuntu Server 24.04 LTS, Bash 5.2) and **rocky1** (Rocky Linux 9) VMs from C02.
- A code editor on your host (with remote SSH editing or a shared folder).
- Tools installed during the labs: `shellcheck`, `shfmt`, `jq`, `yq` v4, `gawk`, `yamllint`, `bats-core` and its helper libraries.
- A throwaway clean VM for the final lab (a Multipass instance or a clone).
- No cloud account and no payment card.

## How to study it

1. **Predict before you run.** Many labs ask you to write down what a line will do first. The misses are where learning happens.
2. Run ShellCheck on every script from C06-L03 onward. Treat a warning as a question you must answer.
3. Keep your scripts in a Git repository (C09 recommended); the final lab turns them into one toolkit.
4. In troubleshooting labs, fix the cause in the script, not the symptom on the machine.
5. Finish with C06-SV1 to C06-SV4 and project P02.

## Where it leads

C06 is required by **C14 Ansible** and recommended for **C11 CI/CD** and **C15 Kubernetes**, which rely on the YAML primer (C06-L14). **C05 Python** recommends it; C06-L22 explains when a Bash script should become a Python tool.

## Files in this folder

| File | Purpose |
|---|---|
| `syllabus.yaml` | Source of truth for the course design |
| `Course_Overview.md` | Why the course exists, job-market evidence, teaching approach, scope and currency notes |
| `Prerequisites.md` | Entry requirements, self-assessment, setup and skip guidance |
| `Course_Syllabus.md`, `Learning_Objectives.md`, `Further_Reading.md` | Generated from `syllabus.yaml`; do not edit by hand |
| `lessons/`, `labs/`, `exercises/`, `assessments/`, `diagrams/` | Filled in later phases |
