# Lab Automation Standard

> How every lab is packaged so a machine can prove it works. Used by `_tools/run_lab.sh` and `.github/workflows/validate-labs.yml`.
> Rule from the design principles: content becomes `validated` only after every command was executed. Automation is how we do that at scale for free.

## 1. Folder layout

```
02_Courses/<nn_Course>/labs/LABxx_<Short_Name>/
├── README.md        # the lab as learners read it (template sections below)
├── lab.yaml         # automation metadata
├── setup.sh         # prepares the starting state (and injects the fault for broken-start labs)
├── solution.sh      # the reference solution: what a learner would type, as a script
├── check.sh         # validation: prints PASS/FAIL lines, exits 0 only if everything passes
├── cleanup.sh       # removes everything the lab created
└── files/           # starting files, sample data, configs used by the lab (optional)
```

Scripts are Bash, start with `#!/usr/bin/env bash` and `set -euo pipefail`, are idempotent where possible, and never need interactive input. They must not contain secrets or call paid services.

## 2. `lab.yaml`

```yaml
id: C01-LAB07
lesson: C01-L07
title: Organise and inspect a project folder
automation: full          # full | partial | manual
reason: ""                # required when not full: what cannot be automated and why (e.g. needs a hypervisor GUI)
platforms: [ubuntu-24.04] # CI images the scripts are tested on: ubuntu-24.04, rockylinux-9 (container)
needs_root: false         # true if setup/solution need sudo (CI runners have passwordless sudo)
broken_start: false       # true: check.sh must FAIL after setup.sh and PASS after solution.sh
timeout_minutes: 10
```

- `full`: setup → solution → check runs unattended.
- `partial`: some steps automated (e.g. the Linux part of a lab that also uses a Windows GUI); `reason` explains the rest. CI runs the scripted part (setup → solution → check → cleanup) whenever `solution.sh` exists.
- `manual`: cannot run in CI (hypervisor installs, GUI-only steps, cloud accounts). Validated by a person following `README.md`; the run is recorded in `10_Content_Quality_Reviews/Review_Log.md`.

## 3. The validation sequence (what CI runs)

1. `setup.sh`
2. If `broken_start: true`: `check.sh` must **fail** (proves the fault really exists).
3. `solution.sh`
4. `check.sh` must **pass**.
5. `cleanup.sh`, then a cleanup check: nothing the lab created remains (the lab's own `check.sh --cleaned` if provided).

A lab passes only if every step behaves as expected. The CI job uploads a JSON report per lab (date, platform, tool versions, step results).

## 4. `README.md` sections (learner-facing)

Objective · Environment and cost · Prerequisites · Tools and versions · What you will build (sketch) · Steps (command → expected output → why) · Validation (how to run `check.sh` yourself, and what it checks) · Troubleshooting (symptom → cause → fix) · Cleanup · Stretch goals.

Learners can run `check.sh` themselves: "Check my work" works the same locally, in CI and (for browser-tagged labs) in the in-browser terminal.

## 5. Which labs can be automated

| Lab tier | Usually |
|---|---|
| `local`, `local-vm` (Linux commands) | `full` on ubuntu-24.04; Rocky-specific steps on a `rockylinux:9` container |
| `local-containers`, `local-k8s` | `full` (CI runners have Docker; kind can run in CI) |
| `local-vm` that needs a hypervisor, a desktop GUI or Windows | `manual` or `partial` |
| `saas-free`, `cloud-free`, `cloud-paid` | `manual` (needs accounts; never automated with real credentials in this project) |
| `browser` | checked by the website's own tests later |

## 6. Recording validation

When a lab passes in CI, the lesson's front matter gets `validated_on: {date, platform, versions, run}` **after a person reviews the run**. CI never edits content by itself.
